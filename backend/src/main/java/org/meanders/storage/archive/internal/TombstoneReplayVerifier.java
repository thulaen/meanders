// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.internal;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import org.meanders.storage.archive.api.DeletionTombstone;

/**
 * Pure replay helper (no I/O, Gap 178). Exports
 * filter tombstoned rows out, and restores verify the
 * re-applied list before the data is used: deleted
 * content must never resurface after a restore.
 */
public final class TombstoneReplayVerifier {

    /** Creates a stateless helper (all static). */
    public TombstoneReplayVerifier() {
    }

    /**
     * Rows minus tombstoned ones: a row is dropped
     * when a tombstone for its site_id, content_type
     * and content_id has deleted_at at or before at.
     * Rows are Map snapshots carrying site_id,
     * content_type and content_id keys.
     */
    public static List<Map<String, String>> filterExport(
            List<Map<String, String>> rows,
            List<DeletionTombstone> tombstones,
            Instant at) {
        Set<String> dead = deadKeys(tombstones, at);
        List<Map<String, String>> kept =
                new ArrayList<>();
        for (Map<String, String> row : rows) {
            if (!dead.contains(keyOf(row))) {
                kept.add(row);
            }
        }
        return List.copyOf(kept);
    }

    /**
     * Restored rows that should have stayed deleted:
     * each returned row is a leak the caller must
     * remove. An empty list means the restore is
     * clean; this method reports, never throws.
     */
    public static List<Map<String, String>> verifyRestored(
            List<Map<String, String>> rows,
            List<DeletionTombstone> tombstones,
            Instant at) {
        Set<String> dead = deadKeys(tombstones, at);
        List<Map<String, String>> leaked =
                new ArrayList<>();
        for (Map<String, String> row : rows) {
            if (dead.contains(keyOf(row))) {
                leaked.add(row);
            }
        }
        return List.copyOf(leaked);
    }

    private static Set<String> deadKeys(
            List<DeletionTombstone> tombstones,
            Instant at) {
        Objects.requireNonNull(tombstones, "tombstones");
        Objects.requireNonNull(at, "at");
        Set<String> dead = new HashSet<>();
        for (DeletionTombstone tombstone : tombstones) {
            if (!tombstone.deletedAt().isAfter(at)) {
                dead.add(keyOf(tombstone));
            }
        }
        return dead;
    }

    private static String keyOf(
            DeletionTombstone tombstone) {
        return tombstone.siteId().value() + "|"
                + tombstone.contentType() + "|"
                + tombstone.contentId();
    }

    private static String keyOf(
            Map<String, String> row) {
        Objects.requireNonNull(row, "row");
        return row.get("site_id") + "|"
                + row.get("content_type") + "|"
                + row.get("content_id");
    }
}
