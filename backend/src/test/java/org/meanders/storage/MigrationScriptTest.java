// REQ: REQ-15-123
// REQ: REQ-15-124
// REQ: REQ-25-004
// REQ: REQ-25-007
// REQ: REQ-32-001
// REQ: REQ-32-013
package org.meanders.storage;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Objects;
import org.junit.jupiter.api.Test;
import org.meanders.storage.api.DatabaseRole;

/** Reads per-module migrations and asserts their contract. */
class MigrationScriptTest {

    private static String migration(
            String module, String file) throws IOException {
        String path = "/db/migration/" + module + "/" + file;
        try (var stream = MigrationScriptTest.class
                .getResourceAsStream(path)) {
            byte[] raw = Objects.requireNonNull(
                    stream, "migration missing: " + path)
                    .readAllBytes();
            return new String(raw, StandardCharsets.UTF_8);
        }
    }

    private static String all() throws IOException {
        return migration("settings", "V1__settings.sql")
                + migration(
                        "observability", "V2__observability.sql")
                + migration("outbox", "V3__outbox.sql")
                + migration("jobs", "V4__jobs.sql")
                + migration(
                        "operations", "V5__operations.sql");
    }

    @Test
    void createsModuleSchemasAndTables() throws IOException {
        String sql = all();
        for (String schema : new String[] {
                "settings", "observability", "outbox", "jobs",
                "operations"}) {
            assertThat(sql)
                    .contains("CREATE SCHEMA IF NOT EXISTS "
                            + schema);
        }
        assertThat(sql).contains(
                "CREATE TABLE IF NOT EXISTS settings.app_settings");
        assertThat(sql).contains(
                "CREATE TABLE IF NOT EXISTS observability.incident");
        assertThat(sql).contains(
                "CREATE TABLE IF NOT EXISTS jobs.lease_job");
        assertThat(sql).contains(
                "CREATE TABLE IF NOT EXISTS"
                        + " operations.backup_run");
    }

    @Test
    void partitionsAuditLogByRange() throws IOException {
        String sql = migration(
                "observability", "V2__observability.sql");
        assertThat(sql).contains("PARTITION BY RANGE");
        assertThat(sql).contains("observability.audit_log");
        assertThat(sql).contains("PARTITION OF");
        assertThat(sql).contains("audit_log_default");
        assertThat(sql).contains("audit_log_2026_12");
    }

    @Test
    void outboxTablesUseFillfactor80() throws IOException {
        String sql =
                migration("outbox", "V3__outbox.sql");
        assertThat(sql).contains("event_publication_app");
        assertThat(sql).contains("event_publication_worker");
        assertThat(sql).contains("WITH (fillfactor = 80)");
    }

    @Test
    void enforcesSiteRowSecurity() throws IOException {
        String sql = all();
        assertThat(sql).contains("ENABLE ROW LEVEL SECURITY");
        assertThat(sql).contains("FORCE ROW LEVEL SECURITY");
        assertThat(sql).contains("CREATE POLICY");
        assertThat(sql).contains("site_id");
        assertThat(sql).contains("app.site_id");
    }

    @Test
    void grantsRolesAndRevokesPublic() throws IOException {
        String sql = all();
        assertThat(DatabaseRole.valueOf("SETTINGS_APP"))
                .isEqualTo(DatabaseRole.SETTINGS_APP);
        for (DatabaseRole role : DatabaseRole.values()) {
            assertThat(sql).contains(role.roleName());
            assertThat(sql).contains(role.schema());
            assertThat(role.roleName()).isNotBlank();
            assertThat(role.schema()).isNotBlank();
        }
        assertThat(sql).contains("GRANT");
        assertThat(sql).contains("REVOKE");
        assertThat(sql).contains("FROM PUBLIC");
        assertThat(sql).contains("FOR SELECT TO aot_training");
    }
}
