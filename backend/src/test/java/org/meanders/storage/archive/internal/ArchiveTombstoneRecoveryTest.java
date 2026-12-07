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
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.meanders.storage.archive.internal
        .ArchiveRecoverySupport.contentIds;
import static org.meanders.storage.archive.internal
        .ArchiveRecoverySupport.rowsFor;
import static org.meanders.storage.archive.internal
        .ArchiveRecoverySupport.snapshots;

import java.nio.file.Path;
import java.sql.SQLException;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.apache.avro.Schema;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.api.parallel.Execution;
import org.junit.jupiter.api.parallel.ExecutionMode;
import org.meanders.kernel.core.SiteId;
import org.meanders.storage.archive.api.DeletionTombstone;
import org.meanders.storage.archive.api.ExportRow;
import org.postgresql.ds.PGSimpleDataSource;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.postgresql.PostgreSQLContainer;

/**
 * Slice proof: tombstones filter exports and a
 * restore re-applying the list leaks nothing.
 */
@Testcontainers
@Execution(ExecutionMode.SAME_THREAD)
class ArchiveTombstoneRecoveryTest {

    private static final Schema SCHEMA =
            new Schema.Parser().parse("{\"type\":\"record\","
                    + "\"name\":\"AuditRow\",\"fields\":["
                    + "{\"name\":\"site_id\","
                    + "\"type\":\"string\"},"
                    + "{\"name\":\"content_id\","
                    + "\"type\":\"string\"}]}");

    private static final SiteId SITE = new SiteId(
            UUID.fromString("22222222-2222-2222-2222-"
                    + "222222222222"));

    private static final Instant DELETED =
            Instant.parse("2026-12-06T00:00:00Z");

    @Container
    private static final PostgreSQLContainer POSTGRES =
            new PostgreSQLContainer("postgres:19-alpine");

    private static DataSource admin;

    @BeforeAll
    static void migrate() {
        PGSimpleDataSource ds = new PGSimpleDataSource();
        ds.setUrl(POSTGRES.getJdbcUrl());
        ds.setUser(POSTGRES.getUsername());
        ds.setPassword(POSTGRES.getPassword());
        admin = ds;
        // One version per Flyway location (V1
        // settings, V2+V3 observability, V3+V6
        // outbox), so each module migrates with its
        // own history table.
        migrateModule("settings",
                "flyway_settings_history");
        migrateModule("observability",
                "flyway_observability_history");
        migrateModule("outbox", "flyway_outbox_history");
    }

    @Test
    void exportsExcludeTombstonedRows(
            @TempDir Path dir) throws Exception {
        ArchiveRecoverySupport.truncateLogs(admin);
        ArchiveRecoverySupport.seedAuditRows(admin, SITE);
        ArchiveRecoverySupport.seedTombstones(admin, SITE,
                DELETED, "post-2", "post-5");

        JdbcRowSource source =
                JdbcRowSource.auditLog(admin);
        assertThat(source.estimateCount()).isEqualTo(6);
        assertThat(source.readChunk(0, 10).getFirst()
                .get("occurred_at")).matches(
                        "\\d{4}-\\d{2}-\\d{2}"
                                + "T\\d{2}:\\d{2}:\\d{2}.*");
        List<DeletionTombstone> tombstones =
                ArchiveRecoverySupport
                        .readTombstones(admin);
        assertThat(tombstones).hasSize(2);

        List<Map<String, String>> kept =
                TombstoneReplayVerifier.filterExport(
                        snapshots(source), tombstones,
                        DELETED);
        assertThat(contentIds(kept)).containsExactly(
                "post-1", "post-3", "post-4", "post-6");

        List<ExportRow> exportRows = rowsFor(
                List.of("site_id", "content_id"), kept);
        ArchiveRecoverySupport.exportAllVariants(
                dir, SCHEMA, exportRows);
        assertThat(TombstoneReplayVerifier
                .verifyRestored(kept, tombstones,
                        DELETED)).isEmpty();
    }

    @Test
    void restoreReappliesTombstoneList()
            throws Exception {
        ArchiveRecoverySupport.truncateLogs(admin);
        ArchiveRecoverySupport.createScratch(admin);
        ArchiveRecoverySupport.seedAuditRows(admin, SITE);
        ArchiveRecoverySupport.seedTombstones(admin, SITE,
                DELETED, "post-2", "post-5");
        ArchiveRecoverySupport.copyToScratch(admin);

        List<DeletionTombstone> tombstones =
                ArchiveRecoverySupport
                        .readTombstones(admin);
        List<Map<String, String>> restored = snapshots(
                JdbcRowSource.scratch(admin));
        assertThat(restored).hasSize(6);

        List<Map<String, String>> violations =
                TombstoneReplayVerifier.verifyRestored(
                        restored, tombstones, DELETED);
        assertThat(contentIds(violations)).containsExactly(
                "post-2", "post-5");

        List<Map<String, String>> cleaned =
                TombstoneReplayVerifier.filterExport(
                        restored, tombstones, DELETED);
        assertThat(TombstoneReplayVerifier
                .verifyRestored(cleaned, tombstones,
                        DELETED)).isEmpty();
        assertThat(contentIds(cleaned)).containsExactly(
                "post-1", "post-3", "post-4", "post-6");
    }

    @Test
    void tombstoneKeyIsUnique() throws Exception {
        ArchiveRecoverySupport.truncateLogs(admin);
        ArchiveRecoverySupport.insertTombstone(admin, SITE,
                UUID.randomUUID(), "post-9", DELETED);
        assertThatThrownBy(() ->
                ArchiveRecoverySupport.insertTombstone(
                        admin, SITE, UUID.randomUUID(),
                        "post-9", DELETED))
                .isInstanceOf(SQLException.class);
    }

    private static void migrateModule(
            String module, String historyTable) {
        Flyway.configure()
                .dataSource(admin)
                .schemas(module)
                .locations("classpath:db/migration/"
                        + module)
                .table(historyTable)
                .load()
                .migrate();
    }
}
