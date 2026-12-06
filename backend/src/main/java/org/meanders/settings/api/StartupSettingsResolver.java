// REQ: REQ-27-004
// REQ: REQ-27-005
package org.meanders.settings.api;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.SettingPolicy.RestartPolicy;

/** Resolves startup settings precedence (env vs DB) and deprecation notes. */
public interface StartupSettingsResolver {

    /** Non-fatal startup diagnostic for env/DB conflicts or deprecated keys. */
    public record StartupWarning(String code, String key, String detail) {
        public StartupWarning {
            if (Objects.requireNonNull(code, "code").isBlank()
                    || Objects.requireNonNull(key, "key").isBlank()
                    || Objects.requireNonNull(detail, "detail").isBlank()) {
                throw new IllegalArgumentException("blank warning field");
            }
        }
    }

    /** Validated startup settings and any non-fatal precedence warnings. */
    public record Resolution(
            ValidatedSettings settings, List<StartupWarning> warnings) {
        public Resolution {
            Objects.requireNonNull(settings, "settings");
            warnings = List.copyOf(
                    Objects.requireNonNull(warnings, "warnings"));
        }
    }

    /** Resolves startup settings precedence and collects warnings. */
    static Result<Resolution> resolve(
            SettingRegistry registry,
            SettingsValidator validator,
            Map<String, SettingValue> envValues,
            Map<String, SettingValue> dbValues,
            Map<String, String> deprecatedToReplacement) {
        Objects.requireNonNull(registry, "registry");
        Objects.requireNonNull(validator, "validator");
        Objects.requireNonNull(envValues, "envValues");
        Objects.requireNonNull(dbValues, "dbValues");
        Objects.requireNonNull(deprecatedToReplacement,
                "deprecatedToReplacement");

        List<StartupWarning> warnings = collectDeprecationWarnings(
                envValues, deprecatedToReplacement);
        Map<String, SettingValue> merged = mergeSettings(
                registry, envValues, dbValues, deprecatedToReplacement,
                warnings);
        return switch (validator.validateAll(merged)) {
            case Result.Err<ValidatedSettings> err -> Result.err(err.error());
            case Result.Ok<ValidatedSettings> ok ->
                    Result.ok(new Resolution(ok.value(), warnings));
        };
    }

    private static List<StartupWarning> collectDeprecationWarnings(
            Map<String, SettingValue> envValues,
            Map<String, String> deprecatedToReplacement) {
        List<StartupWarning> warnings = new ArrayList<>();
        for (var e : deprecatedToReplacement.entrySet()) {
            if (envValues.containsKey(e.getKey())) {
                warnings.add(new StartupWarning("SETTINGS.DEPRECATED_KEY",
                        e.getKey(), "Replace with " + e.getValue()));
            }
        }
        return warnings;
    }

    private static Map<String, SettingValue> mergeSettings(
            SettingRegistry registry,
            Map<String, SettingValue> envValues,
            Map<String, SettingValue> dbValues,
            Map<String, String> deprecated,
            List<StartupWarning> warnings) {
        Map<String, SettingValue> merged =
                new LinkedHashMap<>(registry.defaults());
        for (SettingSpec spec : registry.all()) {
            String key = spec.key();
            if (!deprecated.containsKey(key)) {
                mergeKnownKey(spec, envValues.get(key), dbValues.get(key),
                        merged, warnings);
            }
        }
        copyUnknownKeys(registry, envValues, deprecated, merged);
        copyUnknownKeys(registry, dbValues, deprecated, merged);
        return merged;
    }

    private static void mergeKnownKey(
            SettingSpec spec,
            @Nullable SettingValue envVal,
            @Nullable SettingValue dbVal,
            Map<String, SettingValue> merged,
            List<StartupWarning> warnings) {
        if (envVal != null && dbVal != null && !envVal.equals(dbVal)) {
            boolean restartYes = spec.meta().policy().restart()
                    == RestartPolicy.RESTART_REQUIRED;
            merged.put(spec.key(), restartYes ? envVal : dbVal);
            warnings.add(new StartupWarning("SETTINGS.ENV_DB_CONFLICT",
                    spec.key(),
                    restartYes ? "Environment won" : "Database won"));
        } else if (dbVal != null) {
            merged.put(spec.key(), dbVal);
        } else if (envVal != null) {
            merged.put(spec.key(), envVal);
        }
    }

    private static void copyUnknownKeys(
            SettingRegistry registry,
            Map<String, SettingValue> source,
            Map<String, String> deprecated,
            Map<String, SettingValue> merged) {
        for (var e : source.entrySet()) {
            if (!deprecated.containsKey(e.getKey())
                    && registry.find(e.getKey()).isEmpty()) {
                merged.put(e.getKey(), e.getValue());
            }
        }
    }
}
