// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.operations.startup.api;

import java.nio.file.Path;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import javax.sql.DataSource;
import org.jspecify.annotations.Nullable;
import org.meanders.security.api.SecretLoader;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingValue;
import org.meanders.settings.api.SettingsValidator;

/**
 * Everything the walking-skeleton startup gate needs in one
 * value: validated settings inputs, secret inputs, and the
 * migration target. Callers build it; the gate never reads
 * ambient state, so Given/When/Then stays hermetic.
 */
public record StartupRequest(
        SettingRegistry registry,
        SettingsValidator validator,
        SecretLoader secretLoader,
        Map<String, SettingValue> envValues,
        Map<String, SettingValue> dbValues,
        Map<String, String> deprecatedToReplacement,
        Map<String, String> moduleLocations,
        Path secretDir,
        Set<String> requiredSecrets,
        @Nullable DataSource dataSource) {
    public StartupRequest {
        Objects.requireNonNull(registry, "registry");
        Objects.requireNonNull(validator, "validator");
        Objects.requireNonNull(secretLoader, "secretLoader");
        Objects.requireNonNull(envValues, "envValues");
        Objects.requireNonNull(dbValues, "dbValues");
        Objects.requireNonNull(deprecatedToReplacement,
                "deprecatedToReplacement");
        Objects.requireNonNull(moduleLocations,
                "moduleLocations");
        Objects.requireNonNull(secretDir, "secretDir");
        Objects.requireNonNull(requiredSecrets, "requiredSecrets");
        envValues = Map.copyOf(envValues);
        dbValues = Map.copyOf(dbValues);
        deprecatedToReplacement =
                Map.copyOf(deprecatedToReplacement);
        moduleLocations = Collections.unmodifiableMap(
                new LinkedHashMap<>(moduleLocations));
        requiredSecrets = Set.copyOf(requiredSecrets);
    }

    /** Flyway migration runs only when a DataSource is present. */
    public boolean migrates() {
        return dataSource != null;
    }
}
