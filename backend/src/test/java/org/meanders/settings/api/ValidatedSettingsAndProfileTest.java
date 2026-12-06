// REQ: REQ-27-001
// REQ: REQ-27-002
// REQ: REQ-27-003
package org.meanders.settings.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.math.BigDecimal;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.meanders.settings.api.SettingValue.BoolVal;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.SettingValue.FlagVal;
import org.meanders.settings.api.SettingValue.IntVal;

class ValidatedSettingsAndProfileTest {

    @Test
    void readsTypedSettingValuesAndRejectsMismatches() {
        ValidatedSettings vs = new ValidatedSettings(Map.of(
                "i", new IntVal(7),
                "d", new DecimalVal(new BigDecimal("1.5")),
                "bt", new BoolVal(true),
                "bf", new BoolVal(false),
                "ft", new FlagVal(true),
                "ff", new FlagVal(false)));

        assertThat(vs.values()).hasSize(6);
        assertThat(vs.intValue("i")).isEqualTo(7);
        assertThat(vs.decimalValue("d"))
                .isEqualByComparingTo(new BigDecimal("1.5"));
        assertThat(vs.boolValue("bt")).isTrue();
        assertThat(vs.boolValue("bf")).isFalse();
        assertThat(vs.flagEnabled("ft")).isTrue();
        assertThat(vs.flagEnabled("ff")).isFalse();

        assertThatThrownBy(() -> vs.require("missing"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("missing");
        assertThatThrownBy(() -> vs.intValue("d"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("not an integer setting");
        assertThatThrownBy(() -> vs.decimalValue("i"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("not a decimal setting");
        assertThatThrownBy(() -> vs.boolValue("i"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("not a boolean setting");
        assertThatThrownBy(() -> vs.flagEnabled("i"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("not a flag setting");
    }

    @Test
    void balancedProfileDelegatesToRegistryDefaults() {
        Map<String, SettingValue> defaults = Map.of("k", new IntVal(3));
        SettingRegistry stub = new SettingRegistry() {
            @Override public Optional<SettingSpec> find(String key) {
                return Optional.empty();
            }

            @Override public Collection<SettingSpec> all() {
                return List.of();
            }

            @Override public Set<String> keys() {
                return defaults.keySet();
            }

            @Override public Map<String, SettingValue> defaults() {
                return Map.of("k", new IntVal(3));
            }

            @Override public Collection<SettingSpec> flagSpecs() {
                return List.of();
            }
        };

        assertThat(ProfilePreset.BALANCED.toSettings(stub))
                .containsExactlyInAnyOrderEntriesOf(defaults);
    }
}
