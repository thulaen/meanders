// REQ: REQ-25-008
package org.meanders.storage.outbox.api;

import java.time.Instant;
import java.util.Objects;
import java.util.UUID;
import org.meanders.kernel.core.SiteId;

/** One relayable event publication (Part 25 outbox).
 * payloadJson carries the serialized JSON document whose
 * object form matches the contracts schema "payload". */
public record OutboxPublication(
        UUID eventId,
        SiteId siteId,
        String aggregateId,
        String eventType,
        int schemaVersion,
        String payloadJson,
        Instant occurredAt,
        int attempts) {

    public OutboxPublication {
        Objects.requireNonNull(eventId, "eventId");
        Objects.requireNonNull(siteId, "siteId");
        checkBlank(aggregateId, "aggregateId");
        checkBlank(eventType, "eventType");
        if (schemaVersion < 0) {
            throw new IllegalArgumentException(
                    "schemaVersion must be >= 0");
        }
        checkBlank(payloadJson, "payloadJson");
        Objects.requireNonNull(occurredAt, "occurredAt");
        if (attempts < 0) {
            throw new IllegalArgumentException(
                    "attempts must be >= 0");
        }
    }

    private static void checkBlank(String value, String name) {
        Objects.requireNonNull(value, name);
        if (value.isBlank()) {
            throw new IllegalArgumentException(
                    name + " must be non-blank");
        }
    }
}
