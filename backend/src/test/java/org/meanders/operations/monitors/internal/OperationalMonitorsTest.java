// REQ: REQ-30-010
package org.meanders.operations.monitors.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.Set;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;

/** Six monitors incl. boundary values. */
class OperationalMonitorsTest {

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");

    @Test
    void helperIsInstantiable() {
        assertThat(new OperationalMonitors())
                .isNotNull();
    }

    @Test
    void canaryOutcomeMapsToFinding() {
        assertThat(OperationalMonitors.canaryFailed(
                true)).isEmpty();
        assertThat(OperationalMonitors.canaryFailed(
                false)).isPresent();
        assertThat(OperationalMonitors.canaryFailed(
                false).orElseThrow())
                .contains("Canary");
    }

    @Test
    void inhibitionMutesOnlyDownstreamOfDownStores() {
        Map<String, Set<String>> dependents = Map.of(
                "postgres", Set.of("app", "worker"),
                "kafka", Set.of("bridge"));
        assertThat(OperationalMonitors
                .inhibitedAlerts(Set.of(), dependents))
                .isEmpty();
        assertThat(OperationalMonitors
                .inhibitedAlerts(Set.of("postgres"),
                        Map.of())).isEmpty();
        var muted = OperationalMonitors
                .inhibitedAlerts(Set.of("postgres"),
                        dependents);
        assertThat(muted).isPresent();
        assertThat(muted.orElseThrow())
                .contains("app").contains("worker");
        assertThat(muted.orElseThrow())
                .doesNotContain("bridge");
    }

    @Test
    void silentConnectorFiresBelowTenth() {
        assertThat(OperationalMonitors
                .silentConnectorPull(0.10)).isEmpty();
        assertThat(OperationalMonitors
                .silentConnectorPull(0.50)).isEmpty();
        assertThat(OperationalMonitors
                .silentConnectorPull(0.099))
                .isPresent();
    }

    @Test
    void xidFiresAtThreshold() {
        assertThat(OperationalMonitors.xidWraparound(
                49.9, 50.0)).isEmpty();
        assertThat(OperationalMonitors.xidWraparound(
                50.0, 50.0)).isPresent();
        assertThat(OperationalMonitors.xidWraparound(
                75.0, 50.0).orElseThrow())
                .contains("Xid");
    }

    @Test
    @NullUnmarked
    void deadMansSwitchFiresPastTimeout() {
        Duration day = Duration.ofHours(24);
        Instant fresh = NOW.minus(Duration.ofHours(1));
        Instant boundary = NOW.minus(day);
        Instant stale = NOW.minus(Duration.ofHours(25));
        assertThat(OperationalMonitors.deadMansSwitch(
                fresh, NOW, day)).isEmpty();
        assertThat(OperationalMonitors.deadMansSwitch(
                boundary, NOW, day)).isEmpty();
        assertThat(OperationalMonitors.deadMansSwitch(
                stale, NOW, day)).isPresent();
        assertThatThrownBy(() -> OperationalMonitors
                .deadMansSwitch(null, NOW, day))
                .isInstanceOf(
                        NullPointerException.class);
    }

    @Test
    void nanInputsCountAsNoSignal() {
        assertThat(OperationalMonitors
                .silentConnectorPull(
                        Double.NaN))
                .isEmpty();
        assertThat(OperationalMonitors.xidWraparound(
                Double.NaN, 50.0)).isEmpty();
        assertThat(OperationalMonitors.xidWraparound(
                75.0, Double.NaN)).isEmpty();
        assertThat(OperationalMonitors
                .diskForecastMonths(Double.NaN, 100.0,
                        1.0))
                .isEmpty();
        assertThat(OperationalMonitors
                .diskForecastMonths(10.0, Double.NaN,
                        1.0))
                .isEmpty();
        assertThat(OperationalMonitors
                .diskForecastMonths(10.0, 100.0,
                        Double.NaN))
                .isEmpty();
    }

    @Test
    void diskForecastRejectsNonPositiveTotal() {
        assertThatThrownBy(() -> OperationalMonitors
                .diskForecastMonths(10.0, 0.0, 1.0))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(() -> OperationalMonitors
                .diskForecastMonths(10.0, -5.0, 1.0))
                .isInstanceOf(
                        IllegalArgumentException.class);
    }

    @Test
    void deadMansSwitchRejectsNonPositiveTimeout() {
        assertThatThrownBy(() -> OperationalMonitors
                .deadMansSwitch(NOW, NOW,
                        Duration.ZERO))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(() -> OperationalMonitors
                .deadMansSwitch(NOW, NOW,
                        Duration.ofHours(-1)))
                .isInstanceOf(
                        IllegalArgumentException.class);
    }

    @Test
    void diskForecastNeedsPositiveGrowth() {
        assertThat(OperationalMonitors
                .diskForecastMonths(10.0, 100.0, 0.0))
                .isEmpty();
        assertThat(OperationalMonitors
                .diskForecastMonths(10.0, 100.0, -1.0))
                .isEmpty();
        var growing = OperationalMonitors
                .diskForecastMonths(10.0, 100.0, 1.0);
        assertThat(growing).isPresent();
        assertThat(growing.orElseThrow())
                .isEqualTo("DiskGrowthForecast:"
                        + " 80% full in 2.3333333333333335"
                        + " months");
        var past = OperationalMonitors
                .diskForecastMonths(90.0, 100.0, 1.0);
        assertThat(past).isPresent();
        assertThat(past.orElseThrow())
                .isEqualTo("DiskGrowthForecast:"
                        + " already at or past 80%"
                        + " full");
        var edge = OperationalMonitors
                .diskForecastMonths(80.0, 100.0, 1.0);
        assertThat(edge).isPresent();
        assertThat(edge.orElseThrow())
                .isEqualTo("DiskGrowthForecast:"
                        + " already at or past 80%"
                        + " full");
    }
}
