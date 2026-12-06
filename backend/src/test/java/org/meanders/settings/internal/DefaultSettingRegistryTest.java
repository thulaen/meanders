// REQ: REQ-27-001
package org.meanders.settings.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.math.BigDecimal;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.meanders.settings.api.ProfilePreset;
import org.meanders.settings.api.SettingPolicy.ChangeAuthority;
import org.meanders.settings.api.SettingPolicy.RangeStatus;
import org.meanders.settings.api.SettingPolicy.RestartPolicy;
import org.meanders.settings.api.SettingSpec;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.SettingValue.FlagVal;
import org.meanders.settings.api.SettingValue.IntListVal;
import org.meanders.settings.api.SettingValue.IntVal;

/** Verifies full 198-setting Part 27 registry and ProfilePreset.BALANCED. */
class DefaultSettingRegistryTest {

    @Test
    void registersAll198SettingsAndAll21FeatureFlagsWithValidDefaults() {
        var registry = new DefaultSettingRegistry();

        assertThat(registry.all()).hasSize(198);
        assertThat(registry.keys()).hasSize(198);
        assertThat(registry.defaults()).hasSize(198);
        assertThat(registry.flagSpecs()).hasSize(21);
        assertThat(registry.find("unknown.setting")).isEmpty();

        for (SettingSpec spec : registry.all()) {
            assertThat(spec.constraint().accepts(spec.defaultValue())).isTrue();
            if (spec.isFlag()) {
                assertThat(spec.defaultValue()).isEqualTo(new FlagVal(false));
            }
        }
        assertThat(ProfilePreset.BALANCED.toSettings(registry))
                .isEqualTo(registry.defaults());
    }

    @Test
    void preservesCanonicalPart9To34AuthoritiesBoundsAndStatuses() {
        var registry = new DefaultSettingRegistry();

        var hyst = registry.find("checkpoint.hysteresis_minutes").orElseThrow();
        assertThat(hyst.defaultValue()).isEqualTo(new IntVal(10));
        assertThat(hyst.constraint().describe()).isEqualTo("10 (fixed)");
        assertThat(hyst.meta().policy().authority())
                .isEqualTo(ChangeAuthority.OWNER_ADR);
        assertThat(hyst.meta().policy().restart())
                .isEqualTo(RestartPolicy.RESTART_REQUIRED);
        assertThat(hyst.meta().policy().rangeStatus())
                .isEqualTo(RangeStatus.STATED);

        var cap = registry.find("resources.cap_gb").orElseThrow();
        assertThat(cap.defaultValue())
                .isEqualTo(new DecimalVal(new BigDecimal("13.0")));
        assertThat(cap.meta().policy().authority())
                .isEqualTo(ChangeAuthority.OWNER_ADR);
        assertThat(cap.meta().policy().restart())
                .isEqualTo(RestartPolicy.RESTART_REQUIRED);

        var traces = registry.find("traces.sampling_rate_pct").orElseThrow();
        assertThat(traces.meta().policy().authority())
                .isEqualTo(ChangeAuthority.OPERATOR);
        assertThat(traces.meta().policy().restart())
                .isEqualTo(RestartPolicy.HOT);

        var thresholds = registry.find("reliability.degradation.thresholds_pct")
                .orElseThrow();
        assertThat(thresholds.defaultValue())
                .isEqualTo(new IntListVal(List.of(75, 82, 88, 93)));

        var delays = registry.find("retry.delays_seconds").orElseThrow();
        assertThat(delays.defaultValue())
                .isEqualTo(new IntListVal(List.of(5, 15, 45, 120)));
    }
}
