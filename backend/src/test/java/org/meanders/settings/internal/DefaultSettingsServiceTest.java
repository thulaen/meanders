// REQ: REQ-27-004
package org.meanders.settings.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.observability.api.AuditEvent;
import org.meanders.observability.api.AuditEvent.Outcome;
import org.meanders.observability.api.AuditLogWriter;
import org.meanders.observability.api.ModuleHealthReporter;
import org.meanders.settings.api.ChangePrincipal;
import org.meanders.settings.api.ChangePrincipal.Role;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.SettingsService.UpdateMode;
import org.meanders.settings.api.SettingsService.UpdateResult;
import org.meanders.settings.events.SettingsChangedEvent;

/** Unit tests for governed settings service, authority, and restart. */
class DefaultSettingsServiceTest {

    private static final SiteId SITE = new SiteId(
            UUID.fromString("22222222-2222-4222-8222-222222222222"));
    private static final ChangePrincipal OWNER_ADR = new ChangePrincipal(
            Role.OWNER_WITH_ADR, "owner-1", "webauthn", "ADR-0076", null);
    private static final ChangePrincipal OWNER = new ChangePrincipal(
            Role.OWNER, "owner-1", "webauthn", null, null);
    private static final ChangePrincipal OPERATOR = new ChangePrincipal(
            Role.OPERATOR, "op-1", "mcp", null, "cli-1");
    private static final ChangePrincipal SYSTEM = new ChangePrincipal(
            Role.SYSTEM, "sys-1", "internal", null, null);

    private static final class RecordingFixture {
        final List<AuditEvent> audits = new ArrayList<>();
        final List<ModuleHealthReporter.HotConfig> hotConfigs =
                new ArrayList<>();
        final List<Object> events = new ArrayList<>();
        final DefaultSettingsService service;

        RecordingFixture() {
            var reg = new DefaultSettingRegistry();
            var val = new DefaultSettingsValidator(reg);
            Clock clock = Clock.fixed(
                    Instant.parse("2026-12-06T13:00:00Z"), ZoneOffset.UTC);
            var repo = new InMemorySettingsRepository(reg, val, clock);
            this.service = new DefaultSettingsService(
                    reg, repo, auditWriter(clock), healthReporter(),
                    events::add);
        }

        private AuditLogWriter auditWriter(Clock clock) {
            return new AuditLogWriter() {
                @Override
                public AuditRecord record(AuditEvent ev, String sum) {
                    audits.add(ev);
                    return new AuditRecord(
                            UUID.randomUUID(), 1L, clock.instant(),
                            ev.site(), ev.actor(), ev.session(), ev.target(),
                            ev.correlationId().value(), sum, "{}",
                            GENESIS_HASH, "a".repeat(64));
                }

                @Override public long lastSequence() { return audits.size(); }

                @Override public String lastHash() { return GENESIS_HASH; }
            };
        }

        private ModuleHealthReporter healthReporter() {
            return new ModuleHealthReporter() {
                @Override public void reportHealth(
                        String mod, HealthState st, long lag, long back,
                        String detail) {}

                @Override public Map<String, HealthSnapshot> snapshots() {
                    return Map.of();
                }

                @Override public void pushConfig(HotConfig config) {
                    hotConfigs.add(config);
                }

                @Override public HotConfig currentConfig() {
                    return HotConfig.defaults();
                }
            };
        }
    }

    @Test
    void appliesHotOperatorChangeWithAuditAndObservabilityPush() {
        var fx = new RecordingFixture();
        var s1 = fx.service.loadOrInitialize(SITE);
        assertThat(s1.version()).isEqualTo(1L);

        UpdateResult hotRes = fx.service.update(SITE, 1L,
                Map.of("events.resubmit_after_seconds", new IntVal(120)),
                OPERATOR, UpdateMode.LIVE);
        assertThat(hotRes).isInstanceOf(UpdateResult.Applied.class);
        var applied = (UpdateResult.Applied) hotRes;
        assertThat(applied.restartRequired()).isFalse();
        assertThat(applied.snapshot().version()).isEqualTo(2L);
        assertThat(fx.audits).hasSize(1);
        assertThat(fx.audits.getFirst().target().outcome())
                .isEqualTo(Outcome.ALLOWED);
        assertThat(fx.hotConfigs).isEmpty();
        var ev = (SettingsChangedEvent) fx.events.getFirst();
        assertThat(ev.restartRequired()).isFalse();
        assertThat(ev.changedKeys())
                .containsExactly("events.resubmit_after_seconds");

        UpdateResult obsRes = fx.service.updateIfMatch(SITE, "\"v2\"",
                Map.of("logs.retention_days", new IntVal(30)),
                OWNER, UpdateMode.LIVE);
        assertThat(obsRes).isInstanceOf(UpdateResult.Applied.class);
        assertThat(fx.hotConfigs).containsExactly(
                new ModuleHealthReporter.HotConfig(30, 10, 15));
    }

