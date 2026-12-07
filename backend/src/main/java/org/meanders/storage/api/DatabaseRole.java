// REQ: REQ-25-007
// REQ: REQ-04-069
package org.meanders.storage.api;

import java.util.Objects;

/** One database role per module schema (Part 25 data ownership). */
public enum DatabaseRole {
    SETTINGS_APP("settings_app", "settings"),
    OBSERVABILITY_APP("observability_app", "observability"),
    AUDIT_APP("audit_app", "observability"),
    OUTBOX_APP("outbox_app", "outbox"),
    OUTBOX_WORKER("outbox_worker", "outbox"),
    JOBS_APP("jobs_app", "jobs"),
    OPERATIONS_APP("operations_app", "operations"),
    AOT_TRAINING("aot_training", "operations");

    private final String roleName;
    private final String schema;

    DatabaseRole(String roleName, String schema) {
        this.roleName =
                Objects.requireNonNull(roleName, "roleName");
        this.schema = Objects.requireNonNull(schema, "schema");
    }

    /** Database login role name switched to per transaction. */
    public String roleName() {
        return roleName;
    }

    /** Schema owned by this role. */
    public String schema() {
        return schema;
    }
}
