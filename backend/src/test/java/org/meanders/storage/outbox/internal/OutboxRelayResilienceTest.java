// REQ: REQ-25-009
// REQ: REQ-28-009
package org.meanders.storage.outbox.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.meanders.storage.outbox.internal.OutboxRelaySupport.*;

import java.sql.Connection;
import java.sql.SQLException;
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

/** Rollback and redelivery proof for the SKIP LOCKED relay. */
@Testcontainers
@Execution(ExecutionMode.SAME_THREAD)
class OutboxRelayResilienceTest {
    private static final String APP_TABLE =
            "outbox.event_publication_app";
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
            stmt.execute("TRUNCATE " + APP_TABLE);
        }
    }
    @Test
    void claimCommitFailureRollsBackAndThrows()
            throws Exception {
        SiteId site = new SiteId(UUID.randomUUID());
        UUID id = UUID.randomUUID();
        insert(admin, APP_TABLE,
                publication(id, site, 0, clock.instant()));
        DataSource appDs = dataSource(jdbcUrl,
                "outbox_app", "outbox_app");
        DataSource failing = failCommitAfter(appDs, 0);
        JdbcRelayPoller poller = poller(
                siteDataSource(failing,
                        site.value().toString()),
                APP_TABLE,
                new ScriptedRelay(clock.instant()), clock);
        assertThatThrownBy(() -> poller.pollOnce(10))
                .isInstanceOf(SQLException.class);
        assertThat(isPublished(admin, APP_TABLE, id))
                .isFalse();
        assertThat(attemptsOf(admin, APP_TABLE, id))
                .isZero();
    }
    @Test
    void markPublishedCommitFailureRollsBack()
            throws Exception {
        SiteId site = new SiteId(UUID.randomUUID());
        UUID id = UUID.randomUUID();
        insert(admin, APP_TABLE,
                publication(id, site, 0, clock.instant()));
        DataSource appDs = dataSource(jdbcUrl,
                "outbox_app", "outbox_app");
        DataSource failing = failCommitAfter(appDs, 1);
        ScriptedRelay relay =
                new ScriptedRelay(clock.instant());
        JdbcRelayPoller poller = poller(
                siteDataSource(failing,
                        site.value().toString()),
                APP_TABLE, relay, clock);
        assertThatThrownBy(() -> poller.pollOnce(10))
                .isInstanceOf(SQLException.class);
        assertThat(relay.sentIds()).containsExactly(id);
        assertThat(isPublished(admin, APP_TABLE, id))
                .isFalse();
    }
    @Test
    void recordAttemptCommitFailureRollsBack()
            throws Exception {
        SiteId site = new SiteId(UUID.randomUUID());
        UUID id = UUID.randomUUID();
        insert(admin, APP_TABLE,
                publication(id, site, 0, clock.instant()));
        DataSource appDs = dataSource(jdbcUrl,
                "outbox_app", "outbox_app");
        DataSource failing = failCommitAfter(appDs, 1);
        ScriptedRelay relay =
                new ScriptedRelay(clock.instant());
        relay.failNext(new DomainError.Transient(
                ErrorCode.of("OUTBOX.RELAY_DOWN"),
                "relay down"));
        JdbcRelayPoller poller = poller(
                siteDataSource(failing,
                        site.value().toString()),
                APP_TABLE, relay, clock);
        assertThatThrownBy(() -> poller.pollOnce(10))
                .isInstanceOf(SQLException.class);
        assertThat(isPublished(admin, APP_TABLE, id))
                .isFalse();
        assertThat(attemptsOf(admin, APP_TABLE, id))
                .isZero();
    }

    @Test
    void pollDueRedeliversOnlyDueRows() throws Exception {
        SiteId site = new SiteId(UUID.randomUUID());
        UUID oldId = UUID.randomUUID();
        UUID freshId = UUID.randomUUID();
        insert(admin, APP_TABLE, publication(oldId, site, 1,
                clock.instant().minusSeconds(3600)));
        insert(admin, APP_TABLE, publication(freshId, site, 1,
                clock.instant().plusSeconds(60)));
        ScriptedRelay relay =
                new ScriptedRelay(clock.instant());
        JdbcRelayPoller poller = poller(
                siteDataSource(dataSource(jdbcUrl,
                        "outbox_app", "outbox_app"),
                        site.value().toString()),
                APP_TABLE, relay, clock);
        JdbcRelayPoller.RelayOutcome outcome =
                poller.pollDue(clock.instant(), 10);
        assertThat(outcome.relayed()).isEqualTo(1);
        assertThat(relay.sentIds()).containsExactly(oldId);
        assertThat(isPublished(admin, APP_TABLE, freshId))
                .isFalse();
        JdbcRelayPoller.RelayOutcome none = poller.pollDue(
                clock.instant().minusSeconds(7200), 10);
        assertThat(none.relayed()).isZero();
        assertThat(none.failed()).isZero();
    }

    @Test
    void pollDueCommitFailureRollsBackAndThrows()
            throws Exception {
        SiteId site = new SiteId(UUID.randomUUID());
        UUID id = UUID.randomUUID();
        insert(admin, APP_TABLE, publication(id, site, 1,
                clock.instant().minusSeconds(3600)));
        DataSource appDs = dataSource(jdbcUrl,
                "outbox_app", "outbox_app");
        DataSource failing = failCommitAfter(appDs, 0);
        JdbcRelayPoller poller = poller(
                siteDataSource(failing,
                        site.value().toString()),
                APP_TABLE,
                new ScriptedRelay(clock.instant()), clock);
        assertThatThrownBy(() -> poller.pollDue(
                clock.instant(), 10))
                .isInstanceOf(SQLException.class);
        assertThat(isPublished(admin, APP_TABLE, id))
                .isFalse();
    }
}