    @Test
    void rejectsUnauthorizedAndLiveRestartRequiredUpdates() {
        var fx = new RecordingFixture();
        fx.service.loadOrInitialize(SITE);

        UpdateResult deniedOp = fx.service.update(SITE, 1L,
                Map.of("resources.cap_gb",
                        new DecimalVal(new BigDecimal("16.0"))),
                OPERATOR, UpdateMode.LIVE);
        assertThat(deniedOp).isInstanceOf(UpdateResult.Denied.class);
        assertThat(((UpdateResult.Denied) deniedOp).error().eventCode()
                .value()).isEqualTo("SETTINGS.AUTHORITY_DENIED");
        assertThat(fx.audits).hasSize(1);
        assertThat(fx.audits.getFirst().target().outcome())
                .isEqualTo(Outcome.DENIED);

        UpdateResult deniedOwner = fx.service.update(SITE, 1L,
                Map.of("resources.cap_gb",
                        new DecimalVal(new BigDecimal("16.0"))),
                OWNER, UpdateMode.LIVE);
        assertThat(deniedOwner).isInstanceOf(UpdateResult.Denied.class);

        UpdateResult restartLive = fx.service.update(SITE, 1L,
                Map.of("lifecycle.shutdown_timeout_seconds", new IntVal(45)),
                OWNER, UpdateMode.LIVE);
        assertThat(restartLive)
                .isInstanceOf(UpdateResult.RestartRequired.class);
        assertThat(((UpdateResult.RestartRequired) restartLive).keys())
                .containsExactly("lifecycle.shutdown_timeout_seconds");
    }

    @Test
    void appliesStagedRestartRequiredAndAdrOwnerUpdates() {
        var fx = new RecordingFixture();
        fx.service.loadOrInitialize(SITE);

        UpdateResult staged = fx.service.updateIfMatch(SITE, "\"v1\"",
                Map.of("lifecycle.shutdown_timeout_seconds", new IntVal(45)),
                SYSTEM, UpdateMode.STAGED_FOR_RESTART);
        assertThat(staged).isInstanceOf(UpdateResult.Applied.class);
        assertThat(((UpdateResult.Applied) staged).restartRequired()).isTrue();
        assertThat(fx.events).hasSize(1);
        assertThat(((SettingsChangedEvent) fx.events.getFirst())
                .restartRequired()).isTrue();

        UpdateResult adrOk = fx.service.update(SITE, 2L,
                Map.of("resources.cap_gb",
                        new DecimalVal(new BigDecimal("16.0"))),
                OWNER_ADR, UpdateMode.STAGED_FOR_RESTART);
        assertThat(adrOk).isInstanceOf(UpdateResult.Applied.class);
        assertThat(fx.audits).hasSize(2);
    }

    @Test
    void rejectsEmptyUnknownConflictAndInvalidMutations() {
        var fx = new RecordingFixture();
        fx.service.loadOrInitialize(SITE);

        UpdateResult emptyLive = fx.service.update(
                SITE, 1L, Map.of(), OPERATOR, UpdateMode.LIVE);
        assertThat(emptyLive).isInstanceOf(UpdateResult.Invalid.class);
        assertThat(((UpdateResult.Invalid) emptyLive).error().eventCode()
                .value()).isEqualTo("SETTINGS.EMPTY_UPDATE");
        assertThat(fx.service.updateIfMatch(
                SITE, "\"v1\"", Map.of(), OPERATOR, UpdateMode.LIVE))
                .isInstanceOf(UpdateResult.Invalid.class);
        assertThat(fx.service.update(
                SITE, 1L, Map.of("unknown.key", new IntVal(1)),
                OPERATOR, UpdateMode.LIVE))
                .isInstanceOf(UpdateResult.Invalid.class);
        assertThat(fx.service.update(
                SITE, 1L, Map.of("pagination.default_size", new IntVal(999)),
                OPERATOR, UpdateMode.LIVE))
                .isInstanceOf(UpdateResult.Invalid.class);
        UpdateResult conflict = fx.service.update(
                SITE, 99L, Map.of("pagination.default_size", new IntVal(50)),
                OPERATOR, UpdateMode.LIVE);
        assertThat(conflict).isInstanceOf(UpdateResult.Conflict.class);
        assertThat(((UpdateResult.Conflict) conflict).conflict()
                .actualVersion()).isEqualTo(1L);
    }

    @Test
    void validatesSettingsChangedEventInvariants() {
        assertThat(SettingsChangedEvent.of(SITE, 1L, Set.of("k"), false)
                .schemaVersion()).isEqualTo(SettingsChangedEvent.SCHEMA_V1);
        assertThatThrownBy(() -> SettingsChangedEvent.of(
                SITE, 0L, Set.of("k"), false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SettingsChangedEvent.of(
                SITE, 1L, Set.of(), false))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
