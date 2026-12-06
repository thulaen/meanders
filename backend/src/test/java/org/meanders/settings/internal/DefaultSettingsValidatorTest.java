// REQ: REQ-27-002
// REQ: REQ-27-003
package org.meanders.settings.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.math.BigDecimal;
import java.time.LocalTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.IntRange;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingValue;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.SettingValue.IntListVal;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.SettingValue.WallTimeVal;
import org.meanders.settings.api.SettingValue.WeekendTimeVal;
import org.meanders.settings.api.ValidatedSettings;
import org.meanders.settings.api.WeekendTime;

/** Tests for Part 27 single-setting bounds, cross-field invariants, Part 34. */
class DefaultSettingsValidatorTest {

    private final SettingRegistry registry = new DefaultSettingRegistry();
    private final DefaultSettingsValidator validator =
            new DefaultSettingsValidator(registry);

    private Result<ValidatedSettings> validateWith(
            Map<String, SettingValue> overrides) {
        return validator.validateOverrides(registry.defaults(), overrides);
    }

    private static DomainError expectErr(Result<ValidatedSettings> res) {
        assertThat(res.isErr()).isTrue();
        return res.errorOption().orElseThrow();
    }

    @Test
    void acceptsAllCanonicalDefaultsAndExpandedHostWithinPart34Proof() {
        var ok = validator.validateAll(registry.defaults()).orElseThrow();
        assertThat(ok.intValue("lease.claim_batch")).isEqualTo(1);
        assertThat(ok.decimalValue("resources.cap_gb"))
                .isEqualByComparingTo("13.0");
        assertThat(ok.boolValue("resources.agent_active_pause_extra_jobs"))
                .isTrue();
        assertThat(ok.flagEnabled("knowledge.graphrag")).isFalse();

        var expanded = validateWith(Map.of(
                "resources.cap_gb", new DecimalVal(new BigDecimal("24.0")),
                "resources.heavy_job_ceiling_gb",
                new DecimalVal(new BigDecimal("6.0"))));
        assertThat(expanded.isOk()).isTrue();
    }

    @Test
    void rejectsUnknownMissingOutOfRangeAndOutOfOrderSettings() {
        Map<String, SettingValue> unknown =
                new LinkedHashMap<>(registry.defaults());
        unknown.put("sync.unregistered", new IntVal(1));
        assertThat(expectErr(validator.validateAll(unknown)).eventCode()
                .value()).isEqualTo("SETTINGS.UNKNOWN_KEY");

        Map<String, SettingValue> missing =
                new LinkedHashMap<>(registry.defaults());
        missing.remove("holdout.share_pct");
        assertThat(expectErr(validator.validateAll(missing)).eventCode()
                .value()).isEqualTo("SETTINGS.MISSING_KEY");

        var zeroClaim = expectErr(validateWith(
                Map.of("lease.claim_batch", new IntVal(0))));
        assertThat(zeroClaim.eventCode().value())
                .isEqualTo("SETTINGS.OUT_OF_RANGE");
        assertThat(zeroClaim.summary()).contains("lease.claim_batch");

        assertThat(expectErr(validateWith(
                Map.of("checkpoint.hysteresis_minutes", new IntVal(11))))
                .eventCode().value()).isEqualTo("SETTINGS.OUT_OF_RANGE");

        assertThat(expectErr(validateWith(Map.of(
                "reliability.degradation.thresholds_pct",
                new IntListVal(List.of(82, 75, 88, 93)))))
                .eventCode().value()).isEqualTo("SETTINGS.OUT_OF_RANGE");
    }

    @Test
    void enforcesLeasePaginationWatermarksAndStorageInvariants() {
        assertThat(expectErr(validateWith(
                Map.of("lease.heartbeat_seconds", new IntVal(35)))).summary())
                .contains("lease.heartbeat_seconds");
        assertThat(expectErr(validateWith(
                Map.of("lease.heartbeat_seconds", new IntVal(30)))).summary())
                .contains("lease.heartbeat_seconds");

        assertThat(expectErr(validateWith(
                Map.of("pagination.default_size", new IntVal(250),
                        "pagination.max_size", new IntVal(200)))).summary())
                .contains("pagination.default_size");

        assertThat(expectErr(validateWith(
                Map.of("opensearch.watermark.low_pct", new IntVal(90),
                        "opensearch.watermark.high_pct", new IntVal(90))))
                .summary()).contains("watermarks");
        assertThat(expectErr(validateWith(
                Map.of("opensearch.watermark.high_pct", new IntVal(95),
                        "opensearch.watermark.flood_stage_pct",
                        new IntVal(95))))
                .summary()).contains("watermarks");

        assertThat(expectErr(validateWith(
                Map.of("storage.free_hard_pct", new IntVal(8)))).summary())
                .contains("storage.free");
        assertThat(expectErr(validateWith(
                Map.of("storage.free_stop_pct", new IntVal(20)))).summary())
                .contains("storage.free");
    }

