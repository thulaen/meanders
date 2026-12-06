// REQ: REQ-26-007
package org.meanders.settings.internal;

import java.time.Clock;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.TreeSet;
import java.util.concurrent.ConcurrentHashMap;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.EntityTag;
import org.meanders.settings.api.EntityTag.IfMatch;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingValue;
import org.meanders.settings.api.SettingsRepository;
import org.meanders.settings.api.SettingsSnapshot;
import org.meanders.settings.api.SettingsValidator;
import org.meanders.settings.api.ValidatedSettings;
import org.meanders.settings.api.VersionConflict;
import org.meanders.settings.api.VersionConflict.SettingDiff;
import org.springframework.stereotype.Component;

/** Thread-safe in-memory versioned per-site settings repository. */
@Component
public final class InMemorySettingsRepository implements SettingsRepository {

    static final int MAX_HISTORY_PER_SITE = 64;

    private final SettingRegistry registry;
    private final SettingsValidator validator;
    private final Clock clock;
    private final ConcurrentHashMap<SiteId, SiteState> sites =
            new ConcurrentHashMap<>();

    public InMemorySettingsRepository(
            SettingRegistry registry,
            SettingsValidator validator,
            Clock clock) {
        this.registry = Objects.requireNonNull(registry, "registry");
        this.validator = Objects.requireNonNull(validator, "validator");
        this.clock = Objects.requireNonNull(clock, "clock");
    }

    @Override
    public SettingsSnapshot loadOrInitialize(SiteId siteId) {
        Objects.requireNonNull(siteId, "siteId");
        SiteState state = sites.computeIfAbsent(siteId, this::initSite);
        return state.current();
    }

    @Override
    public Optional<SettingsSnapshot> find(SiteId siteId) {
        SiteState state = sites.get(Objects.requireNonNull(siteId, "siteId"));
        return state == null ? Optional.empty() : Optional.of(state.current());
    }

    @Override
    public CasResult compareAndSet(
            SiteId siteId,
            long expectedVersion,
            Map<String, SettingValue> changes) {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(changes, "changes");
        if (expectedVersion < 0L) {
            return new CasResult.Invalid(new DomainError.Validation(
                    ErrorCode.of("SETTINGS.INVALID_VERSION"),
                    "Expected version must be >= 0",
                    ErrorMetadata.empty()));
        }
        SiteState state = sites.computeIfAbsent(siteId, this::initSite);
        return state.applyVersion(expectedVersion, changes, validator, clock);
    }

    @Override
    public CasResult compareAndSetIfMatch(
            SiteId siteId,
            @Nullable String ifMatchHeader,
            Map<String, SettingValue> changes) {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(changes, "changes");
        Optional<IfMatch> parsed = EntityTag.parseIfMatch(ifMatchHeader);
        if (parsed.isEmpty()) {
            return new CasResult.Invalid(new DomainError.Validation(
                    ErrorCode.of("SETTINGS.INVALID_IF_MATCH"),
                    "Missing or malformed If-Match ETag header",
                    ErrorMetadata.empty()));
        }
        SiteState state = sites.computeIfAbsent(siteId, this::initSite);
        return state.applyIfMatch(parsed.get(), changes, validator, clock);
    }

    private SiteState initSite(SiteId siteId) {
        ValidatedSettings defaults = validator.validateAll(registry.defaults())
                .orElseThrow();
        var initial = new SettingsSnapshot(
                siteId, 1L, EntityTag.strong(1L), defaults, clock.instant());
        return new SiteState(initial);
    }

    private static final class SiteState {
        private final LinkedHashMap<Long, SettingsSnapshot> history =
                new LinkedHashMap<>();
        private SettingsSnapshot current;

        SiteState(SettingsSnapshot initial) {
            this.current = initial;
            this.history.put(initial.version(), initial);
        }

        synchronized SettingsSnapshot current() {
            return current;
        }

        synchronized CasResult applyVersion(
                long expectedVersion,
                Map<String, SettingValue> changes,
                SettingsValidator validator,
                Clock clock) {
            if (expectedVersion != current.version()) {
                return new CasResult.Conflict(buildConflict(
                        expectedVersion, changes,
                        history.get(expectedVersion)));
            }
            return validateAndCommit(changes, validator, clock);
        }

        synchronized CasResult applyIfMatch(
                IfMatch ifMatch,
                Map<String, SettingValue> changes,
                SettingsValidator validator,
                Clock clock) {
            return switch (ifMatch) {
                case IfMatch.Wildcard _ ->
                        validateAndCommit(changes, validator, clock);
                case IfMatch.Tags t -> {
                    if (t.matches(current.etag())) {
                        yield validateAndCommit(changes, validator, clock);
                    }
                    long exp = t.tags().getFirst().version();
                    yield new CasResult.Conflict(buildConflict(
                            exp, changes, history.get(exp)));
                }
            };
        }

        private CasResult validateAndCommit(
                Map<String, SettingValue> changes,
                SettingsValidator validator,
                Clock clock) {
            Result<ValidatedSettings> validated = validator.validateOverrides(
                    current.settings().values(), changes);
            return switch (validated) {
                case Result.Err<ValidatedSettings> e ->
                        new CasResult.Invalid(e.error());
                case Result.Ok<ValidatedSettings> o -> {
                    long nextVer = current.version() + 1L;
                    var next = new SettingsSnapshot(
                            current.siteId(), nextVer,
                            EntityTag.strong(nextVer), o.value(),
                            clock.instant());
                    current = next;
                    history.put(nextVer, next);
                    if (history.size() > MAX_HISTORY_PER_SITE) {
                        Long oldest = history.keySet().iterator().next();
                        history.remove(oldest);
                    }
                    yield new CasResult.Applied(next);
                }
            };
        }

        private VersionConflict buildConflict(
                long expectedVersion,
                Map<String, SettingValue> changes,
                @Nullable SettingsSnapshot baseSnap) {
            Map<String, SettingValue> curMap = current.settings().values();
            Map<String, SettingValue> baseMap =
                    baseSnap == null ? Map.of() : baseSnap.settings().values();
            TreeSet<String> keys = new TreeSet<>(changes.keySet());
            for (var e : baseMap.entrySet()) {
                if (!e.getValue().equals(curMap.get(e.getKey()))) {
                    keys.add(e.getKey());
                }
            }
            List<SettingDiff> diffs = new ArrayList<>(keys.size());
            for (String key : keys) {
                SettingValue baseVal = baseMap.get(key);
                SettingValue curVal = curMap.get(key);
                boolean changed = baseVal != null && !baseVal.equals(curVal);
                diffs.add(new SettingDiff(
                        key, baseVal, changes.get(key), curVal, changed));
            }
            return new VersionConflict(
                    current.siteId(), expectedVersion, current.version(),
                    current.etag(), diffs);
        }
    }
}
