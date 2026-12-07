// REQ: REQ-04-069
// REQ: REQ-15-010
// REQ: REQ-15-113
// REQ: REQ-15-116
// REQ: REQ-15-117
// REQ: REQ-15-118
// REQ: REQ-15-122
// REQ: REQ-15-123
// REQ: REQ-15-124
// REQ: REQ-25-001
// REQ: REQ-25-004
// REQ: REQ-28-009
// REQ: REQ-29-021
// REQ: REQ-29-023
// REQ: REQ-32-001
// REQ: REQ-33-002
// REQ: REQ-33-007
// REQ: REQ-25-008
// REQ: REQ-25-009
// REQ: REQ-25-010
// REQ: REQ-25-011
// REQ: REQ-26-016
package org.meanders.storage.outbox.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.meanders.storage.outbox.internal.OutboxRelaySupport.*;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.Statement;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.parallel.Execution;
import org.junit.jupiter.api.parallel.ExecutionMode;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.postgresql.PostgreSQLContainer;

/** Crash-recovery proof for the SKIP LOCKED relay. */
@Testcontainers
@Execution(ExecutionMode.SAME_THREAD)
class OutboxRelayCrashRecoveryTest {
    private static final String APP_TABLE =
            "outbox.event_publication_app";
    private static final String WORKER_TABLE =
            "outbox.event_publication_worker";
    @Container
    private static final PostgreSQLContainer POSTGRES =
            new PostgreSQLContainer("postgres:19-alpine");
    private static DataSource admin;
    private static Clock clock;
    private static String jdbcUrl;
    @BeforeAll
    static void migrate() throws Exception {
        clock = Clock.fixed(
                Instant.parse("2026-12-07T00:00:00Z"),
                ZoneOffset.UTC);
        jdbcUrl = POSTGRES.getJdbcUrl();
        admin = dataSource(jdbcUrl,
                POSTGRES.getUsername(),
                POSTGRES.getPassword());
        try (Connection conn = admin.getConnection();
                Statement stmt = conn.createStatement()) {
            stmt.execute("CREATE ROLE outbox_app"
                    + " WITH LOGIN PASSWORD 'outbox_app'");
            stmt.execute("CREATE ROLE outbox_worker"
                    + " WITH LOGIN PASSWORD 'outbox_worker'");
        }
        Flyway.configure()
                .dataSource(admin)
                .locations("classpath:db/migration/outbox")
                .load()
                .migrate();
    }
    @BeforeEach
    void cleanTables() throws Exception {
        try (Connection conn = admin.getConnection();
                Statement stmt = conn.createStatement()) {
            stmt.execute("TRUNCATE " + APP_TABLE + ", "
                    + WORKER_TABLE);
        }
    }
    @Test
    void commitThenCrashRedeliversOnce() throws Exception {
        SiteId site = new SiteId(UUID.randomUUID());
        UUID id = UUID.randomUUID();
        insert(admin, APP_TABLE,
                publication(id, site, 0, clock.instant()));
        // Simulate the crash: claim in a tx, roll back
        // before any markPublished could commit.
        crashedClaim(APP_TABLE, id);
        ScriptedRelay relay =
                new ScriptedRelay(clock.instant());
        JdbcRelayPoller poller = poller(
                siteDataSource(dataSource(jdbcUrl,
                        "outbox_app", "outbox_app"),
                        site.value().toString()),
                APP_TABLE, relay, clock);
        JdbcRelayPoller.RelayOutcome first =
                poller.pollOnce(10);
        assertThat(first.relayed()).isEqualTo(1);
        assertThat(first.failed()).isZero();
        assertThat(relay.sentIds()).containsExactly(id);
        assertThat(isPublished(admin, APP_TABLE, id))
                .isTrue();
        // Replay an already-processed row: dedup skips
        // the send but still marks it published.
        unpublish(admin, APP_TABLE, id);
        JdbcRelayPoller.RelayOutcome second =
                poller.pollOnce(10);
        assertThat(second.relayed()).isZero();
        assertThat(second.skippedDuplicates()).isEqualTo(1);
        assertThat(relay.sentIds()).containsExactly(id);
        assertThat(isPublished(admin, APP_TABLE, id))
                .isTrue();
        JdbcRelayPoller.RelayOutcome third =
                poller.pollOnce(10);
        assertThat(third.relayed()).isZero();
        assertThat(third.skippedDuplicates()).isZero();
        assertThat(third.failed()).isZero();
    }
    @Test
    void crossRoleRowsStayInvisible() throws Exception {
        SiteId siteA = new SiteId(UUID.randomUUID());
        SiteId siteB = new SiteId(UUID.randomUUID());
        SiteId siteW = new SiteId(UUID.randomUUID());
        UUID idA = UUID.randomUUID();
        UUID idB = UUID.randomUUID();
        UUID idW = UUID.randomUUID();
        insert(admin, APP_TABLE, publication(idA, siteA, 0,
                clock.instant()));
        insert(admin, APP_TABLE, publication(idB, siteB, 0,
                clock.instant()));
        insert(admin, WORKER_TABLE, publication(idW, siteW,
                0, clock.instant()));
        ScriptedRelay appRelay =
                new ScriptedRelay(clock.instant());
        ScriptedRelay workerRelay =
                new ScriptedRelay(clock.instant());
        JdbcRelayPoller appPoller = poller(
                siteDataSource(dataSource(jdbcUrl,
                        "outbox_app", "outbox_app"),
                        siteA.value().toString()),
                APP_TABLE, appRelay, clock);
        JdbcRelayPoller workerPoller = poller(
                siteDataSource(dataSource(jdbcUrl,
                        "outbox_worker", "outbox_worker"),
                        siteW.value().toString()),
                WORKER_TABLE, workerRelay, clock);
        assertThat(appPoller.pollOnce(10).relayed())
                .isEqualTo(1);
        assertThat(appRelay.sentIds()).containsExactly(idA);
        assertThat(workerPoller.pollOnce(10).relayed())
                .isEqualTo(1);
        assertThat(workerRelay.sentIds())
                .containsExactly(idW);
        assertThat(isPublished(admin, APP_TABLE, idB))
                .isFalse();
    }
    @Test
    void exhaustedAttemptsStayUnpublished()
            throws Exception {
        ResubmitPolicy policy = new ResubmitPolicy(3, 60);
        SiteId site = new SiteId(UUID.randomUUID());
        UUID id = UUID.randomUUID();
        insert(admin, APP_TABLE, publication(id, site, 999,
                clock.instant()));
        ScriptedRelay relay =
                new ScriptedRelay(clock.instant());
        relay.failNext(new DomainError.Transient(
                ErrorCode.of("OUTBOX.RELAY_DOWN"),
                "relay down"));
        JdbcRelayPoller poller = poller(
                siteDataSource(dataSource(jdbcUrl,
                        "outbox_app", "outbox_app"),
                        site.value().toString()),
                APP_TABLE, relay, clock);
        JdbcRelayPoller.RelayOutcome outcome =
                poller.pollOnce(10);
        assertThat(outcome.relayed()).isZero();
        assertThat(outcome.failed()).isEqualTo(1);
        assertThat(isPublished(admin, APP_TABLE, id))
                .isFalse();
        assertThat(attemptsOf(admin, APP_TABLE, id))
                .isEqualTo(1000);
        assertThat(policy.isExhausted(999)).isTrue();
    }
    private static void crashedClaim(
            String table, UUID id) throws Exception {
        try (Connection conn = admin.getConnection()) {
            conn.setAutoCommit(false);
            String sql =
                    SkipLockedPoll.claimSql(table, 10);
            try (PreparedStatement stmt =
                    conn.prepareStatement(sql);
                    ResultSet rows = stmt.executeQuery()) {
                assertThat(rows.next()).isTrue();
                assertThat(rows.getObject("event_id"))
                        .isEqualTo(id);
            }
            conn.rollback();
        }
    }
}
