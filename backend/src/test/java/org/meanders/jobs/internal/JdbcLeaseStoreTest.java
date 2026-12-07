// REQ: REQ-26-005
// REQ: REQ-26-006
package org.meanders.jobs.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.meanders.jobs.internal.JdbcLeaseStoreSupport.*;

import java.sql.SQLException;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.postgresql.ds.PGSimpleDataSource;

/** Validation and SQL shape tests (no database needed). */
class JdbcLeaseStoreTest {

    private static final String TABLE = "jobs.lease_job";
    private static final Clock CLOCK = Clock.fixed(
            Instant.parse("2026-12-07T00:00:00Z"),
            ZoneOffset.UTC);
    private static final SiteId SITE = new SiteId(
            UUID.fromString("22222222-2222-2222-2222-"
                    + "222222222222"));

    @Test
    void claimSqlClaimsQueuedOrExpiredWithSkipLocked() {
        String sql = JdbcLeaseStore.claimSql(TABLE);
        assertThat(sql).contains("FOR UPDATE SKIP LOCKED");
        assertThat(sql).contains("state = 'QUEUED'");
        assertThat(sql).contains("state = 'LEASED'");
        assertThat(sql).contains("expires_at <= now()");
        assertThat(sql)
                .contains("fencing_token = t.fencing_token + 1");
        assertThat(sql).contains("RETURNING");
        assertThat(sql).contains("? * INTERVAL '1 second'");
    }

    @Test
    void heartbeatSqlIsFencedOnTokenOwnerAndExpiry() {
        String sql = JdbcLeaseStore.heartbeatSql(TABLE);
        assertThat(sql).contains("lease_owner = ?");
        assertThat(sql).contains("fencing_token = ?");
        assertThat(sql).contains("expires_at > now()");
    }

    @Test
    void releaseSqlRequeuesHeldLeasesOnly() {
        String sql = JdbcLeaseStore.releaseSql(TABLE);
        assertThat(sql).contains("SET state = 'QUEUED'");
        assertThat(sql).contains("IN ('LEASED', 'PAUSING')");
    }

    @Test
    void finishSqlEndsHeldLeasesOnly() {
        String sql = JdbcLeaseStore.finishSql(TABLE);
        assertThat(sql).contains("'SUCCEEDED'");
        assertThat(sql).contains("'FAILED'");
        assertThat(sql).contains("IN ('LEASED', 'PAUSING')");
    }

    @Test
    void rejectsBadTableNames() {
        assertThat(JdbcLeaseStore.checkTable(TABLE))
                .isEqualTo(TABLE);
        assertThatThrownBy(
                () -> JdbcLeaseStore.checkTable("a b"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> JdbcLeaseStore.checkTable("Jobs.x"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> JdbcLeaseStore.checkTable("jobs;drop"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> JdbcLeaseStore
                        .claimSql("not a table"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBadConstructorArguments() {
        assertThatThrownBy(() -> new JdbcLeaseStore(
                new PGSimpleDataSource(), "a b", CLOCK))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBadClaimHeartbeatReleaseFinishArguments()
            throws Exception {
        JdbcLeaseStore store = new JdbcLeaseStore(
                new PGSimpleDataSource(), TABLE, CLOCK);
        assertThatThrownBy(() -> store.claim("  ", SITE,
                "w", 60))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.claim("j", SITE, "  ", 60))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.claim("j", SITE, "w", 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> store.heartbeat("j", "w",
                -1L, 60))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.heartbeat(" ", "w", 1L, 60))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.heartbeat("j", "w", 1L, -5))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBlankOwnersAndLeases()
            throws Exception {
        JdbcLeaseStore store = new JdbcLeaseStore(
                new PGSimpleDataSource(), TABLE, CLOCK);
        assertThatThrownBy(
                () -> store.heartbeat("j", " ", 1L, 60))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.release("", "w", 1L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.release("j", " ", 1L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.release("j", "w", -1L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.finish("j", "", 1L, true))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.finish(" ", "w", 1L, false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> store.finish("j", "w", -1L, true))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void claimClosesResourcesWhenStatementsFail() {
        SQLException failure = new SQLException("down");
        Instant now = CLOCK.instant();
        JdbcLeaseStore prepareFail = new JdbcLeaseStore(
                prepareThrowing(failure), TABLE, CLOCK);
        assertThatThrownBy(
                () -> prepareFail.claim("j", SITE, "w", 60))
                .isInstanceOf(SQLException.class);
        JdbcLeaseStore queryFail = new JdbcLeaseStore(
                queryThrowing(failure), TABLE, CLOCK);
        assertThatThrownBy(
                () -> queryFail.claim("j", SITE, "w", 60))
                .isInstanceOf(SQLException.class);
        JdbcLeaseStore nextFail = new JdbcLeaseStore(
                rowsThrowing(failure, now), TABLE, CLOCK);
        assertThatThrownBy(
                () -> nextFail.claim("j", SITE, "w", 60))
                .isInstanceOf(SQLException.class);
        JdbcLeaseStore connFail = new JdbcLeaseStore(
                connectionThrowing(failure), TABLE, CLOCK);
        assertThatThrownBy(
                () -> connFail.claim("j", SITE, "w", 60))
                .isInstanceOf(SQLException.class);
        JdbcLeaseStore nullConn = new JdbcLeaseStore(
                nullConnection(), TABLE, CLOCK);
        assertThatThrownBy(
                () -> nullConn.claim("j", SITE, "w", 60))
                .isInstanceOf(NullPointerException.class);
    }

    @Test
    void claimPropagatesCloseFailures() {
        SQLException failure = new SQLException("down");
        Instant now = CLOCK.instant();
        JdbcLeaseStore closeFail = new JdbcLeaseStore(
                closeThrowing(failure, now), TABLE, CLOCK);
        assertThatThrownBy(
                () -> closeFail.claim("j", SITE, "w", 60))
                .isInstanceOf(SQLException.class)
                .hasMessage("down");
        JdbcLeaseStore stmtCloseFail = new JdbcLeaseStore(
                stmtCloseThrowing(failure, now), TABLE,
                CLOCK);
        assertThatThrownBy(
                () -> stmtCloseFail.claim("j", SITE, "w",
                        60))
                .isInstanceOf(SQLException.class)
                .hasMessage("down");
    }

    @Test
    void heartbeatReleaseFinishPropagateConnectionFailure() {
        SQLException failure = new SQLException("down");
        JdbcLeaseStore store = new JdbcLeaseStore(
                connectionThrowing(failure), TABLE, CLOCK);
        assertThatThrownBy(
                () -> store.heartbeat("j", "w", 1L, 60))
                .isInstanceOf(SQLException.class);
        assertThatThrownBy(
                () -> store.release("j", "w", 1L))
                .isInstanceOf(SQLException.class);
        assertThatThrownBy(
                () -> store.finish("j", "w", 1L, true))
                .isInstanceOf(SQLException.class);
    }

    @Test
    void leaseClaimRejectsBadShapes() {
        assertThatThrownBy(() -> new JdbcLeaseStore.LeaseClaim(
                "  ", 1L, CLOCK.instant()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new JdbcLeaseStore.LeaseClaim(
                "j", -1L, CLOCK.instant()))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
