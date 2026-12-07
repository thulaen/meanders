// REQ: REQ-25-009
package org.meanders.storage.outbox.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import javax.sql.DataSource;
import org.junit.jupiter.api.Test;
import org.meanders.storage.outbox.api.KafkaRelay;
import org.postgresql.ds.PGSimpleDataSource;

/** Hermetic validation tests for JdbcRelayPoller. */
class JdbcRelayPollerTest {

    private static final Clock CLOCK = Clock.fixed(
            Instant.parse("2026-12-07T00:00:00Z"),
            ZoneOffset.UTC);

    private static JdbcRelayPoller poller(String table) {
        DataSource dataSource = new PGSimpleDataSource();
        KafkaRelay never = publication -> {
            throw new AssertionError("no relay expected");
        };
        return new JdbcRelayPoller(
                dataSource,
                table,
                never,
                new EventIdDeduplicator(),
                CLOCK);
    }

    @Test
    void rejectsBadTable() {
        assertThatThrownBy(
                () -> poller("outbox.event_publication_app"
                        + "; DELETE"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> poller("BAD TABLE"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBadLimit() {
        JdbcRelayPoller poller =
                poller("outbox.event_publication_app");
        assertThatThrownBy(() -> poller.pollOnce(0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> poller.pollOnce(-2))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsNegativeOutcome() {
        assertThatThrownBy(
                () -> new JdbcRelayPoller.RelayOutcome(
                        -1, 0, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new JdbcRelayPoller.RelayOutcome(
                        0, -1, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new JdbcRelayPoller.RelayOutcome(
                        0, 0, -1))
                .isInstanceOf(IllegalArgumentException.class);
        JdbcRelayPoller.RelayOutcome outcome =
                new JdbcRelayPoller.RelayOutcome(1, 2, 0);
        assertThat(outcome.relayed()).isEqualTo(1);
        assertThat(outcome.skippedDuplicates()).isEqualTo(2);
        assertThat(outcome.failed()).isZero();
    }

    @Test
    void rejectsBadDueLimit() {
        JdbcRelayPoller poller =
                poller("outbox.event_publication_app");
        assertThatThrownBy(() -> poller.pollDue(
                CLOCK.instant(), 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> poller.pollDue(
                CLOCK.instant(), -1))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
