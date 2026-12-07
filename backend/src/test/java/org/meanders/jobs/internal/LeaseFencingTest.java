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
package org.meanders.jobs.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.meanders.jobs.internal.LeaseFencingSupport.*;

import com.zaxxer.hikari.HikariDataSource;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.Statement;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.concurrent.ConcurrentLinkedQueue;
import javax.sql.DataSource;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.parallel.Execution;
import org.junit.jupiter.api.parallel.ExecutionMode;
import org.meanders.jobs.internal.JdbcLeaseStore.LeaseClaim;
import org.meanders.kernel.core.SiteId;
import org.postgresql.ds.PGSimpleDataSource;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.postgresql.PostgreSQLContainer;

/** Fencing proof: one holder, stale rejections, DB time. */
@Testcontainers
@Execution(ExecutionMode.SAME_THREAD)
class LeaseFencingTest {

    private static final String TABLE = "jobs.lease_job";
    private static final Clock CLOCK = Clock.fixed(
            Instant.parse("2026-12-07T00:00:00Z"),
            ZoneOffset.UTC);

    @Container
    private static final PostgreSQLContainer POSTGRES =
            new PostgreSQLContainer("postgres:19-alpine");

    private static DataSource admin;
    private static String jdbcUrl;

    @BeforeAll
    static void migrate() throws Exception {
        jdbcUrl = POSTGRES.getJdbcUrl();
        PGSimpleDataSource ds = new PGSimpleDataSource();
        ds.setUrl(jdbcUrl);
        ds.setUser(POSTGRES.getUsername());
        ds.setPassword(POSTGRES.getPassword());
        admin = ds;
        migrateModule(admin, "settings",
                "flyway_settings_history");
        try (Connection conn = admin.getConnection();
                Statement stmt = conn.createStatement()) {
            stmt.execute("ALTER ROLE jobs_app"
                    + " WITH LOGIN PASSWORD 'jobs_app'");
        }
        migrateModule(admin, "observability",
                "flyway_observability_history");
        migrateModule(admin, "outbox", "flyway_outbox_history");
        migrateModule(admin, "jobs", "flyway_jobs_history");
    }

    @BeforeEach
    void cleanLeaseTable() throws Exception {
        cleanTable(admin, TABLE);
    }

    @Test
    void concurrentClaimsGrantEachJobOnce() throws Exception {
        SiteId site = randomSite();
        List<String> ids =
                insertRaceJobs(admin, TABLE, site, 10);
        HikariDataSource pool = pool(jdbcUrl);
        try {
            JdbcLeaseStore store = store(
                    siteProxy(pool, site), TABLE, CLOCK);
            ConcurrentLinkedQueue<LeaseClaim> won =
                    raceClaims(store, site, ids, 100);
            assertThat(won).hasSize(ids.size());
            assertThat(won.stream().map(LeaseClaim::leaseId)
                    .distinct()).hasSize(ids.size());
            assertThat(won.stream()
                    .map(LeaseClaim::fencingToken).distinct())
                    .containsExactly(1L);
        } finally {
            pool.close();
        }
    }

    @Test
    void staleTokenRejectedAfterReclaim() throws Exception {
        SiteId site = randomSite();
        insert(admin, TABLE, "job-stale", site);
        JdbcLeaseStore store =
                store(siteDataSource(jdbcUrl, site), TABLE,
                        CLOCK);
        LeaseClaim first = store
                .claim("job-stale", site, "w-1", 60)
                .orElseThrow();
        assertThat(first.fencingToken()).isEqualTo(1L);
        assertThat(store.heartbeat("job-stale", "w-1", 1L,
                60)).isTrue();
        assertThat(store.release("job-stale", "w-1", 1L))
                .isTrue();
        LeaseClaim second = store
                .claim("job-stale", site, "w-2", 60)
                .orElseThrow();
        assertThat(second.fencingToken()).isEqualTo(2L);
        assertThat(store.heartbeat("job-stale", "w-1", 1L,
                60)).isFalse();
        assertThat(store.heartbeat("job-stale", "w-2", 2L,
                60)).isTrue();
        assertThat(store.heartbeat("job-stale", "nope", 2L,
                60)).isFalse();
        assertThat(store.heartbeat("job-stale", "w-2", 0L,
                60)).isFalse();
        LeaseClaim zero = new LeaseClaim("job-stale", 0L,
                first.expiresAt());
        assertThat(zero.fencingToken()).isZero();
    }

