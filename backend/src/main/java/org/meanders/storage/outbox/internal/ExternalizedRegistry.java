// REQ: REQ-25-010
package org.meanders.storage.outbox.internal;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;
import org.meanders.storage.outbox.api.Externalized;

/** Pure registry of relayable event types (no I/O). */
public final class ExternalizedRegistry {

    /** One registered event type and its schema. */
    public record Entry(
            String eventType, int schemaVersion,
            String schemaLocation) {
        public Entry {
            checkBlank(eventType, "eventType");
            if (schemaVersion < 0) {
                throw new IllegalArgumentException(
                        "schemaVersion must be >= 0");
            }
            checkBlank(schemaLocation, "schemaLocation");
        }
    }

    private final Map<String, Entry> entries =
            new LinkedHashMap<>();

    /**
     * Registers an event class. Only @Externalized
     * types are accepted (Part 25 relay rule).
     */
    public void register(Class<?> eventClass, int version) {
        Objects.requireNonNull(eventClass, "eventClass");
        if (eventClass.getAnnotation(Externalized.class)
                == null) {
            throw new IllegalArgumentException(
                    "not @Externalized: "
                            + eventClass.getName());
        }
        if (version < 0) {
            throw new IllegalArgumentException(
                    "schemaVersion must be >= 0");
        }
        String name = eventClass.getSimpleName();
        checkBlank(name, "eventType");
        entries.put(name, new Entry(
                name, version, locationFor(name, version)));
    }

    /** Resolves a registered type (blank/unknown -> IAE). */
    public Entry resolve(String eventType) {
        checkBlank(eventType, "eventType");
        Entry entry = entries.get(eventType);
        if (entry == null) {
            throw new IllegalArgumentException(
                    "unknown event type: " + eventType);
        }
        return entry;
    }

    /** Schema location for one event type and version. */
    public static String locationFor(
            String eventType, int version) {
        checkBlank(eventType, "eventType");
        if (version < 0) {
            throw new IllegalArgumentException(
                    "schemaVersion must be >= 0");
        }
        return "contracts/events/" + eventType + ".v"
                + version + ".json";
    }

    private static void checkBlank(String value, String name) {
        Objects.requireNonNull(value, name);
        if (value.isBlank()) {
            throw new IllegalArgumentException(
                    name + " must be non-blank");
        }
    }
}
