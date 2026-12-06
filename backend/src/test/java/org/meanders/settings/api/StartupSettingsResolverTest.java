// REQ: REQ-27-004
// REQ: REQ-27-005
package org.meanders.settings.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Map;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.StartupSettingsResolver.Resolution;
import org.meanders.settings.api.StartupSettingsResolver.StartupWarning;
import org.meanders.settings.internal.DefaultSettingRegistry;
import org.meanders.settings.internal.DefaultSettingsValidator;

/** Unit tests for StartupSettingsResolver precedence and deprecations. */
class StartupSettingsResolverTest {

    @Test
    void resolvesEnvVsDbPrecedenceAndUnconflictedKeys() {
        var reg = new DefaultSettingRegistry();
        var val = new DefaultSettingsValidator(reg);

        Map<String, SettingValue> env = Map.of(
                "lifecycle.shutdown_timeout_seconds", new IntVal(45),
                "events.resubmit_after_seconds", new IntVal(120),
                "metrics.retention_days", new IntVal(21));
        Map<String, SettingValue> db = Map.of(
                "lifecycle.shutdown_timeout_seconds", new IntVal(60),
                "events.resubmit_after_seconds", new IntVal(240),
                "pagination.default_size", new IntVal(50));

        Resolution r = StartupSettingsResolver.resolve(
                reg, val, env, db, Map.of()).orElseThrow();
        assertThat(r.settings().intValue("lifecycle.shutdown_timeout_seconds"))
                .isEqualTo(45);
        assertThat(r.settings().intValue("events.resubmit_after_seconds"))
                .isEqualTo(240);
        assertThat(r.settings().intValue("metrics.retention_days"))
                .isEqualTo(21);
        assertThat(r.settings().intValue("pagination.default_size"))
                .isEqualTo(50);
        assertThat(r.warnings()).containsExactlyInAnyOrder(
                new StartupWarning("SETTINGS.ENV_DB_CONFLICT",
                        "lifecycle.shutdown_timeout_seconds",
                        "Environment won"),
                new StartupWarning("SETTINGS.ENV_DB_CONFLICT",
                        "events.resubmit_after_seconds", "Database won"));
    }

    @Test
    void warnsAndSkipsDeprecatedKeysIncludingRegisteredAndUnusedOnes() {
        var reg = new DefaultSettingRegistry();
        var val = new DefaultSettingsValidator(reg);

        Map<String, SettingValue> env = Map.of(
                "holdout.share_pct", new IntVal(19),
                "legacy.old_setting", new IntVal(7));
        Map<String, String> deprecated = Map.of(
                "legacy.old_setting", "metrics.retention_days",
                "legacy.unused_key", "metrics.retention_days",
                "holdout.share_pct", "metrics.retention_days");

        Resolution r = StartupSettingsResolver.resolve(
                reg, val, env, Map.of(), deprecated).orElseThrow();
        assertThat(r.settings().intValue("holdout.share_pct")).isEqualTo(5);
        assertThat(r.warnings()).containsExactlyInAnyOrder(
                new StartupWarning("SETTINGS.DEPRECATED_KEY",
                        "legacy.old_setting",
                        "Replace with metrics.retention_days"),
                new StartupWarning("SETTINGS.DEPRECATED_KEY",
                        "holdout.share_pct",
                        "Replace with metrics.retention_days"));
    }

    @Test
    void rejectsUnknownKeysAndInvalidValuesAndEqualMatchesCleanly() {
        var reg = new DefaultSettingRegistry();
        var val = new DefaultSettingsValidator(reg);

        Result<Resolution> equalRes = StartupSettingsResolver.resolve(
                reg, val,
                Map.of("metrics.retention_days", new IntVal(15)),
                Map.of("metrics.retention_days", new IntVal(15)),
                Map.of());
        assertThat(equalRes.isOk()).isTrue();
        assertThat(equalRes.orElseThrow().warnings()).isEmpty();

        assertThat(StartupSettingsResolver.resolve(reg, val,
                Map.of("unknown.env_key", new IntVal(1)), Map.of(), Map.of())
                .isErr()).isTrue();
        assertThat(StartupSettingsResolver.resolve(reg, val, Map.of(),
                Map.of("unknown.db_key", new IntVal(1)), Map.of())
                .isErr()).isTrue();

        assertThatThrownBy(() -> new StartupWarning(" ", "k", "d"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new StartupWarning("c", " ", "d"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new StartupWarning("c", "k", " "))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
