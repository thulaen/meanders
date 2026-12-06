// REQ: REQ-30-002
// REQ: REQ-30-009
package org.meanders.observability.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.meanders.observability.api.ModuleHealthReporter.HealthSnapshot;
import org.meanders.observability.api.ModuleHealthReporter.HealthState;
import org.meanders.observability.api.ModuleHealthReporter.HotConfig;
import org.meanders.observability.api.Redactor;
import org.meanders.security.api.RedactedSecret;
import org.meanders.security.api.SecretStore;

/** Tests for DefaultHealthSnapshotRegistry push SPI and tag guard. */
class HealthSnapshotRegistryTest {

    private static final String SECRET = "secret-health-token-88";
    private static final Redactor REDACTOR = new AllowlistRedactor(
            SecretStore.of(
                    Map.of("h.tok", RedactedSecret.ofUtf8(SECRET)), Set.of()));
    private static final Clock CLOCK = Clock.fixed(
            Instant.parse("2026-12-06T10:00:00Z"), ZoneOffset.UTC);

    @Test
    void recordsAndUpdatesRedactedModuleHealthSnapshotsAndGauges() {
        SimpleMeterRegistry reg = new SimpleMeterRegistry();
        DefaultHealthSnapshotRegistry svc =
                new DefaultHealthSnapshotRegistry(reg, REDACTOR, CLOCK);

        svc.reportHealth("xenforo", HealthState.HEALTHY, 5L, 12L,
                "ok " + SECRET);
        assertThat(reg.get("meanders.observability.module.health.state")
                .tag("module", "xenforo").gauge().value()).isEqualTo(0.0);
        assertThat(reg.get("meanders.observability.module.lag.seconds")
                .tag("module", "xenforo").gauge().value()).isEqualTo(5.0);
        assertThat(reg.get("meanders.observability.module.backlog.count")
                .tag("module", "xenforo").gauge().value()).isEqualTo(12.0);
        HealthSnapshot snap = Objects.requireNonNull(
                svc.snapshots().get("xenforo"));
        assertThat(snap.detail()).isEqualTo("ok [REDACTED]");

        svc.reportHealth("xenforo", HealthState.DEGRADED, 30L, 40L, "slow");
        assertThat(reg.get("meanders.observability.module.health.state")
                .tag("module", "xenforo").gauge().value()).isEqualTo(1.0);
        assertThat(reg.get("meanders.observability.module.lag.seconds")
                .tag("module", "xenforo").gauge().value()).isEqualTo(30.0);
        assertThat(reg.get("meanders.observability.module.backlog.count")
                .tag("module", "xenforo").gauge().value()).isEqualTo(40.0);
        assertThat(HealthState.UNHEALTHY.code()).isEqualTo(2);
        assertThat(HealthState.STOPPED.code()).isEqualTo(3);
    }

    @Test
    void rejectsForbiddenHighCardinalityTagsAndEnforcesModuleCap() {
        SimpleMeterRegistry reg = new SimpleMeterRegistry();
        DefaultHealthSnapshotRegistry svc =
                new DefaultHealthSnapshotRegistry(reg, REDACTOR, CLOCK);

        for (String badTag : new String[] {"thread_id", "URL", "page_id",
                "token", "raw_error", "email", "session_id"}) {
            assertThatThrownBy(() -> reg.counter("meanders.bad", badTag, "1"))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageContaining("Forbidden high-cardinality");
        }
        reg.counter("meanders.ok", "module", "ranking").increment();
        assertThat(reg.get("meanders.ok").tag("module", "ranking")
                .counter().count()).isEqualTo(1.0);

        for (int i = 0; i < DefaultHealthSnapshotRegistry.MAX_MODULES; i++) {
            svc.reportHealth("mod_" + i, HealthState.HEALTHY, 0L, 0L, "ok");
        }
        assertThatThrownBy(() -> svc.reportHealth(
                "overflow_mod", HealthState.HEALTHY, 0L, 0L, "ok"))
                .isInstanceOf(IllegalStateException.class);
    }

    @Test
    void supportsHotConfigPushAndValidatesSnapshotAndConfigBounds() {
        SimpleMeterRegistry reg = new SimpleMeterRegistry();
        DefaultHealthSnapshotRegistry svc =
                new DefaultHealthSnapshotRegistry(reg, REDACTOR, CLOCK);

        assertThat(svc.currentConfig()).isEqualTo(HotConfig.defaults());
        assertThat(HotConfig.defaults()).isEqualTo(new HotConfig(14, 10, 15));
        HotConfig min = new HotConfig(7, 1, 1);
        svc.pushConfig(min);
        assertThat(svc.currentConfig()).isEqualTo(min);
        HotConfig max = new HotConfig(90, 100, 60);
        svc.pushConfig(max);
        assertThat(svc.currentConfig()).isEqualTo(max);

        assertThatThrownBy(() -> new HotConfig(6, 10, 15))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new HotConfig(91, 10, 15))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new HotConfig(14, 0, 15))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new HotConfig(14, 101, 15))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new HotConfig(14, 10, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new HotConfig(14, 10, 61))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new HealthSnapshot(
                "BadMod", HealthState.HEALTHY, 0L, 0L, CLOCK.instant(), "ok"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new HealthSnapshot(
                "obs", HealthState.HEALTHY, -1L, 0L, CLOCK.instant(), "ok"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new HealthSnapshot(
                "obs", HealthState.HEALTHY, 0L, -1L, CLOCK.instant(), "ok"))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
