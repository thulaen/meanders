// REQ: REQ-25-008
package org.meanders.storage.outbox.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;

/** Unit tests for the OutboxPublication record. */
class OutboxPublicationTest {

    private static final Instant WHEN =
            Instant.parse("2026-12-07T00:00:00Z");

    private static OutboxPublication valid() {
        return new OutboxPublication(
                UUID.fromString(
                        "11111111-1111-1111-1111-111111111111"),
                new SiteId(UUID.fromString(
                        "22222222-2222-2222-2222-222222222222")),
                "thread-7",
                "ThreadPublished",
                1,
                "{\"id\":7}",
                WHEN,
                0);
    }

    @Test
    void acceptsValidPublication() {
        OutboxPublication pub = valid();
        assertThat(pub.aggregateId()).isEqualTo("thread-7");
        assertThat(pub.eventType())
                .isEqualTo("ThreadPublished");
        assertThat(pub.schemaVersion()).isEqualTo(1);
        assertThat(pub.attempts()).isZero();
    }

    @Test
    void rejectsBlankTextFields() {
        assertThatThrownBy(() -> new OutboxPublication(
                valid().eventId(), valid().siteId(), " ",
                valid().eventType(), 1, valid().payloadJson(),
                WHEN, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new OutboxPublication(
                valid().eventId(), valid().siteId(),
                valid().aggregateId(), " ",
                1, valid().payloadJson(), WHEN, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new OutboxPublication(
                valid().eventId(), valid().siteId(),
                valid().aggregateId(), valid().eventType(),
                1, " ", WHEN, 0))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsNegativeVersionsAndAttempts() {
        assertThatThrownBy(() -> new OutboxPublication(
                valid().eventId(), valid().siteId(),
                valid().aggregateId(), valid().eventType(),
                -1, valid().payloadJson(), WHEN, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new OutboxPublication(
                valid().eventId(), valid().siteId(),
                valid().aggregateId(), valid().eventType(),
                1, valid().payloadJson(), WHEN, -1))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void acceptsZeroSchemaVersion() {
        OutboxPublication pub = new OutboxPublication(
                valid().eventId(), valid().siteId(),
                valid().aggregateId(), valid().eventType(),
                0, valid().payloadJson(), WHEN, 0);
        assertThat(pub.schemaVersion()).isZero();
    }
}
