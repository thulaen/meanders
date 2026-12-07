// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.api;

import java.sql.SQLException;
import java.time.Instant;
import java.util.List;
import org.meanders.kernel.core.SiteId;

/**
 * Privacy deletion tombstone log (Part 13, Gap 178).
 * A tombstone is kept for as long as the oldest
 * retained backup, and is never removed while any
 * backup that could hold the deleted data exists.
 * Backups follow the tombstone list on restore: the
 * verifier re-applies every tombstone whose deleted_at
 * is at or before the restore point before the data
 * is used (REQ-14-063 carries no personal data here;
 * tombstones hold identifiers, never content).
 */
public interface TombstoneLog {

    /**
     * Records one deletion marker, replacing any
     * earlier marker for the same content.
     */
    void record(DeletionTombstone tombstone)
            throws SQLException;

    /**
     * True when content was deleted at or before the
     * given instant (deleted_at <= at).
     */
    boolean isDeleted(
            SiteId siteId,
            String contentType,
            String contentId,
            Instant at) throws SQLException;

    /**
     * Tombstones deleted at or after since, ordered
     * by deleted_at then tombstone id.
     */
    List<DeletionTombstone> exportSince(Instant since)
            throws SQLException;
}
