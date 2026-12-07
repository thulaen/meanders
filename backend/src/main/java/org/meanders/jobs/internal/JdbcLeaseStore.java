// REQ: REQ-26-005
// REQ: REQ-26-006
package org.meanders.jobs.internal;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.Objects;
import java.util.Optional;
import java.util.regex.Pattern;
import javax.sql.DataSource;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.SiteId;

/**
 * PostgreSQL fenced lease store. Expiry is always
 * DATABASE TIME (now() server-side, Part 26): the
 * injected worker clock is accepted for API symmetry
 * but never governs expiry, so worker clock moves
 * cannot cause early or late expiry.
 */
public final class JdbcLeaseStore {

    /** A fenced claim: lease id, token, DB-time expiry. */
    public record LeaseClaim(String leaseId,
            long fencingToken, Instant expiresAt) {
        public LeaseClaim {
            Objects.requireNonNull(leaseId, "leaseId");
            if (leaseId.isBlank()) {
                throw new IllegalArgumentException(
                        "leaseId must be non-blank");
            }
            if (fencingToken < 0) {
                throw new IllegalArgumentException(
                        "fencingToken must be >= 0");
            }
            Objects.requireNonNull(expiresAt, "expiresAt");
        }
    }

    private static final Pattern TABLE_NAME = Pattern.compile(
            "[a-z_][a-z0-9_]*(\\.[a-z_][a-z0-9_]*)*");

    private final DataSource dataSource;
    private final String table;
    private final String claimSql;
    private final String heartbeatSql;
    private final String releaseSql;
    private final String finishSql;

    /**
     * Creates a store for one lease table. The clock is
     * validated but deliberately not stored: expiry uses
     * database now(), never worker time (REQ-26-006).
     */
    public JdbcLeaseStore(DataSource dataSource, String table,
            Clock clock) {
        this.dataSource = Objects.requireNonNull(
                dataSource, "dataSource");
        Objects.requireNonNull(table, "table");
        Objects.requireNonNull(clock, "clock");
        this.table = checkTable(table);
        this.claimSql = claimSql(this.table);
        this.heartbeatSql = heartbeatSql(this.table);
        this.releaseSql = releaseSql(this.table);
        this.finishSql = finishSql(this.table);
    }

    /**
     * Claims one QUEUED job, or one expired LEASED job,
     * with SELECT FOR UPDATE SKIP LOCKED and a single
     * UPDATE that bumps the fencing token (never a
     * read-modify-write race). Empty when the row is
     * missing, held, or locked by another claimer.
     */
    public Optional<LeaseClaim> claim(String jobId,
            SiteId siteId, String owner, int ttlSeconds)
            throws SQLException {
        checkId(jobId);
        Objects.requireNonNull(siteId, "siteId");
        checkOwner(owner);
        checkTtl(ttlSeconds);
        @Nullable Connection conn = null;
        try {
            conn = dataSource.getConnection();
            @Nullable PreparedStatement stmt = null;
            @Nullable ResultSet rows = null;
            try {
                stmt = boundClaim(
                        Objects.requireNonNull(conn), jobId,
                        siteId, owner, ttlSeconds);
                rows = stmt.executeQuery();
                return readClaim(rows, jobId);
            } finally {
                if (rows != null) {
                    rows.close();
                }
                if (stmt != null) {
                    stmt.close();
                }
            }
        } finally {
            if (conn != null) {
                conn.close();
            }
        }
    }

    private static Optional<LeaseClaim> readClaim(
            @Nullable ResultSet rows, String jobId)
            throws SQLException {
        ResultSet live = Objects.requireNonNull(rows);
        if (!live.next()) {
            return Optional.empty();
        }
        Timestamp expires = Objects.requireNonNull(
                live.getTimestamp("expires_at"),
                "expires_at");
        return Optional.of(new LeaseClaim(jobId,
                live.getLong("fencing_token"),
                expires.toInstant()));
    }

    /**
     * Extends a held lease. False on a stale token, a
     * wrong owner, or an expired lease: the worker must
     * stop and never write with the revoked token.
     */
    public boolean heartbeat(String leaseId, String owner,
            long fencingToken, int ttlSeconds)
            throws SQLException {
        checkId(leaseId);
        checkOwner(owner);
        checkToken(fencingToken);
        checkTtl(ttlSeconds);
        try (Connection conn = dataSource.getConnection();
                PreparedStatement stmt = conn
                        .prepareStatement(heartbeatSql)) {
            stmt.setInt(1, ttlSeconds);
            stmt.setString(2, leaseId);
            stmt.setString(3, owner);
            stmt.setLong(4, fencingToken);
            return stmt.executeUpdate() == 1;
        }
    }

