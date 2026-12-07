// REQ: REQ-14-078
// REQ: REQ-14-079
// REQ: REQ-34-005
package org.meanders.jobs.window.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import org.junit.jupiter.api.Test;
import org.meanders.jobs.window.internal.DegradationLadder.LadderLevel;

/** Ladder hysteresis, boot default, flags, audit cap. */
class DegradationLadderTest {

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");

    private static DegradationLadder ladder() {
        return new DegradationLadder(
                Clock.fixed(NOW, ZoneOffset.UTC));
    }

    @Test
    void bootsAtFullWithEmptyAudit() {
        DegradationLadder ladder = ladder();
        assertThat(ladder.current())
                .isEqualTo(LadderLevel.L0_FULL);
        assertThat(ladder.auditTrail()).isEmpty();
    }

    @Test
    void singleSpikeNeverStepsUp() {
        DegradationLadder ladder = ladder();
        assertThat(ladder.evaluate(0.9, 0.9, false, 0))
                .isEqualTo(LadderLevel.L0_FULL);
        assertThat(ladder.evaluate(0.9, 0.9, false, 1))
                .isEqualTo(LadderLevel.L0_FULL);
        assertThat(ladder.evaluate(0.9, 0.9, true, 2))
                .isEqualTo(LadderLevel.L0_FULL);
        assertThat(ladder.auditTrail()).isEmpty();
    }

    @Test
    void sustainedBreachStepsUpOneLevel() {
        DegradationLadder ladder = ladder();
        assertThat(ladder.evaluate(0.9, 0.9, true, 3))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        assertThat(ladder.auditTrail()).hasSize(1);
        DegradationLadder.Step step =
                ladder.auditTrail().get(0);
        assertThat(step.from())
                .isEqualTo(LadderLevel.L0_FULL);
        assertThat(step.to())
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        assertThat(step.at()).isEqualTo(NOW);
    }

    @Test
    void headroomLossAloneBreaches() {
        DegradationLadder ladder = ladder();
        assertThat(ladder.evaluate(0.0, 0.0, false, 3))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
    }

    @Test
    void nanPsiCountsAsNoSignal() {
        DegradationLadder ladder = ladder();
        assertThat(ladder.evaluate(Double.NaN, Double.NaN,
                true, 9)).isEqualTo(LadderLevel.L0_FULL);
    }

    @Test
    void climbsToEmergencyAndClamps() {
        DegradationLadder ladder = ladder();
        for (int i = 0; i < 10; i++) {
            ladder.evaluate(0.9, 0.9, true, 9);
        }
        assertThat(ladder.current())
                .isEqualTo(LadderLevel.L4_EMERGENCY_SHED);
        assertThat(ladder.auditTrail()).hasSize(4);
    }

    @Test
    void recoveryNeedsSixClearToStepDown() {
        DegradationLadder ladder = ladder();
        ladder.evaluate(0.9, 0.9, true, 3);
        ladder.evaluate(0.9, 0.9, true, 3);
        assertThat(ladder.current()).isEqualTo(
                LadderLevel.L2_REDUCE_CANDIDATES);
        for (int i = 0; i < 5; i++) {
            assertThat(ladder.evaluate(0.0, 0.0, true, 0))
                    .isEqualTo(
                            LadderLevel.L2_REDUCE_CANDIDATES);
        }
        assertThat(ladder.evaluate(0.0, 0.0, true, 0))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
    }

    @Test
    void boundaryBreachDeadbandAndL0NoOp() {
        DegradationLadder ladder = ladder();
        assertThat(ladder.evaluate(0.30, 0.0, true, 3))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        assertThat(ladder.auditTrail().getFirst()
                .reason()).contains("breach");
        for (int i = 0; i < 5; i++) {
            ladder.evaluate(0.0, 0.0, true, 0);
        }
        assertThat(ladder.evaluate(0.20, 0.0, true, 0))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        assertThat(ladder.evaluate(0.0, 0.0, true, 0))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        DegradationLadder fresh = ladder();
        for (int i = 0; i < 6; i++) {
            assertThat(fresh.evaluate(
                    0.0, 0.0, true, 0))
                    .isEqualTo(LadderLevel.L0_FULL);
        }
        assertThat(fresh.auditTrail()).isEmpty();
    }

    @Test
    void fullOnlyBreachStepsUpAndBlocksClear() {
        DegradationLadder ladder = ladder();
        assertThat(ladder.evaluate(0.0, 0.20, true, 3))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        DegradationLadder held = ladder();
        held.evaluate(0.9, 0.9, true, 3);
        for (int i = 0; i < 6; i++) {
            assertThat(held.evaluate(0.0, 0.05, true, 0))
                    .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        }
        assertThat(held.auditTrail()).hasSize(1);
        DegradationLadder heldSome = ladder();
        heldSome.evaluate(0.9, 0.9, true, 3);
        for (int i = 0; i < 6; i++) {
            assertThat(heldSome.evaluate(0.10, 0.0, true, 0))
                    .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        }
        assertThat(heldSome.auditTrail()).hasSize(1);
    }

    @Test
    void nanGapsHoldTheLevel() {
        DegradationLadder ladder = ladder();
        ladder.evaluate(0.9, 0.9, true, 3);
        for (int i = 0; i < 6; i++) {
            assertThat(ladder.evaluate(
                    Double.NaN, 0.0, true, 0))
                    .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        }
        for (int i = 0; i < 6; i++) {
            assertThat(ladder.evaluate(
                    0.0, Double.NaN, true, 0))
                    .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        }
        assertThat(ladder.auditTrail()).hasSize(1);
    }

    @Test
    void auditTrailCappedAtSixtyFour() {
        DegradationLadder ladder = ladder();
        for (int c = 0; c < 9; c++) {
            for (int i = 0; i < 4; i++) {
                ladder.evaluate(0.9, 0.9, true, 3);
            }
            for (int i = 0; i < 24; i++) {
                ladder.evaluate(0.0, 0.0, true, 0);
            }
        }
        assertThat(ladder.current())
                .isEqualTo(LadderLevel.L0_FULL);
        assertThat(ladder.auditTrail()).hasSize(64);
    }

    @Test
    void levelFlagsMatchPartFourteen() {
        assertThat(LadderLevel.L0_FULL.degradesScheduling())
                .isFalse();
        assertThat(LadderLevel.L0_FULL.blocksHeavy())
                .isFalse();
        assertThat(LadderLevel.L0_FULL.readOnlyCore())
                .isFalse();
        assertThat(LadderLevel.L1_DEFER_HEAVY.blocksHeavy())
                .isTrue();
        assertThat(LadderLevel.L2_REDUCE_CANDIDATES
                .degradesScheduling()).isTrue();
        assertThat(LadderLevel.L2_REDUCE_CANDIDATES
                .readOnlyCore()).isFalse();
        assertThat(LadderLevel.L3_READ_ONLY_CORE
                .readOnlyCore()).isTrue();
        assertThat(LadderLevel.L4_EMERGENCY_SHED
                .degradesScheduling()).isTrue();
        assertThat(LadderLevel.L4_EMERGENCY_SHED
                .readOnlyCore()).isTrue();
    }

    @Test
    void rejectsNegativeBreachCount() {
        assertThatThrownBy(() -> ladder().evaluate(0.0,
                0.0, true, -1))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
