// REQ: REQ-27-004
package org.meanders.settings.api;

import java.util.List;
import java.util.Map;
import java.util.Objects;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;

/** Governed settings update SPI enforcing authority, restart, and audit. */
public interface SettingsService {

    /** Whether updates apply live or are staged until next restart. */
    enum UpdateMode {
        LIVE,
        STAGED_FOR_RESTART
    }

    /** Outcome of a governed settings mutation. */
    sealed interface UpdateResult
            permits UpdateResult.Applied,
                    UpdateResult.Conflict,
                    UpdateResult.Denied,
                    UpdateResult.RestartRequired,
                    UpdateResult.Invalid {

        record Applied(
                SettingsSnapshot snapshot,
                boolean restartRequired) implements UpdateResult {
            public Applied {
                Objects.requireNonNull(snapshot, "snapshot");
            }
        }

        record Conflict(VersionConflict conflict) implements UpdateResult {
            public Conflict { Objects.requireNonNull(conflict, "conflict"); }
        }

        record Denied(DomainError error) implements UpdateResult {
            public Denied { Objects.requireNonNull(error, "error"); }
        }

        record RestartRequired(
                List<String> keys, DomainError error) implements UpdateResult {
            public RestartRequired {
                keys = List.copyOf(Objects.requireNonNull(keys, "keys"));
                if (keys.isEmpty()) {
                    throw new IllegalArgumentException("keys must not empty");
                }
                Objects.requireNonNull(error, "error");
            }
        }

        record Invalid(DomainError error) implements UpdateResult {
            public Invalid { Objects.requireNonNull(error, "error"); }
        }
    }

    SettingsSnapshot loadOrInitialize(SiteId siteId);

    UpdateResult update(
            SiteId siteId,
            long expectedVersion,
            Map<String, SettingValue> changes,
            ChangePrincipal principal,
            UpdateMode mode);

    UpdateResult updateIfMatch(
            SiteId siteId,
            @Nullable String ifMatchHeader,
            Map<String, SettingValue> changes,
            ChangePrincipal principal,
            UpdateMode mode);
}
