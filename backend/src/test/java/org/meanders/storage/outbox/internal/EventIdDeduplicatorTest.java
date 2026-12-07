// REQ: REQ-26-016
package org.meanders.storage.outbox.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.storage.outbox.api.OutboxPublication;

/** Unit tests for event_id-only deduplication. */
class EventIdDeduplicatorTest {

    private static final Instant WHEN =
            Instant.parse("2026-12-07T00:00:00Z");

    private static UUID uuid(String raw) {
        return UUID.fromString(raw);
    }

    private static OutboxPublication publication(
            UUID id, String payload) {
        return new OutboxPublication(
                id,
                new SiteId(uuid(
                        "88888888-8888-8888-8888-888888888888")),
                "thread-1",
                "ThreadPublished",
                1,
                payload,
                WHEN,
                0);
    }

    @Test
    void detectsDuplicates() {
        EventIdDeduplicator dedup = new EventIdDeduplicator(8);
        UUID id = uuid(
                "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa");
        assertThat(dedup.seen(id)).isFalse();
        assertThat(dedup.seen(id)).isTrue();
        assertThat(dedup.size()).isEqualTo(1);
    }

    @Test
    void keysOnEventIdOnly() {
        EventIdDeduplicator dedup = new EventIdDeduplicator(8);
        UUID id = uuid(
                "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb");
        OutboxPublication first =
                publication(id, "{\"rev\":1}");
        OutboxPublication replay =
                publication(id, "{\"rev\":2}");
        assertThat(dedup.seen(first.eventId())).isFalse();
        assertThat(dedup.seen(replay.eventId())).isTrue();
        assertThat(dedup.size()).isEqualTo(1);
    }

    @Test
    void evictsLeastRecentlySeen() {
        EventIdDeduplicator dedup = new EventIdDeduplicator(2);
        UUID first = uuid(
                "11111111-1111-1111-1111-111111111111");
        UUID second = uuid(
                "22222222-2222-2222-2222-222222222222");
        UUID third = uuid(
                "33333333-3333-3333-3333-333333333333");
        assertThat(dedup.seen(first)).isFalse();
        assertThat(dedup.seen(second)).isFalse();
        assertThat(dedup.seen(first)).isTrue();
        assertThat(dedup.seen(third)).isFalse();
        assertThat(dedup.size()).isEqualTo(2);
        assertThat(dedup.seen(second)).isFalse();
    }

    @Test
    void rejectsBadCapacity() {
        assertThat(new EventIdDeduplicator().size())
                .isZero();
        assertThatThrownBy(
                () -> new EventIdDeduplicator(0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new EventIdDeduplicator(-5))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