    /** Releases a held lease back to QUEUED (fenced). */
    public boolean release(String leaseId, String owner,
            long fencingToken) throws SQLException {
        checkId(leaseId);
        checkOwner(owner);
        checkToken(fencingToken);
        try (Connection conn = dataSource.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(releaseSql)) {
            stmt.setString(1, leaseId);
            stmt.setString(2, owner);
            stmt.setLong(3, fencingToken);
            return stmt.executeUpdate() == 1;
        }
    }

    /** Finishes a held lease as SUCCEEDED/FAILED (fenced). */
    public boolean finish(String leaseId, String owner,
            long fencingToken, boolean succeeded)
            throws SQLException {
        checkId(leaseId);
        checkOwner(owner);
        checkToken(fencingToken);
        try (Connection conn = dataSource.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(finishSql)) {
            stmt.setBoolean(1, succeeded);
            stmt.setString(2, leaseId);
            stmt.setString(3, owner);
            stmt.setLong(4, fencingToken);
            return stmt.executeUpdate() == 1;
        }
    }

    private PreparedStatement boundClaim(Connection conn,
            String jobId, SiteId siteId, String owner,
            int ttlSeconds) throws SQLException {
        PreparedStatement stmt =
                conn.prepareStatement(claimSql);
        stmt.setString(1, jobId);
        stmt.setString(2, siteId.value().toString());
        stmt.setString(3, owner);
        stmt.setInt(4, ttlSeconds);
        return stmt;
    }

    static String claimSql(String table) {
        String name = checkTable(table);
        return "WITH picked AS (SELECT lease_id FROM "
                + name + " WHERE lease_id = ?"
                + " AND site_id = ?"
                + " AND (state = 'QUEUED'"
                + " OR (state = 'LEASED'"
                + " AND expires_at <= now()))"
                + " FOR UPDATE SKIP LOCKED)"
                + " UPDATE " + name + " AS t"
                + " SET state = 'LEASED',"
                + " fencing_token = t.fencing_token + 1,"
                + " lease_owner = ?,"
                + " expires_at = now()"
                + " + (? * INTERVAL '1 second'),"
                + " updated_at = now() FROM picked"
                + " WHERE t.lease_id = picked.lease_id"
                + " RETURNING t.fencing_token,"
                + " t.expires_at";
    }

    static String heartbeatSql(String table) {
        return "UPDATE " + checkTable(table)
                + " SET expires_at = now()"
                + " + (? * INTERVAL '1 second'),"
                + " updated_at = now() WHERE lease_id = ?"
                + " AND lease_owner = ?"
                + " AND fencing_token = ?"
                + " AND expires_at > now()";
    }

    static String releaseSql(String table) {
        return "UPDATE " + checkTable(table)
                + " SET state = 'QUEUED',"
                + " lease_owner = NULL, expires_at = NULL,"
                + " updated_at = now() WHERE lease_id = ?"
                + " AND lease_owner = ?"
                + " AND fencing_token = ?"
                + " AND state IN ('LEASED', 'PAUSING')";
    }

    static String finishSql(String table) {
        return "UPDATE " + checkTable(table)
                + " SET state = CASE WHEN ?"
                + " THEN 'SUCCEEDED' ELSE 'FAILED' END,"
                + " lease_owner = NULL, expires_at = NULL,"
                + " updated_at = now() WHERE lease_id = ?"
                + " AND lease_owner = ?"
                + " AND fencing_token = ?"
                + " AND state IN ('LEASED', 'PAUSING')";
    }

    static String checkTable(String table) {
        Objects.requireNonNull(table, "table");
        if (!TABLE_NAME.matcher(table).matches()) {
            throw new IllegalArgumentException(
                    "table must be dotted [a-z_][a-z0-9_]*,"
                            + " got: " + table);
        }
        return table;
    }

    private static void checkId(String leaseId) {
        Objects.requireNonNull(leaseId, "leaseId");
        if (leaseId.isBlank()) {
            throw new IllegalArgumentException(
                    "leaseId must be non-blank");
        }
    }

    private static void checkOwner(String owner) {
        Objects.requireNonNull(owner, "owner");
        if (owner.isBlank()) {
            throw new IllegalArgumentException(
                    "owner must be non-blank");
        }
    }

    private static void checkTtl(int ttlSeconds) {
        if (ttlSeconds <= 0) {
            throw new IllegalArgumentException(
                    "ttlSeconds must be > 0");
        }
    }

    private static void checkToken(long fencingToken) {
        if (fencingToken < 0) {
            throw new IllegalArgumentException(
                    "fencingToken must be >= 0");
        }
    }
}
