// REQ: REQ-27-002
// REQ: REQ-27-003
package org.meanders.settings.internal;

import java.time.LocalTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingSpec;
import org.meanders.settings.api.SettingValue;
import org.meanders.settings.api.SettingValue.IntListVal;
import org.meanders.settings.api.SettingValue.WallTimeVal;
import org.meanders.settings.api.SettingValue.WeekendTimeVal;
import org.meanders.settings.api.SettingsValidator;
import org.meanders.settings.api.ValidatedSettings;
import org.meanders.settings.api.WeekendTime;
import org.springframework.stereotype.Component;

/** Validates all Part 27 single-setting bounds and cross-field invariants. */
@Component
public final class DefaultSettingsValidator implements SettingsValidator {

    private final SettingRegistry registry;

    public DefaultSettingsValidator(SettingRegistry registry) {
        this.registry = Objects.requireNonNull(registry, "registry");
    }

    @Override
    public Result<ValidatedSettings> validateAll(
            Map<String, SettingValue> values) {
        Objects.requireNonNull(values, "values");
        Optional<DomainError> singleErr = validateEntries(values);
        if (singleErr.isPresent()) {
            return Result.err(singleErr.get());
        }
        var validated = new ValidatedSettings(values);
        Optional<DomainError> crossErr = validateCrossField(validated);
        return crossErr.<Result<ValidatedSettings>>map(Result::err)
                .orElseGet(() -> Result.ok(validated));
    }

    @Override
    public Result<ValidatedSettings> validateOverrides(
            Map<String, SettingValue> base,
            Map<String, SettingValue> overrides) {
        Objects.requireNonNull(base, "base");
        Objects.requireNonNull(overrides, "overrides");
        Map<String, SettingValue> merged = new LinkedHashMap<>(base);
        merged.putAll(overrides);
        return validateAll(merged);
    }

    private Optional<DomainError> validateEntries(
            Map<String, SettingValue> values) {
        for (var e : values.entrySet()) {
            SettingSpec spec = registry.find(e.getKey()).orElse(null);
            if (spec == null) {
                return Optional.of(SettingErrors.validation(
                        "SETTINGS.UNKNOWN_KEY",
                        "Unknown setting key: " + e.getKey(),
                        Map.of("setting", e.getKey())));
            }
            if (!spec.constraint().accepts(e.getValue())) {
                String actual = e.getValue().displayValue();
                return Optional.of(SettingErrors.validation(
                        "SETTINGS.OUT_OF_RANGE",
                        "Setting " + spec.key() + " value " + actual
                                + " outside " + spec.constraint().describe(),
                        Map.of("setting", spec.key(),
                                "allowed", spec.constraint().describe())));
            }
        }
        for (String required : registry.keys()) {
            if (!values.containsKey(required)) {
                return Optional.of(SettingErrors.validation(
                        "SETTINGS.MISSING_KEY",
                        "Missing required setting: " + required,
                        Map.of("setting", required)));
            }
        }
        return Optional.empty();
    }

    private Optional<DomainError> validateCrossField(ValidatedSettings s) {
        return checkLeaseAndPagination(s)
                .or(() -> checkStorageAndWindows(s))
                .or(() -> checkChunkingAndAddonAndLedger(s))
                .or(() -> checkSharesAndRetries(s))
                .or(() -> Part34ResourceProof.verify(s));
    }

    private Optional<DomainError> checkLeaseAndPagination(ValidatedSettings s) {
        if (2L * s.intValue("lease.heartbeat_seconds")
                >= s.intValue("lease.duration_seconds")) {
            return inv("lease.heartbeat_seconds",
                    "lease.heartbeat_seconds must be < duration_seconds / 2");
        }
        if (s.intValue("pagination.default_size")
                > s.intValue("pagination.max_size")) {
            return inv("pagination.default_size",
                    "pagination.default_size must be <= pagination.max_size");
        }
        int low = s.intValue("opensearch.watermark.low_pct");
        int high = s.intValue("opensearch.watermark.high_pct");
        int flood = s.intValue("opensearch.watermark.flood_stage_pct");
        if (low >= high || high >= flood) {
            return inv("opensearch.watermark",
                    "opensearch watermarks must satisfy low < high < flood");
        }
        return Optional.empty();
    }

    private Optional<DomainError> checkStorageAndWindows(ValidatedSettings s) {
        int hard = s.intValue("storage.free_hard_pct");
        int stop = s.intValue("storage.free_stop_pct");
        int warn = s.intValue("storage.free_warn_pct");
        if (hard >= stop || stop >= warn) {
            return inv("storage.free",
                    "storage.free_* must satisfy hard < stop < warn");
        }
        LocalTime qs = ((WallTimeVal) s.require(
                "scheduler.quiet_hours_start")).value();
        LocalTime qe = ((WallTimeVal) s.require(
                "scheduler.quiet_hours_end")).value();
        if (qs.equals(qe)) {
            return inv("scheduler.quiet_hours",
                    "scheduler.quiet_hours_start must differ from end");
        }
        WeekendTime ws = ((WeekendTimeVal) s.require(
                "weekend.window_start")).value();
        WeekendTime we = ((WeekendTimeVal) s.require(
                "weekend.window_end")).value();
        if (we.compareTo(ws) <= 0) {
            return inv("weekend.window",
                    "weekend.window_end must be later than start");
        }
        return Optional.empty();
    }

    private Optional<DomainError> checkChunkingAndAddonAndLedger(
            ValidatedSettings s) {
        int minT = s.intValue("chunking.min_tokens");
        int dayMax = s.intValue("chunking.day_max_tokens");
        int target = s.intValue("chunking.target_tokens");
        int maxT = s.intValue("chunking.max_tokens");
        if (dayMax > maxT || minT >= target || target > maxT) {
            return inv("chunking",
                    "chunking token sizes violate Part 27 ordering");
        }
        if (s.intValue("addon.health.green_max_intervals")
                >= s.intValue("addon.health.amber_max_intervals")) {
            return inv("addon.health",
                    "addon.health.green_max_intervals must be < amber");
        }
        if (s.intValue("ledger.link.total_min")
                > s.intValue("ledger.link.total_max")) {
            return inv("ledger.link",
                    "ledger.link.total_min must be <= total_max");
        }
        return Optional.empty();
    }

    private Optional<DomainError> checkSharesAndRetries(ValidatedSettings s) {
        int shareSum = s.intValue("scheduler.share.live_sync_pct")
                + s.intValue("scheduler.share.interactive_pct")
                + s.intValue("scheduler.share.backfill_pct")
                + s.intValue("scheduler.share.training_pct")
                + s.intValue("scheduler.share.maintenance_pct");
        if (shareSum != 100) {
            return inv("scheduler.share",
                    "scheduler.share.* settings must sum to 100");
        }
        int maxAttempts = s.intValue("retry.max_attempts");
        List<Integer> delays = ((IntListVal) s.require(
                "retry.delays_seconds")).values();
        if (delays.size() != maxAttempts - 1) {
            return inv("retry.delays_seconds",
                    "retry.delays_seconds length must equal max_attempts - 1");
        }
        return Optional.empty();
    }

    private static Optional<DomainError> inv(String key, String message) {
        return Optional.of(SettingErrors.validation(
                "SETTINGS.INVARIANT_VIOLATION", message,
                Map.of("invariant", key)));
    }
}
