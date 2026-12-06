// REQ: REQ-27-002
// REQ: REQ-27-003
package org.meanders.settings.api;

import java.math.BigDecimal;
import java.util.Map;
import java.util.Objects;
import org.meanders.settings.api.SettingValue.BoolVal;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.SettingValue.FlagVal;
import org.meanders.settings.api.SettingValue.IntVal;

/** Immutable snapshot of validated Part 27 setting values. */
public record ValidatedSettings(Map<String, SettingValue> values) {

    public ValidatedSettings {
        values = Map.copyOf(Objects.requireNonNull(values, "values"));
    }

    public SettingValue require(String key) {
        SettingValue v = values.get(Objects.requireNonNull(key, "key"));
        if (v == null) {
            throw new IllegalArgumentException("missing setting: " + key);
        }
        return v;
    }

    public int intValue(String key) {
        if (require(key) instanceof IntVal iv) {
            return iv.value();
        }
        throw new IllegalArgumentException("not an integer setting: " + key);
    }

    public BigDecimal decimalValue(String key) {
        if (require(key) instanceof DecimalVal dv) {
            return dv.value();
        }
        throw new IllegalArgumentException("not a decimal setting: " + key);
    }

    public boolean boolValue(String key) {
        if (require(key) instanceof BoolVal bv) {
            return bv.value();
        }
        throw new IllegalArgumentException("not a boolean setting: " + key);
    }

    public boolean flagEnabled(String key) {
        if (require(key) instanceof FlagVal fv) {
            return fv.enabled();
        }
        throw new IllegalArgumentException("not a flag setting: " + key);
    }
}
