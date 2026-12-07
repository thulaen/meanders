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
// REQ: REQ-05-058
// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.file.Path;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.apache.avro.Schema;
import org.apache.avro.generic.GenericData;
import org.apache.avro.generic.GenericRecord;
import org.meanders.kernel.core.SiteId;
import org.meanders.storage.archive.api.DeletionTombstone;
import org.meanders.storage.archive.api.ExportReceipt;
import org.meanders.storage.archive.api.ExportRow;
import org.meanders.storage.archive.internal
        .ArchiveExportSupport.CountingSource;
import org.meanders.storage.archive.internal
        .ParquetExporter.ParquetExportOptions;

/** Seeding, reading and export helpers for recovery. */
final class ArchiveRecoverySupport {

    private ArchiveRecoverySupport() {
    }

    static void truncateLogs(DataSource admin)
            throws Exception {
        execute(admin, "TRUNCATE "
                + "observability.audit_log,"
                + " observability.deletion_tombstone");
    }

    static void seedAuditRows(
            DataSource admin, SiteId site) throws Exception {
        String sql = "INSERT INTO observability.audit_log"
                + " (site_id, occurred_at, actor, action,"
                + " detail) VALUES (?, ?, ?, ?, ?::jsonb)";
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            // December rows land in audit_log_2026_12.
            for (int i = 1; i <= 6; i++) {
                stmt.setString(1,
                        site.value().toString());
                stmt.setTimestamp(2,
                        java.sql.Timestamp.from(Instant
                                .parse("2026-12-0" + i
                                        + "T10:00:00Z")));
                stmt.setString(3, "sync");
                stmt.setString(4, "post-published");
                stmt.setString(5, "{\"content_type\":"
                        + "\"post\",\"content_id\":"
                        + "\"post-" + i + "\"}");
                stmt.executeUpdate();
            }
        }
    }

    static void seedTombstones(
            DataSource admin, SiteId site, Instant when,
            String... ids) throws Exception {
        for (String id : ids) {
            insertTombstone(admin, site,
                    UUID.randomUUID(), id, when);
        }
    }

    static void insertTombstone(
            DataSource admin, SiteId site,
            UUID tombstoneId, String contentId,
            Instant when) throws SQLException {
        String sql = "INSERT INTO observability"
                + ".deletion_tombstone (tombstone_id,"
                + " site_id, content_type, content_id,"
                + " deleted_at, reason)"
                + " VALUES (?, ?, 'post', ?, ?, 'test')";
        try (Connection conn = admin.getConnection();
                PreparedStatement stmt =
                        conn.prepareStatement(sql)) {
            stmt.setObject(1, tombstoneId);
            stmt.setString(2, site.value().toString());
            stmt.setString(3, contentId);
            stmt.setTimestamp(4,
                    java.sql.Timestamp.from(when));
            stmt.executeUpdate();
        }
    }

    static List<DeletionTombstone> readTombstones(
            DataSource admin) throws Exception {
        String sql = "SELECT tombstone_id, site_id,"
                + " content_type, content_id, deleted_at"
                + " FROM observability.deletion_tombstone"
                + " ORDER BY deleted_at";
        try (Connection conn = admin.getConnection();
                Statement stmt = conn.createStatement();
                ResultSet rows = stmt.executeQuery(sql)) {
            List<DeletionTombstone> out = new ArrayList<>();
            while (rows.next()) {
                out.add(new DeletionTombstone(
                        (UUID) rows.getObject(1),
                        SiteId.parse(rows.getString(2)),
                        rows.getString(3),
                        rows.getString(4),
                        rows.getTimestamp(5).toInstant(),
                        "test"));
            }
            return List.copyOf(out);
        }
    }

    static List<Map<String, String>> snapshots(
            JdbcRowSource source) {
        List<Map<String, String>> out = new ArrayList<>();
        long offset = 0;
        while (true) {
            List<ExportRow> chunk =
                    source.readChunk(offset, 2);
            if (chunk.isEmpty()) {
                break;
            }
            for (ExportRow row : chunk) {
                out.add(Map.of("site_id",
                        row.get("site_id"),
                        "content_type",
                        row.get("content_type"),
                        "content_id",
                        row.get("content_id")));
            }
            offset += chunk.size();
        }
        return List.copyOf(out);
    }

    static List<ExportRow> rowsFor(
            List<String> columns,
            List<Map<String, String>> snapshots) {
        List<ExportRow> out = new ArrayList<>();
        for (Map<String, String> snapshot : snapshots) {
            List<String> values = new ArrayList<>();
            for (String column : columns) {
                String value = snapshot.get(column);
                values.add(value == null ? "" : value);
            }
            out.add(new ExportRow(columns, values));
        }
        return List.copyOf(out);
    }

    static List<String> contentIds(
            List<Map<String, String>> rows) {
        List<String> ids = new ArrayList<>();
        for (Map<String, String> row : rows) {
            String id = row.get("content_id");
            ids.add(id == null ? "" : id);
        }
        return List.copyOf(ids);
    }

    static GenericRecord toRecord(
            Schema schema, ExportRow row) {
        GenericRecord record =
                new GenericData.Record(schema);
        record.put("site_id", row.get("site_id"));
        record.put("content_id", row.get("content_id"));
        return record;
    }

    static void createScratch(DataSource admin)
            throws Exception {
        execute(admin, "DROP TABLE IF EXISTS "
                + "observability.restore_scratch");
        execute(admin, "CREATE TABLE "
                + "observability.restore_scratch ("
                + "audit_id BIGINT, site_id TEXT,"
                + " occurred_at TIMESTAMPTZ,"
                + " actor TEXT, action TEXT,"
                + " detail JSONB)");
    }

    static void copyToScratch(DataSource admin)
            throws Exception {
        // A backup still holds the deleted rows:
        // the restore brings everything back.
        execute(admin, "INSERT INTO observability"
                + ".restore_scratch SELECT audit_id,"
                + " site_id, occurred_at, actor,"
                + " action, detail FROM observability"
                + ".audit_log");
    }

    static void exportAllVariants(
            Path dir, Schema schema,
            List<ExportRow> rows) throws Exception {
        List<String> columns =
                List.of("site_id", "content_id");
        ExportReceipt parquet = new ParquetExporter(
                schema,
                row -> ArchiveRecoverySupport.toRecord(
                        schema, row),
                new ParquetExportOptions(2, 4096, 1024))
                .export(new CountingSource(rows),
                        dir, "aged");
        assertThat(parquet.rows()).isEqualTo(rows.size());
        ExportReceipt csv = new CsvExporter(columns, 2)
                .export(new CountingSource(rows),
                        dir.resolve("aged.csv"));
        assertThat(csv.rows()).isEqualTo(rows.size());
        ExportReceipt json = new JsonExporter(2).export(
                new CountingSource(rows),
                dir.resolve("aged.json"));
        assertThat(json.rows()).isEqualTo(rows.size());
    }

    private static void execute(
            DataSource admin, String sql) throws Exception {
        try (Connection conn = admin.getConnection();
                Statement stmt = conn.createStatement()) {
            stmt.execute(sql);
        }
    }
}
