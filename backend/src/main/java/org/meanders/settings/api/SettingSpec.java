// REQ: REQ-27-007
package org.meanders.settings.api;

import java.util.Objects;
import java.util.regex.Pattern;

/** Canonical Part 27 setting specification with self-validated default. */
public record SettingSpec(
        String key,
        int ownerPart,
        SettingValue defaultValue,
        SettingConstraint constraint,
        SettingPolicy.Meta meta) {

    private static final Pattern KEY_PATTERN =
            Pattern.compile("^[a-z][a-z0-9_]*\\.[a-z][a-z0-9_.]*$");

    public SettingSpec {
        Objects.requireNonNull(key, "key");
        if (!KEY_PATTERN.matcher(key).matches()) {
            throw new IllegalArgumentException("invalid setting key: " + key);
        }
        if (ownerPart < 1) {
            throw new IllegalArgumentException("ownerPart must be >= 1");
        }
        Objects.requireNonNull(defaultValue, "defaultValue");
        Objects.requireNonNull(constraint, "constraint");
        Objects.requireNonNull(meta, "meta");
        if (!constraint.accepts(defaultValue)) {
            throw new IllegalArgumentException(
                    "default out of range for " + key);
        }
    }

    public boolean isFlag() {
        return constraint instanceof SettingConstraint.FlagType;
    }
}
