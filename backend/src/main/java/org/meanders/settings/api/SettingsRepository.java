// REQ: REQ-26-007
package org.meanders.settings.api;

import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;

/** Versioned per-site settings repository SPI with optimistic CAS. */
public interface SettingsRepository {

    /** Outcome of a compare-and-set settings mutation. */
    sealed interface CasResult
            permits CasResult.Applied, CasResult.Conflict, CasResult.Invalid {

        record Applied(SettingsSnapshot snapshot) implements CasResult {
            public Applied { Objects.requireNonNull(snapshot, "snapshot"); }
        }

        record Conflict(VersionConflict conflict) implements CasResult {
            public Conflict { Objects.requireNonNull(conflict, "conflict"); }
        }

        record Invalid(DomainError error) implements CasResult {
            public Invalid { Objects.requireNonNull(error, "error"); }
        }
    }

    SettingsSnapshot loadOrInitialize(SiteId siteId);

    Optional<SettingsSnapshot> find(SiteId siteId);

    CasResult compareAndSet(
            SiteId siteId,
            long expectedVersion,
            Map<String, SettingValue> changes);

    CasResult compareAndSetIfMatch(
            SiteId siteId,
            @Nullable String ifMatchHeader,
            Map<String, SettingValue> changes);
}
