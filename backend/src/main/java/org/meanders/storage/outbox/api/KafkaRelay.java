// REQ: REQ-25-010
package org.meanders.storage.outbox.api;

import java.time.Instant;
import java.util.Objects;
import java.util.UUID;
import org.meanders.kernel.error.Result;

/**
 * Sends one publication to Kafka. The real broker
 * implementation is deferred (the walking skeleton
 * proves the contract with an in-memory fake); this
 * interface fixes the send shape and the receipt.
 */
public interface KafkaRelay {

    /** Delivery receipt for one accepted publication. */
    record RelayReceipt(UUID eventId, Instant deliveredAt) {
        public RelayReceipt {
            Objects.requireNonNull(eventId, "eventId");
            Objects.requireNonNull(
                    deliveredAt, "deliveredAt");
        }
    }

    /**
     * Sends one publication. Returns ok with a receipt
     * when the broker accepted it, err otherwise; the
     * caller leaves the row unpublished on err.
     */
    Result<RelayReceipt> send(OutboxPublication publication);
}
