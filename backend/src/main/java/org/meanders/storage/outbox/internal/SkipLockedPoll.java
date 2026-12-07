// REQ: REQ-25-009
package org.meanders.storage.outbox.internal;

import java.util.Objects;
import java.util.regex.Pattern;

/** Pure SKIP LOCKED SQL builders (no I/O, Part 25). */
public final class SkipLockedPoll {

    private static final Pattern TABLE_NAME = Pattern.compile(
            "[a-z_][a-z0-9_]*(\\.[a-z_][a-z0-9_]*)*");

    private static final String COLUMNS = "event_id, site_id,"
            + " aggregate_id, event_type, schema_version,"
            + " payload, occurred_at, attempts";

    /** Creates a stateless helper (all behaviour static). */
    public SkipLockedPoll() {
    }

    /** Claim query for up to limit unpublished rows. */
    public static String claimSql(String table, int limit) {
        if (limit <= 0) {
            throw new IllegalArgumentException(
                    "limit must be > 0");
        }
        return "SELECT " + COLUMNS + " FROM "
                + checkTable(table)
                + " WHERE published_at IS NULL"
                + " ORDER BY occurred_at LIMIT " + limit
                + " FOR UPDATE SKIP LOCKED";
    }

    /** Marks one event delivered (published_at = ?). */
    public static String markPublishedSql(String table) {
        return "UPDATE " + checkTable(table)
                + " SET published_at = ?"
                + " WHERE event_id = ?";
    }

    /** Counts one failed delivery attempt. */
    public static String recordAttemptSql(String table) {
        return "UPDATE " + checkTable(table)
                + " SET attempts = attempts + 1"
                + " WHERE event_id = ?";
    }

    /**
     * Due redeliveries: unpublished rows at or before
     * the caller-supplied cutoff (?), oldest first.
     */
    public static String resubmitDueSql(
            String table, int limit) {
        if (limit <= 0) {
            throw new IllegalArgumentException(
                    "limit must be > 0");
        }
        return "SELECT " + COLUMNS + " FROM "
                + checkTable(table)
                + " WHERE published_at IS NULL"
                + " AND occurred_at <= ?"
                + " ORDER BY occurred_at LIMIT " + limit
                + " FOR UPDATE SKIP LOCKED";
    }

    /** Validates a dotted table name (allowlist). */
    public static String checkTable(String table) {
        Objects.requireNonNull(table, "table");
        if (!TABLE_NAME.matcher(table).matches()) {
            throw new IllegalArgumentException(
                    "table must match [a-z_][a-z0-9_]*"
                            + " dotted, got: " + table);
        }
        return table;
    }
}
