// REQ: REQ-14-078
// REQ: REQ-14-079
package org.meanders.jobs.window.internal;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

/**
 * Hysteresis-guarded scheduler degradation ladder L0 to
 * L4. Step-up needs 3 sustained breaches; step-down needs
 * 6 sustained clear readings, so a single spike never moves
 * the ladder while recovery must prove itself (Part 14).
 * Single-threaded poller use only: current step, streak
 * and audit trail are not synchronized. PSI fractions are
 * absolute signal thresholds; the per-level headroom
 * floors live in reliability.degradation.thresholds_pct
 * (percent of headroom, part 27) and are enforced by the
 * scheduler (B1-14), not here.
 */
public final class DegradationLadder {

    /** Five scheduler degradation steps (Part 14). */
    public enum LadderLevel {
        /** Full scheduling; heavy window allowed. */
        L0_FULL(false, false, false),
        /** Heavy jobs deferred; core untouched. */
        L1_DEFER_HEAVY(true, true, false),
        /** Fewer candidates per query batch. */
        L2_REDUCE_CANDIDATES(true, true, false),
        /** Core reads only; writes paused. */
        L3_READ_ONLY_CORE(true, true, true),
        /** Shed load; keep only vital probes. */
        L4_EMERGENCY_SHED(true, true, true);

        private final boolean degrades;
        private final boolean heavy;
        private final boolean readOnly;

        LadderLevel(boolean degrades, boolean heavy,
                boolean readOnly) {
            this.degrades = degrades;
            this.heavy = heavy;
            this.readOnly = readOnly;
        }

        /** True once scheduling is degraded (L1+). */
        public boolean degradesScheduling() {
            return degrades;
        }

        /** True once heavy jobs are deferred (L1+). */
        public boolean blocksHeavy() {
            return heavy;
        }

        /** True once only core reads run (L3+). */
        public boolean readOnlyCore() {
            return readOnly;
        }

        /** Next step up; clamps at L4_EMERGENCY_SHED. */
        public LadderLevel up() {
            return switch (this) {
                case L0_FULL -> L1_DEFER_HEAVY;
                case L1_DEFER_HEAVY ->
                        L2_REDUCE_CANDIDATES;
                case L2_REDUCE_CANDIDATES ->
                        L3_READ_ONLY_CORE;
                case L3_READ_ONLY_CORE ->
                        L4_EMERGENCY_SHED;
                case L4_EMERGENCY_SHED ->
                        L4_EMERGENCY_SHED;
            };
        }

        /** Next step down; clamps at L0_FULL. */
        public LadderLevel down() {
            return switch (this) {
                case L0_FULL -> L0_FULL;
                case L1_DEFER_HEAVY -> L0_FULL;
                case L2_REDUCE_CANDIDATES ->
                        L1_DEFER_HEAVY;
                case L3_READ_ONLY_CORE ->
                        L2_REDUCE_CANDIDATES;
                case L4_EMERGENCY_SHED ->
                        L3_READ_ONLY_CORE;
            };
        }
    }

    /** One recorded ladder move for the audit trail. */
    public record Step(LadderLevel from, LadderLevel to,
            String reason, Instant at) {
        public Step {
            Objects.requireNonNull(from, "from");
            Objects.requireNonNull(to, "to");
            Objects.requireNonNull(reason, "reason");
            Objects.requireNonNull(at, "at");
        }
    }

    /** PSI some_avg10 fraction that pressures upward. */
    static final double UP_SOME = 0.30;
    /** PSI full_avg10 fraction that pressures upward. */
    static final double UP_FULL = 0.20;
    /** PSI some_avg10 fraction counted as clear. */
    static final double DOWN_SOME = 0.10;
    /** PSI full_avg10 fraction counted as clear. */
    static final double DOWN_FULL = 0.05;
    /** Sustained breaches required to step up one. */
    static final int BREACHES_TO_STEP_UP = 3;
    /** Sustained clear readings to step down one. The
     * scheduler maps these onto the fixed 10-minute
     * hysteresis window
     * (checkpoint.hysteresis_minutes, part 14). */
    static final int CLEAR_TO_STEP_DOWN = 6;
    /** Audit trail cap for the dashboard (REQ-14-079). */
    static final int MAX_AUDIT = 64;

    private final Clock clock;
    private LadderLevel current = LadderLevel.L0_FULL;
    private int clearStreak;
    private final List<Step> audit = new ArrayList<>();

    /** Creates a ladder booted at L0_FULL (safe day). */
    public DegradationLadder(Clock clock) {
        this.clock =
                Objects.requireNonNull(clock, "clock");
    }

    /** Current ladder step; boots at L0_FULL. */
    public LadderLevel current() {
        return current;
    }

    /** Copy of recent moves, oldest first, capped. */
    public List<Step> auditTrail() {
        return List.copyOf(audit);
    }

    /**
     * Folds one poller reading into the ladder and returns
     * the new step. Breach means headroom lost or PSI above
     * the up thresholds; NaN or negative PSI counts as no
     * signal on that gauge. Clear means headroom held and
     * PSI below the down thresholds.
     */
    public LadderLevel evaluate(double psiSome,
            double psiFull, boolean headroomOk,
            int consecutiveBreaches) {
        if (consecutiveBreaches < 0) {
            throw new IllegalArgumentException(
                    "consecutiveBreaches must be >= 0");
        }
        if (breached(psiSome, psiFull, headroomOk)) {
            clearStreak = 0;
            if (consecutiveBreaches
                    >= BREACHES_TO_STEP_UP) {
                stepUp(reason(psiSome, psiFull,
                        headroomOk,
                        consecutiveBreaches));
            }
            return current;
        }
        if (!clear(psiSome, psiFull)) {
            clearStreak = 0;
            return current;
        }
        clearStreak++;
        if (clearStreak >= CLEAR_TO_STEP_DOWN) {
            stepDown();
        }
        return current;
    }

    private boolean breached(double some, double full,
            boolean headroomOk) {
        return !headroomOk || some >= UP_SOME
                || full >= UP_FULL;
    }

    private boolean clear(double some, double full) {
        if (!Double.isFinite(some)
                || !Double.isFinite(full)) {
            return false;
        }
        return !(some >= DOWN_SOME)
                && !(full >= DOWN_FULL);
    }

    private void stepUp(String why) {
        LadderLevel next = current.up();
        if (next != current) {
            move(next, why);
        }
    }

    private void stepDown() {
        LadderLevel next = current.down();
        if (next != current) {
            move(next, "clear x" + CLEAR_TO_STEP_DOWN);
            clearStreak = 0;
        }
    }

    private void move(LadderLevel next, String why) {
        Step step =
                new Step(current, next, why,
                        clock.instant());
        audit.add(step);
        if (audit.size() > MAX_AUDIT) {
            audit.remove(0);
        }
        current = next;
    }

    private static String reason(double some, double full,
            boolean headroomOk, int breaches) {
        return "breach x" + breaches + " some=" + some
                + " full=" + full + " headroom="
                + headroomOk;
    }
}
