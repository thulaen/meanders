// REQ: REQ-04-069
// REQ: REQ-26-005
// REQ: REQ-26-006
package org.meanders.jobs.internal;

import com.zaxxer.hikari.HikariDataSource;
import java.lang.reflect.Proxy;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.Statement;
import java.time.Clock;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.meanders.jobs.internal.JdbcLeaseStore.LeaseClaim;
import org.meanders.kernel.core.SiteId;
import org.postgresql.ds.PGSimpleDataSource;

import static org.assertj.core.api.Assertions.assertThat;

/** JDBC helpers for the lease fencing tests. */
final class LeaseFencingSupport {

    /** Observed lease row (state plus fencing token). */
    record Row(String state, long token) {
    }

    private LeaseFencingSupport() {
    }

    static void migrateModule(DataSource admin, String module,
            String historyTable) {
        Flyway.configure()
                .dataSource(admin)
                .schemas(module)
                .locations("classpath:db/migration/"
                        + module)
                .table(historyTable)
                .load()
                .migrate();
    }

    static void cleanTable(DataSource admin, String table)
            throws Exception {
        try (Connection conn = admin.getConnection();
                Statement stmt = conn.createStatement()) {
            stmt.execute("TRUNCATE " + table);
        }
    }

    static JdbcLeaseStore store(DataSource siteDataSource,
            String table, Clock clock) {
        return new JdbcLeaseStore(siteDataSource, table,
                clock);
    }

    static DataSource siteDataSource(String jdbcUrl,
            SiteId site) {
        PGSimpleDataSource ds = new PGSimpleDataSource();
        ds.setUrl(jdbcUrl);
        ds.setUser("jobs_app");
        ds.setPassword("jobs_app");
        return siteProxy(ds, site);
    }

    static HikariDataSource pool(String jdbcUrl) {
        HikariDataSource pool = new HikariDataSource();
        pool.setJdbcUrl(jdbcUrl);
        pool.setUsername("jobs_app");
        pool.setPassword("jobs_app");
        pool.setMaximumPoolSize(32);
        return pool;
    }

    static DataSource siteProxy(DataSource inner,
            SiteId site) {
        return (DataSource) Proxy.newProxyInstance(
                LeaseFencingSupport.class.getClassLoader(),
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
                                    + site.value() + "'");
                        }
                        return conn;
                    }
                    return result;
                });
    }

    static void insert(DataSource admin, String table,
            String leaseId, SiteId site) throws Exception {
        String sql = "INSERT INTO " + table
                + " (lease_id, site_id, state, fencing_token)"
                + " VALUES (?, ?, 'QUEUED', 0)";
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setString(1, leaseId);
            stmt.setString(2, site.value().toString());
            stmt.executeUpdate();
        }
    }

    static void setExpired(DataSource admin, String table,
            String leaseId) throws Exception {
        String sql = "UPDATE " + table
                + " SET expires_at = now()"
                + " - INTERVAL '1 minute'"
                + " WHERE lease_id = ?";
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setString(1, leaseId);
            stmt.executeUpdate();
        }
    }

    static Row readRow(DataSource admin, String table,
            String leaseId) throws Exception {
        String sql = "SELECT state, fencing_token FROM "
                + table + " WHERE lease_id = ?";
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setString(1, leaseId);
            try (ResultSet rows = stmt.executeQuery()) {
                assertThat(rows.next()).isTrue();
                return new Row(rows.getString(1),
                        rows.getLong(2));
            }
        }
    }

    static SiteId randomSite() {
        return new SiteId(UUID.randomUUID());
    }

    /** Shared start/done/won state for one claim race. */
    record Race(CountDownLatch start, CountDownLatch done,
            ConcurrentLinkedQueue<LeaseClaim> won) {
    }

    static List<String> insertRaceJobs(DataSource admin,
            String table, SiteId site, int count)
            throws Exception {
        List<String> ids = new ArrayList<>();
        for (int i = 0; i < count; i++) {
            ids.add("job-race-" + i);
            insert(admin, table, ids.get(i), site);
        }
        return ids;
    }

    static ConcurrentLinkedQueue<LeaseClaim> raceClaims(
            JdbcLeaseStore store, SiteId site,
            List<String> ids, int threads) throws Exception {
        ExecutorService exec =
                Executors.newFixedThreadPool(threads);
        try {
            Race race = new Race(new CountDownLatch(1),
                    new CountDownLatch(threads),
                    new ConcurrentLinkedQueue<>());
            for (int t = 0; t < threads; t++) {
                final String owner = "worker-" + t;
                exec.execute(() -> claimAll(store, site, ids,
                        owner, race));
            }
            race.start().countDown();
            assertThat(race.done().await(120,
                    TimeUnit.SECONDS)).isTrue();
            exec.shutdown();
            assertThat(exec.awaitTermination(60,
                    TimeUnit.SECONDS)).isTrue();
            return race.won();
        } finally {
            exec.shutdownNow();
        }
    }

    private static void claimAll(JdbcLeaseStore store,
            SiteId site, List<String> ids, String owner,
            Race race) {
        try {
            race.start().await();
            for (String id : ids) {
                Optional<LeaseClaim> got =
                        store.claim(id, site, owner, 60);
                got.ifPresent(race.won()::add);
            }
        } catch (Exception ex) {
            throw new IllegalStateException(ex);
        } finally {
            race.done().countDown();
        }
    }
}
