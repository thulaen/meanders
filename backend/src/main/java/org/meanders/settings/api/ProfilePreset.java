// REQ: REQ-27-001
package org.meanders.settings.api;

import java.util.Map;
import java.util.Objects;

/** Named operational resource profile presets (ADR-0076, Part 27, Part 34). */
public enum ProfilePreset {
    BALANCED;

    /** Returns the full default setting values for this profile preset. */
    public Map<String, SettingValue> toSettings(SettingRegistry registry) {
        Objects.requireNonNull(registry, "registry");
        return switch (this) {
            case BALANCED -> registry.defaults();
        };
    }
}
