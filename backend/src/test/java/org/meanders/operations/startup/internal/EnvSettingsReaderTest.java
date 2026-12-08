// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.operations.startup.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.math.BigDecimal;
import java.time.LocalTime;
import java.util.HashMap;
import java.util.Map;
import java.util.Objects;
import org.junit.jupiter.api.Test;
import org.meanders.settings.api.SettingRegistries;
import org.meanders.settings.api.SettingValue;
import org.meanders.settings.api.WeekendTime;

/**
 * Env reader binds known keys with registry-typed parsing and
 * reports unparsable values with the offending key named.
 */
class EnvSettingsReaderTest {

    private static SettingValue need(
            Map<String, SettingValue> out, String key) {
        return Objects.requireNonNull(out.get(key), key);
    }

    private static Map<String, SettingValue> read(
            Map<String, String> raw) {
        var registry = SettingRegistries.defaults();
        return EnvSettingsReader
                .read(registry, raw::get)
                .valueOption().orElseThrow();
    }

    @Test
    void parsesEverySupportedKind() {
        Map<String, String> raw = new HashMap<>();
        raw.put("lease.heartbeat_seconds", "20");
        raw.put("resources.cap_gb", "13.0");
        raw.put("resources.agent_active_pause_extra_jobs",
                "TrUe");
        raw.put("knowledge.graphrag", "FALSE");
        raw.put("retrieval.sparse.batch_mode", "doc-only");
        raw.put("scheduler.quiet_hours_start", "02:00");
        raw.put("weekend.window_start", "Saturday 22:00");
        raw.put("retry.delays_seconds", "5, 15 ,45,120");
        Map<String, SettingValue> out = read(raw);
        assertThat(
                ((SettingValue.IntVal) need(out,
                        "lease.heartbeat_seconds"))
                        .value()).isEqualTo(20);
        assertThat(need(out, "resources.cap_gb"))
                .isEqualTo(new SettingValue.DecimalVal(
                        new BigDecimal("13.0")));
        assertThat(
                ((SettingValue.BoolVal) need(out,
                        "resources.agent_active_pause_extra_jobs"))
                        .value()).isTrue();
        assertThat(
                ((SettingValue.FlagVal) need(out,
                        "knowledge.graphrag")).enabled())
                .isFalse();
        assertThat(
                ((SettingValue.EnumVal) need(out,
                        "retrieval.sparse.batch_mode"))
                        .value())
                .isEqualTo("doc-only");
    }

    @Test
    void parsesTemporalAndListKinds() {
        Map<String, SettingValue> out = read(Map.of(
                "scheduler.quiet_hours_start", "02:00",
                "weekend.window_start", "Saturday 22:00",
                "retry.delays_seconds", "5, 15 ,45,120"));
        assertThat(
                ((SettingValue.WallTimeVal) need(out,
                        "scheduler.quiet_hours_start"))
                        .value())
                .isEqualTo(LocalTime.of(2, 0));
        assertThat(
                ((SettingValue.WeekendTimeVal) need(out,
                        "weekend.window_start")).value())
                .isEqualTo(WeekendTime
                        .parse("Saturday 22:00"));
        assertThat(
                ((SettingValue.IntListVal) need(out,
                        "retry.delays_seconds")).values())
                .containsExactly(5, 15, 45, 120);
    }

    @Test
    void helperIsInstantiable() {
        assertThat(new EnvSettingsReader()).isNotNull();
    }

    @Test
    void blanksAreSkippedAndJunkFailsTyped() {
        var registry = SettingRegistries.defaults();
        Map<String, String> blank = new HashMap<>();
        blank.put("lease.heartbeat_seconds", "   ");
        assertThat(EnvSettingsReader
                .read(registry, blank::get)
                .valueOption().orElseThrow()).isEmpty();
        Map<String, String> junk = new HashMap<>();
        junk.put("lease.heartbeat_seconds", "soon");
        var res = EnvSettingsReader.read(registry,
                junk::get);
        assertThat(res.isErr()).isTrue();
        assertThat(res.errorOption().orElseThrow()
                .eventCode().value())
                .isEqualTo("SETTINGS.BAD_ENV_VALUE");
        assertThat(res.errorOption().orElseThrow()
                .summary())
                .contains("lease.heartbeat_seconds");
        Map<String, String> boolJunk = new HashMap<>();
        boolJunk.put(
                "resources.agent_active_pause_extra_jobs",
                "maybe");
        assertThat(EnvSettingsReader
                .read(registry, boolJunk::get).isErr())
                .isTrue();
        Map<String, String> listJunk = new HashMap<>();
        listJunk.put("retry.delays_seconds", "10,xx");
        assertThat(EnvSettingsReader
                .read(registry, listJunk::get).isErr())
                .isTrue();
    }
}
