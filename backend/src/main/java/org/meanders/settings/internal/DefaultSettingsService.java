// REQ: REQ-27-004
package org.meanders.settings.internal;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;
import org.meanders.observability.api.AuditEvent;
import org.meanders.observability.api.AuditEvent.Actor;
import org.meanders.observability.api.AuditEvent.Outcome;
import org.meanders.observability.api.AuditEvent.Session;
import org.meanders.observability.api.AuditEvent.SiteScope;
import org.meanders.observability.api.AuditEvent.Target;
import org.meanders.observability.api.AuditLogWriter;
import org.meanders.observability.api.ModuleHealthReporter;
import org.meanders.observability.api.ModuleHealthReporter.HotConfig;
import org.meanders.settings.api.ChangePrincipal;
import org.meanders.settings.api.SettingPolicy.RestartPolicy;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingSpec;
import org.meanders.settings.api.SettingValue;
import org.meanders.settings.api.SettingsRepository;
import org.meanders.settings.api.SettingsRepository.CasResult;
import org.meanders.settings.api.SettingsService;
import org.meanders.settings.api.SettingsSnapshot;
import org.meanders.settings.api.ValidatedSettings;
import org.meanders.settings.events.SettingsChangedEvent;
import org.springframework.boot.autoconfigure.condition.ConditionalOnBean;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Component;

/** Default SettingsService enforcing authority, restart policy, and audit. */
@Component
@ConditionalOnBean({AuditLogWriter.class, ModuleHealthReporter.class})
public final class DefaultSettingsService implements SettingsService {

    private static final Set<String> HOT_OBS_KEYS = Set.of(
            "logs.retention_days",
            "traces.sampling_rate_pct",
            "aegis.lessons_cache.ttl_minutes");

    private final SettingRegistry registry;
    private final SettingsRepository repository;
    private final AuditLogWriter auditLog;
    private final ModuleHealthReporter healthReporter;
    private final ApplicationEventPublisher events;

    public DefaultSettingsService(
            SettingRegistry registry,
            SettingsRepository repository,
            AuditLogWriter auditLog,
            ModuleHealthReporter healthReporter,
            ApplicationEventPublisher events) {
        this.registry = Objects.requireNonNull(registry, "registry");
        this.repository = Objects.requireNonNull(repository, "repository");
        this.auditLog = Objects.requireNonNull(auditLog, "auditLog");
        this.healthReporter = Objects.requireNonNull(
                healthReporter, "healthReporter");
        this.events = Objects.requireNonNull(events, "events");
    }

    @Override
    public SettingsSnapshot loadOrInitialize(SiteId siteId) {
        return repository.loadOrInitialize(
                Objects.requireNonNull(siteId, "siteId"));
    }

    @Override
    public UpdateResult update(
            SiteId siteId, long expectedVersion,
            Map<String, SettingValue> changes, ChangePrincipal principal,
            UpdateMode mode) {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(changes, "changes");
        Objects.requireNonNull(principal, "principal");
        Objects.requireNonNull(mode, "mode");
        UpdateResult gate = checkPolicy(siteId, changes, principal, mode);
        if (gate != null) {
            return gate;
        }
        CasResult res = repository.compareAndSet(
                siteId, expectedVersion, changes);
        return finalizeUpdate(siteId, changes, principal, res);
    }

    @Override
    public UpdateResult updateIfMatch(
            SiteId siteId, @Nullable String ifMatchHeader,
            Map<String, SettingValue> changes, ChangePrincipal principal,
            UpdateMode mode) {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(changes, "changes");
        Objects.requireNonNull(principal, "principal");
        Objects.requireNonNull(mode, "mode");
        UpdateResult gate = checkPolicy(siteId, changes, principal, mode);
        if (gate != null) {
            return gate;
        }
        CasResult res = repository.compareAndSetIfMatch(
                siteId, ifMatchHeader, changes);
        return finalizeUpdate(siteId, changes, principal, res);
    }