    @Test
    void enforcesWindowsAndChunkingInvariants() {
        assertThat(validateWith(Map.of(
                "scheduler.quiet_hours_start",
                new WallTimeVal(LocalTime.of(22, 0)),
                "scheduler.quiet_hours_end",
                new WallTimeVal(LocalTime.of(6, 0)))).isOk()).isTrue();
        assertThat(expectErr(validateWith(Map.of(
                "scheduler.quiet_hours_start",
                new WallTimeVal(LocalTime.of(6, 0))))).summary())
                .contains("quiet_hours");

        assertThat(expectErr(validateWith(Map.of(
                "weekend.window_start",
                new WeekendTimeVal(WeekendTime.parse("Saturday 22:00")),
                "weekend.window_end",
                new WeekendTimeVal(WeekendTime.parse("Saturday 22:00")))))
                .summary()).contains("weekend.window");

        assertThat(expectErr(validateWith(
                Map.of("chunking.min_tokens", new IntVal(500),
                        "chunking.day_max_tokens", new IntVal(512),
                        "chunking.target_tokens", new IntVal(400))))
                .summary()).contains("chunking");
        assertThat(expectErr(validateWith(
                Map.of("chunking.day_max_tokens", new IntVal(1024),
                        "chunking.max_tokens", new IntVal(1000))))
                .summary()).contains("chunking");
        assertThat(expectErr(validateWith(
                Map.of("chunking.target_tokens", new IntVal(2000),
                        "chunking.max_tokens", new IntVal(1500))))
                .summary()).contains("chunking");
    }

    @Test
    void enforcesAddonLedgerSharesAndRetryInvariants() {
        assertThat(expectErr(validateWith(
                Map.of("addon.health.green_max_intervals", new IntVal(5),
                        "addon.health.amber_max_intervals", new IntVal(5))))
                .summary()).contains("addon.health");
        assertThat(expectErr(validateWith(
                Map.of("ledger.link.total_min", new IntVal(3),
                        "ledger.link.total_max", new IntVal(2))))
                .summary()).contains("ledger.link");
        assertThat(expectErr(validateWith(
                Map.of("scheduler.share.live_sync_pct", new IntVal(40))))
                .summary()).contains("scheduler.share");
        assertThat(expectErr(validateWith(
                Map.of("retry.max_attempts", new IntVal(4)))).summary())
                .contains("retry.delays_seconds");
    }

    @Test
    void enforcesPart34ProofAndAdmissionCeiling() {
        var admErr = expectErr(validateWith(
                Map.of("scheduler.admission_headroom_pct", new IntVal(25))));
        assertThat(admErr.summary()).contains("Part 34");

        assertThat(expectErr(validateWith(Map.of(
                "resources.day_job_ceiling_gb",
                new DecimalVal(new BigDecimal("2.0")))))
                .summary()).contains("Part 34");
        assertThat(expectErr(validateWith(Map.of(
                "resources.heavy_job_ceiling_gb",
                new DecimalVal(new BigDecimal("3.5")))))
                .summary()).contains("Part 34");
        assertThat(expectErr(validateWith(Map.of(
                "resources.test_stage_ceiling_gb",
                new DecimalVal(new BigDecimal("3.0")))))
                .summary()).contains("Part 34");
        assertThat(expectErr(validateWith(Map.of(
                "resources.cap_gb", new DecimalVal(new BigDecimal("20.0")),
                "resources.heavy_job_ceiling_gb",
                new DecimalVal(new BigDecimal("8.0")),
                "resources.proof_headroom_gb",
                new DecimalVal(new BigDecimal("1.5")))))
                .summary()).contains("Part 34");
    }

    @Test
    void validatedSettingsGettersAndErrorSanitizerCheckTypes() {
        var ok = validator.validateAll(registry.defaults()).orElseThrow();
        assertThatThrownBy(() -> ok.require("no.such.key"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> ok.intValue("resources.cap_gb"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> ok.decimalValue("lease.claim_batch"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> ok.boolValue("lease.claim_batch"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> ok.flagEnabled("lease.claim_batch"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThat(ok.toString()).contains("lease.claim_batch");
        assertThat(ok).isEqualTo(
                validator.validateAll(registry.defaults()).orElseThrow());
        assertThat(ok.hashCode()).isEqualTo(
                validator.validateAll(registry.defaults())
                        .orElseThrow().hashCode());
        assertThat(SettingErrors.sanitize("\u0000\n", "fallback"))
                .isEqualTo("fallback");
        assertThat(SettingErrors.sanitize(
                "\u007F\u0080\u009F\u2028\u2029\u00A0" + "x".repeat(300),
                "fb")).hasSize(DomainError.MAX_SUMMARY_LENGTH);
        Map<String, String> manyMeta = new LinkedHashMap<>();
        for (int i = 0; i < 20; i++) {
            manyMeta.put("k" + i, "v" + i);
        }
        assertThat(SettingErrors.validation("SETTINGS.X", "ok", manyMeta)
                .metadata().size()).isEqualTo(16);
        assertThat(SettingErrors.validation("SETTINGS.X", "ok", Map.of())
                .metadata().isEmpty()).isTrue();
    }

    @Property
    void leaseHeartbeatInvariantMatchesStrictHalfDuration(
            @ForAll @IntRange(min = 30, max = 200) int duration,
            @ForAll @IntRange(min = 5, max = 100) int heartbeat) {
        var res = validateWith(Map.of(
                "lease.duration_seconds", new IntVal(duration),
                "lease.heartbeat_seconds", new IntVal(heartbeat)));
        assertThat(res.isOk()).isEqualTo(2L * heartbeat < duration);
    }
}
