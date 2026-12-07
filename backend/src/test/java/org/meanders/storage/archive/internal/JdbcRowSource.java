// REQ: REQ-05-058
package org.meanders.storage.archive.internal;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.meanders.storage.archive.api.ExportRow;
import org.meanders.storage.archive.api.RowSource;

/**
 * JDBC chunk source over audit-style tables for
 * recovery tests (SELECT ... LIMIT/OFFSET ordered
 * by audit_id; test support only).
 */
final class JdbcRowSource implements RowSource {

    private static final List<String> COLUMNS = List.of(
            "audit_id", "site_id", "content_type",
            "content_id", "occurred_at", "actor",
            "action");

    private final DataSource dataSource;
    private final String table;

    private JdbcRowSource(
            DataSource dataSource, String table) {
        this.dataSource = dataSource;
        this.table = table;
    }

    /** Source over the partitioned audit log. */
    static JdbcRowSource auditLog(DataSource dataSource) {
        return new JdbcRowSource(dataSource,
                "observability.audit_log");
    }

    /** Source over the restore scratch table. */
    static JdbcRowSource scratch(DataSource dataSource) {
        return new JdbcRowSource(dataSource,
                "observability.restore_scratch");
    }

    @Override
    public List<ExportRow> readChunk(
            long offset, int limit) {
        if (offset < 0 || limit <= 0) {
            throw new IllegalArgumentException(
                    "bad window");
        }
        // Table-qualified sort key: a bare ORDER BY
        // audit_id would bind to the audit_id::TEXT
        // output alias and sort lexicographically.
        String sql = "SELECT audit_id::TEXT, site_id,"
                + " detail->>'content_type',"
                + " detail->>'content_id',"
                + " to_char(occurred_at,"
                + " 'YYYY-MM-DD\"T\"HH24:MI:SSOF'),"
                + " actor, action"
                + " FROM " + table
                + " ORDER BY " + table + ".audit_id"
                + " LIMIT ? OFFSET ?";
        try (Connection conn =
                dataSource.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setInt(1, limit);
            stmt.setLong(2, offset);
            try (ResultSet rows = stmt.executeQuery()) {
                return List.copyOf(readRows(rows));
            }
        } catch (SQLException ex) {
            throw new IllegalStateException(ex);
        }
    }

    private static List<ExportRow> readRows(ResultSet rows)
            throws SQLException {
        List<ExportRow> out = new ArrayList<>();
        while (rows.next()) {
            List<String> values = new ArrayList<>(
                    COLUMNS.size());
            for (int i = 1; i <= COLUMNS.size(); i++) {
                String value = rows.getString(i);
                values.add(value == null ? "" : value);
            }
            out.add(new ExportRow(COLUMNS, values));
        }
        return out;
    }

    @Override
    public long estimateCount() {
        try (Connection conn =
                dataSource.getConnection();
                Statement stmt = conn.createStatement();
                ResultSet rows = stmt.executeQuery(
                        "SELECT COUNT(*) FROM "
                                + table)) {
            rows.next();
            return rows.getLong(1);
        } catch (SQLException ex) {
            throw new IllegalStateException(ex);
        }
    }
}
