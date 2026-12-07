// REQ: REQ-15-116
// REQ: REQ-15-117
// REQ: REQ-25-007
// REQ: REQ-13-026
package org.meanders.storage.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;

/** Unit tests for site_id RLS DDL snippets. */
class RlsPolicyTest {

    private static final String TABLE = "settings.app_settings";

    @Test
    void enablesAndForcesRowSecurity() {
        assertThat(new RlsPolicy()).isNotNull();
        assertThat(RlsPolicy.enableRls(TABLE)).isEqualTo(
                "ALTER TABLE settings.app_settings"
                        + " ENABLE ROW LEVEL SECURITY;");
        assertThat(RlsPolicy.forceRls(TABLE)).isEqualTo(
                "ALTER TABLE settings.app_settings"
                        + " FORCE ROW LEVEL SECURITY;");
    }

    @Test
    void buildsSiteIsolationPolicy() {
        String ddl = RlsPolicy.sitePolicy(
                TABLE, "settings_isolation", "settings_app");
        assertThat(ddl).contains("CREATE POLICY");
        assertThat(ddl).contains("settings_isolation");
        assertThat(ddl).contains(TABLE);
        assertThat(ddl).contains("settings_app");
        assertThat(ddl).contains("site_id");
        assertThat(ddl).contains("app.site_id");
    }

    @Test
    void combinesFullTableDdl() {
        String ddl = RlsPolicy.forTable(
                TABLE, "settings_isolation", "settings_app");
        assertThat(ddl).contains("ENABLE ROW LEVEL SECURITY");
        assertThat(ddl).contains("FORCE ROW LEVEL SECURITY");
        assertThat(ddl).contains("CREATE POLICY");
        assertThat(ddl).contains("site_id");
    }

    @Test
    void rejectsBlankNames() {
        assertThatThrownBy(
                () -> RlsPolicy.enableRls(" "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> RlsPolicy.sitePolicy(
                TABLE, " ", "settings_app"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> RlsPolicy.sitePolicy(
                TABLE, "settings_isolation", " "))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsInjectedIdentifiers() {
        assertThatThrownBy(
                () -> RlsPolicy.enableRls("t; DROP TABLE x"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> RlsPolicy.sitePolicy(
                TABLE, "p\" OR \"1\"=\"1", "settings_app"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> RlsPolicy.sitePolicy(
                TABLE, "settings_isolation", "r;evil"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void coversForceAndForTable() {
        // Null identifiers are rejected by requireNonNull;
        // direct-null calls do not compile under NullAway, so
        // only the testable shapes are asserted here.
        assertThatThrownBy(() -> RlsPolicy.forTable(
                TABLE, "bad name!", "settings_app"))
                .isInstanceOf(IllegalArgumentException.class);
        String ddl = RlsPolicy.forTable(
                TABLE, "settings_isolation", "settings_app");
        assertThat(ddl).contains("FORCE ROW LEVEL SECURITY");
    }
}
