// REQ: REQ-25-009
// REQ: REQ-26-016
package org.meanders.storage.outbox.internal;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.UUID;
import javax.sql.DataSource;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.Result;
import org.meanders.storage.outbox.api.KafkaRelay;
import org.meanders.storage.outbox.api.OutboxPublication;

/**
 * Polls one role-isolated outbox table with SELECT FOR
 * UPDATE SKIP LOCKED and relays each row once via
 * KafkaRelay. Duplicate deliveries (same event_id) are
 * skipped by EventIdDeduplicator but still marked
 * published; failures record an attempt and stay
 * unpublished. One poller owns one table; app and
 * worker roles never share a poller (Part 25).
 */
public final class JdbcRelayPoller {

    /** Outcome counts of one pollOnce call. */
    public record RelayOutcome(
            int relayed, int skippedDuplicates, int failed) {
        public RelayOutcome {
            if (relayed < 0 || skippedDuplicates < 0
                    || failed < 0) {
                throw new IllegalArgumentException(
                        "outcome counts must be >= 0");
            }
        }
    }

    private final DataSource dataSource;
    private final String table;
    private final KafkaRelay relay;
    private final EventIdDeduplicator deduplicator;
    private final Clock clock;

    /**
     * Creates a poller for one outbox table.
     */
    public JdbcRelayPoller(
            DataSource dataSource,
            String table,
            KafkaRelay relay,
            EventIdDeduplicator deduplicator,
            Clock clock) {
        this.dataSource =
                Objects.requireNonNull(dataSource, "dataSource");
        this.table = SkipLockedPoll.checkTable(
                Objects.requireNonNull(table, "table"));
        this.relay = Objects.requireNonNull(relay, "relay");
        this.deduplicator = Objects.requireNonNull(
                deduplicator, "deduplicator");
        this.clock = Objects.requireNonNull(clock, "clock");
    }

    /**
     * Claims up to limit unpublished rows and relays
     * each once. Never throws on relay failure: failed
     * rows record an attempt and stay unpublished.
     */
    public RelayOutcome pollOnce(int limit) throws SQLException {
        if (limit <= 0) {
            throw new IllegalArgumentException(
                    "limit must be > 0");
        }
        return relayBatch(claim(limit));
    }

    /**
     * Claims rows unpublished at or before cutoff
     * (backoff redelivery) and relays each once.
     */
    public RelayOutcome pollDue(Instant cutoff, int limit)
            throws SQLException {
        Objects.requireNonNull(cutoff, "cutoff");
        if (limit <= 0) {
            throw new IllegalArgumentException(
                    "limit must be > 0");
        }
        return relayBatch(claimDue(cutoff, limit));
    }

    private RelayOutcome relayBatch(
            List<OutboxPublication> batch) throws SQLException {
        int relayed = 0;
        int skipped = 0;
        int failed = 0;
        for (OutboxPublication pub : batch) {
            if (deduplicator.seen(pub.eventId())) {
                markPublished(
                        pub.eventId(), clock.instant());
                skipped++;
                continue;
            }
            Result<KafkaRelay.RelayReceipt> result =
                    relay.send(pub);
            if (result.isOk()) {
                Instant delivered = result.valueOption()
                        .orElseThrow().deliveredAt();
                markPublished(pub.eventId(), delivered);
                relayed++;
            } else {
                recordAttempt(pub.eventId());
                failed++;
            }
        }
        return new RelayOutcome(relayed, skipped, failed);
    }

    private List<OutboxPublication> claimDue(
            Instant cutoff, int limit) throws SQLException {
        String sql = SkipLockedPoll.resubmitDueSql(
                table, limit);
        try (Connection conn = dataSource.getConnection()) {
            conn.setAutoCommit(false);
            try (PreparedStatement stmt =
                    conn.prepareStatement(sql)) {
                stmt.setTimestamp(
                        1, Timestamp.from(cutoff));
                List<OutboxPublication> batch =
                        new ArrayList<>();
                try (ResultSet rows =
                        stmt.executeQuery()) {
                    while (rows.next()) {
                        batch.add(readRow(rows));
                    }
                }
                conn.commit();
                return List.copyOf(batch);
            } catch (SQLException ex) {
                conn.rollback();
                throw ex;
            }
        }
    }

    private List<OutboxPublication> claim(int limit)
            throws SQLException {
        String sql = SkipLockedPoll.claimSql(table, limit);
        try (Connection conn = dataSource.getConnection()) {
            conn.setAutoCommit(false);
            try (PreparedStatement stmt =
                    conn.prepareStatement(sql);
                    ResultSet rows = stmt.executeQuery()) {
                List<OutboxPublication> batch =
                        new ArrayList<>();
                while (rows.next()) {
                    batch.add(readRow(rows));
                }
                conn.commit();
                return List.copyOf(batch);
            } catch (SQLException ex) {
                conn.rollback();
                throw ex;
            }
        }
    }

    private void markPublished(UUID eventId, Instant when)
            throws SQLException {
        String sql = SkipLockedPoll.markPublishedSql(table);
        try (Connection conn = dataSource.getConnection()) {
            conn.setAutoCommit(false);
            try (PreparedStatement stmt =
                    conn.prepareStatement(sql)) {
                stmt.setTimestamp(1, Timestamp.from(when));
                stmt.setObject(2, eventId);
                stmt.executeUpdate();
                conn.commit();
            } catch (SQLException ex) {
                conn.rollback();
                throw ex;
            }
        }
    }

    private void recordAttempt(UUID eventId)
            throws SQLException {
        String sql = SkipLockedPoll.recordAttemptSql(table);
        try (Connection conn = dataSource.getConnection()) {
            conn.setAutoCommit(false);
            try (PreparedStatement stmt =
                    conn.prepareStatement(sql)) {
                stmt.setObject(1, eventId);
                stmt.executeUpdate();
                conn.commit();
            } catch (SQLException ex) {
                conn.rollback();
                throw ex;
            }
        }
    }

    private static OutboxPublication readRow(ResultSet rows)
            throws SQLException {
        UUID eventId = (UUID) Objects.requireNonNull(
                rows.getObject("event_id"), "event_id");
        String site = Objects.requireNonNull(
                rows.getString("site_id"), "site_id");
        String aggregate = Objects.requireNonNull(
                rows.getString("aggregate_id"), "aggregate_id");
        String type = Objects.requireNonNull(
                rows.getString("event_type"), "event_type");
        String payload = Objects.requireNonNull(
                rows.getString("payload"), "payload");
        Timestamp occurred = Objects.requireNonNull(
                rows.getTimestamp("occurred_at"),
                "occurred_at");
        return new OutboxPublication(
                eventId,
                SiteId.parse(site),
                aggregate,
                type,
                rows.getInt("schema_version"),
                payload,
                occurred.toInstant(),
                rows.getInt("attempts"));
    }
}