    @Test
    void heartbeatAfterExpiryRejected() throws Exception {
        SiteId site = randomSite();
        insert(admin, TABLE, "job-exp", site);
        JdbcLeaseStore store =
                store(siteDataSource(jdbcUrl, site), TABLE,
                        CLOCK);
        LeaseClaim first = store
                .claim("job-exp", site, "w", 3600)
                .orElseThrow();
        assertThat(first.fencingToken()).isEqualTo(1L);
        setExpired(admin, TABLE, "job-exp");
        assertThat(store.heartbeat("job-exp", "w", 1L,
                60)).isFalse();
        LeaseClaim second = store
                .claim("job-exp", site, "w", 60)
                .orElseThrow();
        assertThat(second.fencingToken()).isEqualTo(2L);
    }

    @Test
    void workerClockCannotMoveExpiry() throws Exception {
        SiteId site = randomSite();
        insert(admin, TABLE, "job-past", site);
        insert(admin, TABLE, "job-future", site);
        Clock past = Clock.fixed(
                Instant.parse("2000-01-01T00:00:00Z"),
                ZoneOffset.UTC);
        Clock future = Clock.fixed(
                Instant.parse("2100-01-01T00:00:00Z"),
                ZoneOffset.UTC);
        DataSource ds = siteDataSource(jdbcUrl, site);
        JdbcLeaseStore pastStore =
                new JdbcLeaseStore(ds, TABLE, past);
        JdbcLeaseStore futureStore =
                new JdbcLeaseStore(ds, TABLE, future);
        assertThat(pastStore.claim("job-past", site, "w",
                60)).isPresent();
        assertThat(futureStore.claim("job-future", site, "w",
                60)).isPresent();
        assertThat(pastStore.heartbeat("job-past", "w", 1L,
                60)).isTrue();
        assertThat(futureStore.heartbeat("job-future", "w",
                1L, 60)).isTrue();
    }

    @Test
    void releaseAndFinishAreFenced() throws Exception {
        SiteId site = randomSite();
        insert(admin, TABLE, "job-end", site);
        insert(admin, TABLE, "job-fail", site);
        JdbcLeaseStore store =
                store(siteDataSource(jdbcUrl, site), TABLE,
                        CLOCK);
        assertThat(store.claim("job-end", site, "w", 60))
                .isPresent();
        assertThat(store.heartbeat("job-end", "w", 999L,
                60)).isFalse();
        assertThat(store.release("job-end", "w", 999L))
                .isFalse();
        assertThat(store.release("job-end", "w", 1L)).isTrue();
        assertThat(readRow(admin, TABLE, "job-end").state())
                .isEqualTo("QUEUED");
        assertThat(store.heartbeat("job-end", "w", 1L,
                60)).isFalse();
        assertThat(store.claim("job-end", site, "w", 60))
                .isPresent();
        assertThat(store.finish("job-end", "nope", 2L,
                true)).isFalse();
        assertThat(store.finish("job-end", "w", 2L, true))
                .isTrue();
        assertThat(readRow(admin, TABLE, "job-end").state())
                .isEqualTo("SUCCEEDED");
        assertThat(store.claim("job-fail", site, "w", 60))
                .isPresent();
        assertThat(store.finish("job-fail", "w", 1L, false))
                .isTrue();
        assertThat(readRow(admin, TABLE, "job-fail").state())
                .isEqualTo("FAILED");
        assertThat(store.finish("job-end", "w", 2L, true))
                .isFalse();
    }

    @Test
    void claimSkipsLockedHeldAndMissingRows()
            throws Exception {
        SiteId site = randomSite();
        insert(admin, TABLE, "job-lock", site);
        insert(admin, TABLE, "job-held", site);
        JdbcLeaseStore store =
                store(siteDataSource(jdbcUrl, site), TABLE,
                        CLOCK);
        assertThat(store.claim("job-held", site, "w",
                3600)).isPresent();
        assertThat(store.claim("job-held", site, "w2", 60))
                .isEmpty();
        assertThat(store.claim("job-missing", site, "w",
                60)).isEmpty();
        Connection blocker = admin.getConnection();
        blocker.setAutoCommit(false);
        try (PreparedStatement lock = blocker.prepareStatement(
                "SELECT lease_id FROM " + TABLE
                        + " WHERE lease_id = ? FOR UPDATE")) {
            lock.setString(1, "job-lock");
            try (ResultSet rows = lock.executeQuery()) {
                assertThat(rows.next()).isTrue();
                assertThat(store.claim("job-lock", site, "w",
                        60)).isEmpty();
            }
        } finally {
            blocker.rollback();
            blocker.close();
        }
        assertThat(store.claim("job-lock", site, "w", 60))
                .isPresent();
    }
}
