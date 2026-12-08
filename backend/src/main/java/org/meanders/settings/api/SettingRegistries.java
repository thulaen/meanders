// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.settings.api;

import java.util.Objects;
import org.meanders.settings.internal.DefaultSettingRegistry;
import org.meanders.settings.internal.DefaultSettingsValidator;

/**
 * Public entry point for the canonical Part 27 registry.
 * Modules outside settings must not touch internal catalogs.
 */
public final class SettingRegistries {

    private SettingRegistries() {
    }

    /** The canonical registry with every Part 27 default. */
    public static SettingRegistry defaults() {
        return new DefaultSettingRegistry();
    }

    /** Validates against a registry without touching internals. */
    public static SettingsValidator validator(
            SettingRegistry registry) {
        Objects.requireNonNull(registry, "registry");
        return new DefaultSettingsValidator(registry);
    }
}
