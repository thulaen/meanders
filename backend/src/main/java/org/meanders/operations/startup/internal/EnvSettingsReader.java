// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.operations.startup.internal;

import com.google.common.base.Splitter;
import java.math.BigDecimal;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.function.Function;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingValue;
import org.meanders.settings.api.WeekendTime;

/**
 * Reads raw environment strings into typed setting values using
 * each key's registry default as the type witness. Only
 * registry-known keys bind (unknown names are ignored, matching
 * Spring Boot relaxed binding); unparsable values fail typed.
 * Range checks stay with the validator where they belong.
 */
public final class EnvSettingsReader {

    /** Creates a stateless helper (all behaviour is static). */
    public EnvSettingsReader() {
    }

    /** Reads every present key; absent keys keep registry defaults. */
    public static Result<Map<String, SettingValue>> read(
            SettingRegistry registry,
            Function<String, @Nullable String> lookup) {
        Objects.requireNonNull(registry, "registry");
        Objects.requireNonNull(lookup, "lookup");
        Map<String, SettingValue> out = new LinkedHashMap<>();
        for (String key : registry.keys()) {
            String raw = lookup.apply(key);
            if (raw == null || raw.isBlank()) {
                continue;
            }
            SettingValue witness = registry.find(key)
                    .orElseThrow().defaultValue();
            try {
                out.put(key, parse(witness, raw.strip()));
            } catch (IllegalArgumentException e) {
                return Result.err(new DomainError.Validation(
                        ErrorCode.of("SETTINGS.BAD_ENV_VALUE"),
                        "Environment value for " + key
                                + " is not a valid "
                                + witness.getClass().getSimpleName()
                                + ": " + e.getMessage()));
            }
        }
        return Result.ok(Map.copyOf(out));
    }

    private static SettingValue parse(SettingValue witness,
            String raw) {
        return switch (witness) {
            case SettingValue.IntVal ignored ->
                    new SettingValue.IntVal(Integer.parseInt(raw));
            case SettingValue.DecimalVal ignored ->
                    new SettingValue.DecimalVal(
                            new BigDecimal(raw));
            case SettingValue.BoolVal ignored ->
                    new SettingValue.BoolVal(parseBool(raw));
            case SettingValue.FlagVal ignored ->
                    new SettingValue.FlagVal(parseBool(raw));
            case SettingValue.EnumVal ignored ->
                    new SettingValue.EnumVal(raw);
            case SettingValue.WallTimeVal ignored ->
                    new SettingValue.WallTimeVal(
                            LocalTime.parse(raw));
            case SettingValue.WeekendTimeVal ignored ->
                    new SettingValue.WeekendTimeVal(
                            WeekendTime.parse(raw));
            case SettingValue.IntListVal ignored ->
                    new SettingValue.IntListVal(parseInts(raw));
        };
    }

    private static boolean parseBool(String raw) {
        if (raw.equalsIgnoreCase("true")) {
            return true;
        }
        if (raw.equalsIgnoreCase("false")) {
            return false;
        }
        throw new IllegalArgumentException(
                "not a boolean: " + raw);
    }

    private static List<Integer> parseInts(String raw) {
        List<Integer> out = new ArrayList<>();
        for (String part
                : Splitter.on(',').trimResults().split(raw)) {
            out.add(Integer.valueOf(part));
        }
        return List.copyOf(out);
    }
}
