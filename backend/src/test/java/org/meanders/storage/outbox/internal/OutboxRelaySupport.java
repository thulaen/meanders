// REQ: REQ-25-009
package org.meanders.storage.outbox.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.lang.reflect.Proxy;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import java.util.Queue;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.storage.outbox.api.KafkaRelay;
import org.meanders.storage.outbox.api.KafkaRelay.RelayReceipt;
import org.meanders.storage.outbox.api.OutboxPublication;
import org.postgresql.ds.PGSimpleDataSource;

/** Shared JDBC and relay helpers for outbox tests. */
final class OutboxRelaySupport {
    /** In-memory relay: records sends, replays failures. */
    static final class ScriptedRelay implements KafkaRelay {
        private final List<UUID> sentIds = new ArrayList<>();
        private final Queue<Result<RelayReceipt>> script =
                new ArrayDeque<>();
        private final Instant deliveredAt;
        ScriptedRelay(Instant deliveredAt) {
            this.deliveredAt = deliveredAt;
        }
        void failNext(DomainError error) {
            script.add(Result.err(error));
        }
        List<UUID> sentIds() {
            return List.copyOf(sentIds);
        }
        @Override
        public Result<RelayReceipt> send(
                OutboxPublication publication) {
            sentIds.add(publication.eventId());
            Result<RelayReceipt> next = script.poll();
            if (next != null) {
                return next;
            }
            return Result.ok(new RelayReceipt(
                    publication.eventId(), deliveredAt));
        }
    }
    private OutboxRelaySupport() {
    }
    static DataSource dataSource(
            String url, String user, String password) {
        PGSimpleDataSource ds = new PGSimpleDataSource();
        ds.setUrl(url);
        ds.setUser(user);
        ds.setPassword(password);
        return ds;
    }
    static DataSource siteDataSource(
            DataSource inner, String site) {
        return (DataSource) Proxy.newProxyInstance(
                OutboxRelaySupport.class.getClassLoader(),
                new Class<?>[] {DataSource.class},
                (proxy, method, args) -> {
                    Object result =
                            method.invoke(inner, args);
                    if (method.getName()
                            .equals("getConnection")) {
                        Connection conn =
                                (Connection) result;
                        try (Statement stmt =
                                conn.createStatement()) {
                            stmt.execute("SET app.site_id = '"
                                    + site + "'");
                        }
                        return conn;
                    }
                    return result;
                });
    }
    static DataSource failCommitAfter(
            DataSource inner, int allowedCommits) {
        AtomicInteger remaining =
                new AtomicInteger(allowedCommits);
        return (DataSource) Proxy.newProxyInstance(
                OutboxRelaySupport.class.getClassLoader(),
                new Class<?>[] {DataSource.class},
                (proxy, method, args) -> {
                    Object result =
                            method.invoke(inner, args);
                    if (method.getName()
                            .equals("getConnection")
                            && result instanceof Connection
                                    conn) {
                        return Proxy.newProxyInstance(
                                OutboxRelaySupport.class
                                        .getClassLoader(),
                                new Class<?>[] {
                                        Connection.class},
                                (proxy2, method2, args2) -> {
                                    if (method2.getName()
                                            .equals("commit")
                                            && remaining
                                            .getAndDecrement()
                                            <= 0) {
                                        throw new SQLException(
                                                "injected"
                                                        + " commit"
                                                        + " failure");
                                    }
                                    return method2.invoke(
                                            conn, args2);
                                });
                    }
                    return result;
                });
    }
    static JdbcRelayPoller poller(
            DataSource siteDataSource,
            String table,
            ScriptedRelay relay,
            Clock clock) {
        return new JdbcRelayPoller(
                siteDataSource,
                table,
                relay,
                new EventIdDeduplicator(),
                clock);
    }
    static OutboxPublication publication(
            UUID id, SiteId site, int attempts,
            Instant when) {
        return new OutboxPublication(
                id,
                site,
                "thread-1",
                "ThreadPublished",
                1,
                "{\"id\":1}",
                when,
                attempts);
    }
    static void insert(
            DataSource admin, String table,
            OutboxPublication pub) throws Exception {
        String sql = "INSERT INTO " + table
                + " (event_id, site_id, aggregate_id,"
                + " event_type, schema_version, payload,"
                + " occurred_at, published_at, attempts)"
                + " VALUES (?, ?, ?, ?, ?, ?::jsonb,"
                + " ?, NULL, ?)";
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setObject(1, pub.eventId());
            stmt.setString(
                    2, pub.siteId().value().toString());
            stmt.setString(3, pub.aggregateId());
            stmt.setString(4, pub.eventType());
            stmt.setInt(5, pub.schemaVersion());
            stmt.setString(6, pub.payloadJson());
            stmt.setTimestamp(
                    7, Timestamp.from(pub.occurredAt()));
            stmt.setInt(8, pub.attempts());
            stmt.executeUpdate();
        }
    }
    static void unpublish(
            DataSource admin, String table, UUID id)
            throws Exception {
        executeOne(admin, "UPDATE " + table
                + " SET published_at = NULL"
                + " WHERE event_id = ?", id);
    }
    static boolean isPublished(
            DataSource admin, String table, UUID id)
            throws Exception {
        String sql = "SELECT published_at FROM " + table
                + " WHERE event_id = ?";
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setObject(1, id);
            try (ResultSet rows = stmt.executeQuery()) {
                return rows.next()
                        && rows.getTimestamp(1) != null;
            }
        }
    }
    static int attemptsOf(
            DataSource admin, String table, UUID id)
            throws Exception {
        String sql = "SELECT attempts FROM " + table
                + " WHERE event_id = ?";
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setObject(1, id);
            try (ResultSet rows = stmt.executeQuery()) {
                assertThat(rows.next()).isTrue();
                return rows.getInt(1);
            }
        }
    }
    private static void executeOne(
            DataSource admin, String sql, UUID id)
            throws Exception {
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setObject(1, id);
            stmt.executeUpdate();
        }
    }
}
