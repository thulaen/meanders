// REQ: REQ-25-010
package org.meanders.storage.outbox.api;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.ArrayDeque;
import java.util.List;
import java.util.Queue;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;
import org.meanders.storage.outbox.api.KafkaRelay.RelayReceipt;

/** Unit tests for the KafkaRelay contract via a fake. */
class KafkaRelayFakeTest {

    /** In-memory fake: records sends, replays script. */
    static final class FakeRelay implements KafkaRelay {
        private final List<OutboxPublication> sent =
                new ArrayList<>();
        private final Queue<Result<RelayReceipt>> script =
                new ArrayDeque<>();
        private final Instant deliveredAt;

        FakeRelay(Instant deliveredAt) {
            this.deliveredAt = deliveredAt;
        }

        void failNext(DomainError error) {
            script.add(Result.err(error));
        }

        List<OutboxPublication> sent() {
            return List.copyOf(sent);
        }

        @Override
        public Result<RelayReceipt> send(
                OutboxPublication publication) {
            sent.add(publication);
            Result<RelayReceipt> next = script.poll();
            if (next != null) {
                return next;
            }
            return Result.ok(new RelayReceipt(
                    publication.eventId(), deliveredAt));
        }
    }

    private static final Clock CLOCK = Clock.fixed(
            Instant.parse("2026-12-07T00:02:00Z"),
            ZoneOffset.UTC);

    private static OutboxPublication publication(UUID id) {
        return new OutboxPublication(
                id,
                new SiteId(UUID.fromString(
                        "55555555-5555-5555-5555-555555555555")),
                "thread-3",
                "ThreadPublished",
                1,
                "{\"id\":3}",
                CLOCK.instant(),
                0);
    }

    private static DomainError relayDown() {
        return new DomainError.Transient(
                ErrorCode.of("OUTBOX.RELAY_DOWN"),
                "relay down");
    }

    @Test
    void recordsSendAndReturnsReceipt() {
        FakeRelay relay = new FakeRelay(CLOCK.instant());
        UUID id = UUID.fromString(
                "66666666-6666-6666-6666-666666666666");
        Result<RelayReceipt> result =
                relay.send(publication(id));
        assertThat(result.isOk()).isTrue();
        assertThat(result.valueOption().orElseThrow()
                .eventId()).isEqualTo(id);
        assertThat(result.valueOption().orElseThrow()
                .deliveredAt()).isEqualTo(CLOCK.instant());
        assertThat(relay.sent()).hasSize(1);
        assertThat(relay.sent().get(0).eventId())
                .isEqualTo(id);
    }

    @Test
    void replaysScriptedFailure() {
        FakeRelay relay = new FakeRelay(CLOCK.instant());
        relay.failNext(relayDown());
        Result<RelayReceipt> result = relay.send(
                publication(UUID.fromString(
                        "77777777-7777-7777-7777-777777777777")));
        assertThat(result.isErr()).isTrue();
        assertThat(relay.sent()).hasSize(1);
    }
}
