// REQ: REQ-25-009
package org.meanders.storage.outbox.api;

import java.time.Instant;
import java.util.Objects;

/** One claimed publication with its lease owner.
 * Claim representation for a future leasing poller;
 * JdbcRelayPoller relays publications directly while
 * claims stay single-JVM (walking skeleton). */
public record RelayClaim(
        OutboxPublication publication,
        Instant claimedAt,
        String leaseOwner) {

    public RelayClaim {
        Objects.requireNonNull(publication, "publication");
        Objects.requireNonNull(claimedAt, "claimedAt");
        Objects.requireNonNull(leaseOwner, "leaseOwner");
        if (leaseOwner.isBlank()) {
            throw new IllegalArgumentException(
                    "leaseOwner must be non-blank");
        }
    }
}
