// REQ: REQ-27-008
// REQ: REQ-32-006
package org.meanders.settings.internal;

import dev.openfeature.sdk.ErrorCode;
import dev.openfeature.sdk.EvaluationContext;
import dev.openfeature.sdk.FeatureProvider;
import dev.openfeature.sdk.Metadata;
import dev.openfeature.sdk.ProviderEvaluation;
import dev.openfeature.sdk.Reason;
import dev.openfeature.sdk.Value;
import java.util.Objects;
import java.util.UUID;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.SiteId;
import org.meanders.settings.api.SettingsRepository;
import org.springframework.stereotype.Component;

/** OpenFeature provider backed by SettingsRepository and M1.10 switches. */
@Component
public final class SettingsFeatureFlagProvider implements FeatureProvider {

    private final OpenFeatureFlagCatalog catalog;
    private final SettingsRepository repository;
    private final M110KillSwitchRegistry killSwitches;

    public SettingsFeatureFlagProvider(
            OpenFeatureFlagCatalog catalog,
            SettingsRepository repository,
            M110KillSwitchRegistry killSwitches) {
        this.catalog = Objects.requireNonNull(catalog, "catalog");
        this.repository = Objects.requireNonNull(repository, "repository");
        this.killSwitches = Objects.requireNonNull(
                killSwitches, "killSwitches");
    }

    @Override
    public Metadata getMetadata() {
        return () -> "meanders-settings";
    }

    @Override
    public ProviderEvaluation<Boolean> getBooleanEvaluation(
            String key, Boolean defaultValue, EvaluationContext ctx) {
        Objects.requireNonNull(key, "key");
        Objects.requireNonNull(ctx, "ctx");
        if (catalog.find(key).isEmpty()) {
            return boolErr(Reason.ERROR, ErrorCode.FLAG_NOT_FOUND,
                    "Unknown flag: " + key);
        }
        if (killSwitches.isKilled(key)) {
            return boolErr(Reason.DISABLED, null,
                    "Disabled by M1.10 kill switch");
        }
        SiteId siteId = parseSiteId(ctx.getTargetingKey());
        if (siteId == null) {
            return boolErr(Reason.ERROR, ErrorCode.TARGETING_KEY_MISSING,
                    "Valid UUID targetingKey required");
        }
        boolean enabled = repository.find(siteId)
                .map(snap -> snap.settings().flagEnabled(key))
                .orElse(false);
        return ProviderEvaluation.<Boolean>builder()
                .value(enabled)
                .variant(enabled ? "on" : "off")
                .reason(Reason.TARGETING_MATCH.name())
                .build();
    }

    @Override public ProviderEvaluation<String> getStringEvaluation(
            String key, String defaultValue, EvaluationContext ctx) {
        return typeMismatch(defaultValue, key);
    }

    @Override public ProviderEvaluation<Integer> getIntegerEvaluation(
            String key, Integer defaultValue, EvaluationContext ctx) {
        return typeMismatch(defaultValue, key);
    }

    @Override public ProviderEvaluation<Double> getDoubleEvaluation(
            String key, Double defaultValue, EvaluationContext ctx) {
        return typeMismatch(defaultValue, key);
    }

    @Override public ProviderEvaluation<Value> getObjectEvaluation(
            String key, Value defaultValue, EvaluationContext ctx) {
        return typeMismatch(defaultValue, key);
    }

    private static @Nullable SiteId parseSiteId(@Nullable String targetingKey) {
        if (targetingKey == null || targetingKey.isBlank()) {
            return null;
        }
        try {
            return new SiteId(UUID.fromString(targetingKey));
        } catch (IllegalArgumentException ex) {
            return null;
        }
    }

    private static ProviderEvaluation<Boolean> boolErr(
            Reason reason, @Nullable ErrorCode code, String message) {
        var b = ProviderEvaluation.<Boolean>builder()
                .value(Boolean.FALSE)
                .variant("off")
                .reason(reason.name())
                .errorMessage(message);
        if (code != null) {
            b.errorCode(code);
        }
        return b.build();
    }

    private static <T> ProviderEvaluation<T> typeMismatch(
            T defaultValue, String key) {
        return ProviderEvaluation.<T>builder()
                .value(defaultValue)
                .reason(Reason.ERROR.name())
                .errorCode(ErrorCode.TYPE_MISMATCH)
                .errorMessage("Boolean flag only: " + key)
                .build();
    }
}
