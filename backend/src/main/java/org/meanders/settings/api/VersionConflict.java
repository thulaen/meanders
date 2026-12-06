// REQ: REQ-26-007
package org.meanders.settings.api;

import java.util.List;
import java.util.Map;
import java.util.Objects;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;

/** Structured lost-update conflict detail and diff (REQ-26-007, Gap 257). */
public record VersionConflict(
        SiteId siteId,
        long expectedVersion,
        long actualVersion,
        EntityTag currentETag,
        List<SettingDiff> diffs) {

    /** Per-key deterministic difference produced on optimistic conflict. */
    public record SettingDiff(
            String key,
            @Nullable SettingValue baseValue,
            @Nullable SettingValue attemptedValue,
            @Nullable SettingValue currentValue,
            boolean changedSinceExpected) {

        public SettingDiff {
            if (Objects.requireNonNull(key, "key").isBlank()) {
                throw new IllegalArgumentException("blank diff key");
            }
        }
    }

    public VersionConflict {
        Objects.requireNonNull(siteId, "siteId");
        if (expectedVersion < 0L || actualVersion < 1L) {
            throw new IllegalArgumentException("invalid conflict versions");
        }
        Objects.requireNonNull(currentETag, "currentETag");
        diffs = List.copyOf(Objects.requireNonNull(diffs, "diffs"));
    }

    public DomainError.Conflict toDomainError() {
        String summary = "Settings version conflict for site: expected v"
                + expectedVersion + ", actual v" + actualVersion;
        ErrorMetadata meta = ErrorMetadata.of(Map.of(
                "expectedVersion", Long.toString(expectedVersion),
                "actualVersion", Long.toString(actualVersion),
                "etag", currentETag.headerValue(),
                "diffCount", Integer.toString(diffs.size())));
        return new DomainError.Conflict(
                ErrorCode.of("SETTINGS.VERSION_CONFLICT"), summary, meta);
    }
}
