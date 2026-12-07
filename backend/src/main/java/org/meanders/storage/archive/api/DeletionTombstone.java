// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.api;

import java.time.Instant;
import java.util.Objects;
import java.util.UUID;
import org.meanders.kernel.core.SiteId;

/**
 * One privacy deletion marker (Part 13). The sync
 * records a tombstone when it finds deleted or newly
 * restricted content; exports filter tombstoned rows
 * and restores re-apply the list before data is used.
 */
public record DeletionTombstone(
        UUID tombstoneId,
        SiteId siteId,
        String contentType,
        String contentId,
        Instant deletedAt,
        String reason) {

    public DeletionTombstone {
        Objects.requireNonNull(tombstoneId, "tombstoneId");
        Objects.requireNonNull(siteId, "siteId");
        checkBlank(contentType, "contentType");
        checkBlank(contentId, "contentId");
        Objects.requireNonNull(deletedAt, "deletedAt");
        checkBlank(reason, "reason");
    }

    private static void checkBlank(String value, String name) {
        Objects.requireNonNull(value, name);
        if (value.isBlank()) {
            throw new IllegalArgumentException(
                    name + " must be non-blank");
        }
    }
}
