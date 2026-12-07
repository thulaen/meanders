// REQ: REQ-26-016
package org.meanders.storage.outbox.internal;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;

/**
 * Bounded in-memory dedup keyed on event_id ONLY
 * (Part 26: never on (event_id, schemaVersion), so a
 * replay after upcasting is still ignored).
 */
public final class EventIdDeduplicator {

    /** Default capacity (walking-skeleton bound). */
    public static final int DEFAULT_CAPACITY = 10000;

    private final int capacity;
    private final Map<UUID, Boolean> seen;

    /** Creates a deduplicator with default capacity. */
    public EventIdDeduplicator() {
        this(DEFAULT_CAPACITY);
    }

    /** Creates a deduplicator with the given capacity. */
    public EventIdDeduplicator(int capacity) {
        if (capacity <= 0) {
            throw new IllegalArgumentException(
                    "capacity must be > 0");
        }
        this.capacity = capacity;
        this.seen = new LinkedHashMap<>(capacity, 0.75f, true) {
            @Override
            protected boolean removeEldestEntry(
                    Map.Entry<UUID, Boolean> eldest) {
                return size() > EventIdDeduplicator.this.capacity;
            }
        };
    }

    /**
     * Returns true when eventId was already delivered
     * (duplicate: skip the send, still mark published).
     */
    public synchronized boolean seen(UUID eventId) {
        Objects.requireNonNull(eventId, "eventId");
        if (seen.get(eventId) != null) {
            return true;
        }
        seen.put(eventId, Boolean.TRUE);
        return false;
    }

    /** Number of remembered event ids. */
    public synchronized int size() {
        return seen.size();
    }
}
