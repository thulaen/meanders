// REQ: REQ-25-007
// REQ: REQ-13-026
package org.meanders.storage.internal;

import java.util.Objects;
import java.util.regex.Pattern;

/** Builds site_id row-level-security DDL snippets (no I/O). */
public final class RlsPolicy {

    private static final Pattern DOTTED_NAME = Pattern.compile(
            "[a-z_][a-z0-9_]*(\\.[a-z_][a-z0-9_]*)*");

    /** Creates a stateless helper (all behaviour is static). */
    public RlsPolicy() {
    }

    /** ALTER TABLE ... ENABLE ROW LEVEL SECURITY. */
    public static String enableRls(String qualifiedTable) {
        return "ALTER TABLE " + checkName(qualifiedTable, "table")
                + " ENABLE ROW LEVEL SECURITY;";
    }

    /** ALTER TABLE ... FORCE ROW LEVEL SECURITY. */
    public static String forceRls(String qualifiedTable) {
        return "ALTER TABLE " + checkName(qualifiedTable, "table")
                + " FORCE ROW LEVEL SECURITY;";
    }

    /** CREATE POLICY isolating one role to its own site rows. */
    public static String sitePolicy(
            String qualifiedTable, String policyName, String role) {
        String table = checkName(qualifiedTable, "table");
        String policy = checkName(policyName, "policy");
        String owner = checkName(role, "role");
        return "CREATE POLICY " + policy + " ON " + table
                + " FOR ALL TO " + owner
                + " USING (site_id = current_setting("
                + "'app.site_id', true));";
    }

    /** Full RLS DDL (enable, force, policy) for one table. */
    public static String forTable(
            String qualifiedTable, String policyName, String role) {
        return enableRls(qualifiedTable) + "\n"
                + forceRls(qualifiedTable) + "\n"
                + sitePolicy(qualifiedTable, policyName, role);
    }

    private static String checkName(String value, String what) {
        Objects.requireNonNull(value, what);
        if (!DOTTED_NAME.matcher(value).matches()) {
            throw new IllegalArgumentException(
                    what + " must match [a-z_][a-z0-9_]*"
                            + " dotted, got: " + value);
        }
        return value;
    }
}
