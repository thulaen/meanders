// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.operations.startup.api;

import java.util.List;
import java.util.Objects;
import org.meanders.settings.api.StartupSettingsResolver.StartupWarning;
import org.meanders.settings.api.ValidatedSettings;

/**
 * What a successful walking-skeleton start proves: validated
 * settings, any precedence warnings, and per-module Flyway
 * migrations applied in layer order.
 */
public record StartupReport(
        ValidatedSettings settings,
        List<StartupWarning> warnings,
        List<ModuleMigration> applied) {
    public StartupReport {
        Objects.requireNonNull(settings, "settings");
        Objects.requireNonNull(warnings, "warnings");
        Objects.requireNonNull(applied, "applied");
        warnings = List.copyOf(warnings);
        applied = List.copyOf(applied);
    }

    /** One module schema migrated, with its applied count. */
    public record ModuleMigration(String module, int applied) {
        public ModuleMigration {
            Objects.requireNonNull(module, "module");
            if (applied < 0) {
                throw new IllegalArgumentException(
                        "applied must be >= 0");
            }
        }
    }
}