    private @Nullable UpdateResult checkPolicy(
            SiteId siteId, Map<String, SettingValue> changes,
            ChangePrincipal principal, UpdateMode mode) {
        if (changes.isEmpty()) {
            return new UpdateResult.Invalid(SettingErrors.validation(
                    "SETTINGS.EMPTY_UPDATE", "No settings provided", Map.of()));
        }
        List<String> restartKeys = new ArrayList<>();
        for (String key : new TreeMap<>(changes).keySet()) {
            SettingSpec spec = registry.find(key).orElse(null);
            if (spec == null) {
                return new UpdateResult.Invalid(SettingErrors.validation(
                        "SETTINGS.UNKNOWN_KEY", "Unknown setting: " + key,
                        Map.of("key", key)));
            }
            var policy = spec.meta().policy();
            if (!principal.permits(policy.authority())) {
                audit(siteId, principal, 0L,
                        "authority denied for " + key, changes.keySet());
                return deniedError(key, policy.authority().label());
            }
            if (policy.restart() == RestartPolicy.RESTART_REQUIRED) {
                restartKeys.add(key);
            }
        }
        if (mode == UpdateMode.LIVE && !restartKeys.isEmpty()) {
            return new UpdateResult.RestartRequired(restartKeys,
                    SettingErrors.validation("SETTINGS.RESTART_REQUIRED",
                            "Restart required for " + restartKeys.getFirst(),
                            Map.of("key", restartKeys.getFirst())));
        }
        return null;
    }

    private static UpdateResult.Denied deniedError(
            String key, String required) {
        return new UpdateResult.Denied(new DomainError.PolicyDenied(
                ErrorCode.of("SETTINGS.AUTHORITY_DENIED"),
                SettingErrors.sanitize("Authority denied for " + key, "denied"),
                ErrorMetadata.of(Map.of("key", key, "required", required))));
    }

    private UpdateResult finalizeUpdate(
            SiteId siteId, Map<String, SettingValue> changes,
            ChangePrincipal principal, CasResult res) {
        return switch (res) {
            case CasResult.Conflict c ->
                    new UpdateResult.Conflict(c.conflict());
            case CasResult.Invalid i -> new UpdateResult.Invalid(i.error());
            case CasResult.Applied a -> {
                SettingsSnapshot snap = a.snapshot();
                boolean restartReq = anyRestartRequired(changes.keySet());
                audit(siteId, principal, snap.version(),
                        "settings updated", changes.keySet());
                events.publishEvent(SettingsChangedEvent.of(
                        siteId, snap.version(), changes.keySet(), restartReq));
                pushObservabilityIfChanged(changes.keySet(), snap.settings());
                yield new UpdateResult.Applied(snap, restartReq);
            }
        };
    }

    private boolean anyRestartRequired(Set<String> keys) {
        for (String key : keys) {
            SettingSpec spec = registry.find(key).orElseThrow();
            if (spec.meta().policy().restart()
                    == RestartPolicy.RESTART_REQUIRED) {
                return true;
            }
        }
        return false;
    }

    private void pushObservabilityIfChanged(
            Set<String> keys, ValidatedSettings s) {
        for (String key : keys) {
            if (HOT_OBS_KEYS.contains(key)) {
                healthReporter.pushConfig(new HotConfig(
                        s.intValue("logs.retention_days"),
                        s.intValue("traces.sampling_rate_pct"),
                        s.intValue("aegis.lessons_cache.ttl_minutes")));
                return;
            }
        }
    }

    private void audit(
            SiteId siteId, ChangePrincipal p, long ver,
            String summary, Set<String> keys) {
        Outcome outcome = ver == 0L ? Outcome.DENIED : Outcome.ALLOWED;
        var actor = new Actor(p.auditActorType(), p.actorId(), p.role().name(),
                p.authMethod(), p.clientId(), null);
        var target = new Target("settings.update", "site_settings",
                siteId.value().toString(), outcome, summary);
        var corr = new CorrelationId("settings-" + ver);
        Map<String, String> details = new TreeMap<>();
        details.put("version", Long.toString(ver));
        details.put("keys", String.join(",", new TreeSet<>(keys)));
        if (p.adrRef() != null) {
            details.put("adr", p.adrRef());
        }
        auditLog.record(new AuditEvent(
                SiteScope.of(siteId), actor, Session.clean(),
                target, corr, details), summary);
    }
}
