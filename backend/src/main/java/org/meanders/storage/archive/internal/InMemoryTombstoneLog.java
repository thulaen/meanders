// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.internal;

import java.sql.SQLException;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import org.meanders.kernel.core.SiteId;
import org.meanders.storage.archive.api.DeletionTombstone;
import org.meanders.storage.archive.api.TombstoneLog;

/**
 * Thread-safe in-memory tombstone log for tests and
 * single-host use. Bounded: past capacity the eldest
 * inserted marker is evicted first, so this log is
 * NOT retention-safe (eviction can drop a marker
 * while a backup still holds the deleted data).
 * The retention-safe home is
 * observability.deletion_tombstone (V3), which
 * never evicts.
 */
public final class InMemoryTombstoneLog
        implements TombstoneLog {

    /** Default bound: 100000 markers. */
    public static final int DEFAULT_CAPACITY = 100000;

    private final int capacity;
    private final Map<Key, DeletionTombstone> entries;

    /** Creates a log with the default capacity. */
    public InMemoryTombstoneLog() {
        this(DEFAULT_CAPACITY);
    }

    /**
     * Creates a log evicting the eldest marker past
     * capacity entries.
     */
    public InMemoryTombstoneLog(int capacity) {
        if (capacity <= 0) {
            throw new IllegalArgumentException(
                    "capacity must be > 0");
        }
        this.capacity = capacity;
        this.entries = new LinkedHashMap<>() {
            @Override
            protected boolean removeEldestEntry(
                    Map.Entry<Key, DeletionTombstone>
                            eldest) {
                return size() > InMemoryTombstoneLog.this
                        .capacity;
            }
        };
    }

    @Override
    public synchronized void record(
            DeletionTombstone tombstone)
            throws SQLException {
        Objects.requireNonNull(tombstone, "tombstone");
        entries.remove(Key.of(tombstone));
        entries.put(Key.of(tombstone), tombstone);
    }

    @Override
    public synchronized boolean isDeleted(
            SiteId siteId,
            String contentType,
            String contentId,
            Instant at) throws SQLException {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(contentType, "type");
        Objects.requireNonNull(contentId, "contentId");
        Objects.requireNonNull(at, "at");
        DeletionTombstone found = entries.get(
                new Key(siteId.value().toString(),
                        contentType, contentId));
        return found != null
                && !found.deletedAt().isAfter(at);
    }

    @Override
    public synchronized List<DeletionTombstone>
            exportSince(Instant since)
            throws SQLException {
        Objects.requireNonNull(since, "since");
        List<DeletionTombstone> out = new ArrayList<>();
        for (DeletionTombstone tombstone
                : entries.values()) {
            if (!tombstone.deletedAt().isBefore(since)) {
                out.add(tombstone);
            }
        }
        out.sort(Comparator
                .comparing(DeletionTombstone::deletedAt)
                .thenComparing(
                        DeletionTombstone::tombstoneId));
        return List.copyOf(out);
    }

    private record Key(
            String site, String type, String id) {
        static Key of(DeletionTombstone tombstone) {
            return new Key(tombstone.siteId().value()
                    .toString(),
                    tombstone.contentType(),
                    tombstone.contentId());
        }
    }
}
