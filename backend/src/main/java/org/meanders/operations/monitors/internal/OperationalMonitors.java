// REQ: REQ-30-010
package org.meanders.operations.monitors.internal;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.TreeSet;

/**
 * Six pure operational health monitors
 * (REQ-30-010). Each returns a finding
 * description when the monitor fires and
 * empty when the input is healthy. No I/O.
 */
public final class OperationalMonitors {

    /** Silent-connector ratio floor (Gap 222). */
    public static final double SILENT_ROWS_RATIO =
            0.10;

    /** Disk forecast fills to 80 percent. */
    public static final double DISK_FORECAST_RATIO =
            0.80;

    /** Creates a stateless helper (all members are static). */
    public OperationalMonitors() {
    }

    /** Daily synthetic canary (Gap 225). */
    public static Optional<String> canaryFailed(
            boolean canaryOk) {
        if (canaryOk) {
            return Optional.empty();
        }
        return Optional.of("SyntheticCanaryFailed:"
                + " daily canary post missed"
                + " ingest-embed-retrieve-score");
    }

    /**
     * Dependency-aware inhibition (Gap 221):
     * suppresses downstream alerts whose root
     * store is already down.
     */
    public static Optional<String> inhibitedAlerts(
            Set<String> downStores,
            Map<String, Set<String>> dependents) {
        Objects.requireNonNull(downStores,
                "downStores");
        Objects.requireNonNull(dependents,
                "dependents");
        Set<String> muted = new TreeSet<>();
        for (var entry : dependents.entrySet()) {
            if (downStores.contains(entry.getKey())) {
                muted.addAll(entry.getValue());
            }
        }
        if (muted.isEmpty()) {
            return Optional.empty();
        }
        return Optional.of(
                "InhibitedDownstreamAlerts: "
                        + String.join(",", muted));
    }

    /**
     * Silent zero-row connector (Gap 222). NaN
     * counts as no signal and stays silent,
     * like a missing reading.
     */
    public static Optional<String> silentConnectorPull(
            double rowsRatio7d) {
        if (Double.isNaN(rowsRatio7d)) {
            return Optional.empty();
        }
        if (rowsRatio7d < SILENT_ROWS_RATIO) {
            return Optional.of(
                    "SilentZeroRowConnector:"
                            + " rows ratio 7d below 0.10");
        }
        return Optional.empty();
    }

    /**
     * PostgreSQL XID wraparound (Gap 151). NaN
     * counts as no signal and stays silent,
     * like a missing reading.
     */
    public static Optional<String> xidWraparound(
            double xidAgePct, double thresholdPct) {
        if (Double.isNaN(xidAgePct)
                || Double.isNaN(thresholdPct)) {
            return Optional.empty();
        }
        if (xidAgePct >= thresholdPct) {
            return Optional.of(
                    "PostgresXidWraparound:"
                            + " xid age pct at threshold");
        }
        return Optional.empty();
    }

    /**
     * Dead-man's-switch heartbeat (Gap 220). A
     * heartbeat exactly at the timeout counts as
     * healthy: only a strictly exceeded timeout
     * fires, giving slow-but-alive workers one
     * grace instant instead of flapping.
     */
    public static Optional<String> deadMansSwitch(
            Instant lastHeartbeat, Instant now,
            Duration timeout) {
        Objects.requireNonNull(lastHeartbeat,
                "lastHeartbeat");
        Objects.requireNonNull(now, "now");
        Objects.requireNonNull(timeout, "timeout");
        if (timeout.isNegative() || timeout.isZero()) {
            throw new IllegalArgumentException(
                    "timeout must be positive");
        }
        if (lastHeartbeat.plus(timeout)
                .isBefore(now)) {
            return Optional.of("DeadMansSwitchSilent:"
                    + " no heartbeat within timeout");
        }
        return Optional.empty();
    }

    /**
     * Per-directory SSD growth forecast (Gap
     * 226): months until 80 percent full.
     * Empty when usage is not growing. NaN
     * inputs count as no signal and stay silent,
     * like a missing reading.
     */
    public static Optional<String> diskForecastMonths(
            double usedGb, double totalGb,
            double growthGbPerDay) {
        if (Double.isNaN(usedGb)
                || Double.isNaN(totalGb)
                || Double.isNaN(growthGbPerDay)) {
            return Optional.empty();
        }
        if (!(totalGb > 0)) {
            throw new IllegalArgumentException(
                    "totalGb must be > 0");
        }
        if (!(growthGbPerDay > 0)) {
            return Optional.empty();
        }
        double headroomGb =
                DISK_FORECAST_RATIO * totalGb
                        - usedGb;
        if (!(headroomGb > 0)) {
            return Optional.of("DiskGrowthForecast:"
                    + " already at or past 80% full");
        }
        double months = headroomGb / growthGbPerDay
                / 30.0;
        return Optional.of("DiskGrowthForecast:"
                + " 80% full in " + months
                + " months");
    }
}
