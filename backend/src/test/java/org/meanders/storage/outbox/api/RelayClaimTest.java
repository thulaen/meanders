// REQ: REQ-25-009
package org.meanders.storage.outbox.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;

/** Unit tests for the RelayClaim record. */
class RelayClaimTest {

    private static OutboxPublication publication() {
        return new OutboxPublication(
                UUID.fromString(
                        "33333333-3333-3333-3333-333333333333"),
                new SiteId(UUID.fromString(
                        "44444444-4444-4444-4444-444444444444")),
                "thread-9",
                "ThreadPublished",
                1,
                "{\"id\":9}",
                Instant.parse("2026-12-07T00:00:00Z"),
                0);
    }

    @Test
    void acceptsValidClaim() {
        Instant at = Instant.parse("2026-12-07T00:01:00Z");
        RelayClaim claim =
                new RelayClaim(publication(), at, "worker-1");
        assertThat(claim.publication()).isEqualTo(publication());
        assertThat(claim.claimedAt()).isEqualTo(at);
        assertThat(claim.leaseOwner()).isEqualTo("worker-1");
    }

    @Test
    void rejectsBlankLeaseOwner() {
        assertThatThrownBy(() -> new RelayClaim(
                publication(),
                Instant.parse("2026-12-07T00:01:00Z"), "  "))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
