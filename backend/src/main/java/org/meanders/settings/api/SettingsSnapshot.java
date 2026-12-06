// REQ: REQ-26-007
package org.meanders.settings.api;

import java.time.Instant;
import java.util.Objects;
import org.meanders.kernel.core.SiteId;

/** Versioned immutable snapshot of a site's validated settings. */
public record SettingsSnapshot(
        SiteId siteId,
        long version,
        EntityTag etag,
        ValidatedSettings settings,
        Instant updatedAt) {

    public SettingsSnapshot {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(etag, "etag");
        if (etag.weak() || etag.version() != version) {
            throw new IllegalArgumentException("etag must match version");
        }
        Objects.requireNonNull(settings, "settings");
        Objects.requireNonNull(updatedAt, "updatedAt");
    }
}
