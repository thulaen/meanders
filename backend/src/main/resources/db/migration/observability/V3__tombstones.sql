-- REQ: REQ-32-001
-- REQ: REQ-13-053
--
-- B1-11 V3 tombstones: privacy deletion tombstone log in
-- the observability schema (Gap 178). A tombstone is kept
-- for as long as the oldest retained backup, and is never
-- removed while any backup that could hold the deleted
-- data exists (part 13). Expand-only additive change: a
-- new table, no alteration of existing tables, so N-1
-- code keeps running (REQ-32-001 expand/contract).

CREATE TABLE IF NOT EXISTS
    observability.deletion_tombstone (
    tombstone_id UUID NOT NULL,
    site_id TEXT NOT NULL,
    content_type TEXT NOT NULL,
    content_id TEXT NOT NULL,
    deleted_at TIMESTAMPTZ NOT NULL,
    reason TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (tombstone_id),
    UNIQUE (site_id, content_type, content_id)
);

GRANT USAGE ON SCHEMA observability TO observability_app;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON observability.deletion_tombstone
    TO observability_app;

GRANT USAGE ON SCHEMA observability TO audit_app;
GRANT SELECT, INSERT
    ON observability.deletion_tombstone
    TO audit_app;

ALTER TABLE observability.deletion_tombstone
    ENABLE ROW LEVEL SECURITY;
ALTER TABLE observability.deletion_tombstone
    FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS tombstone_isolation
    ON observability.deletion_tombstone;
CREATE POLICY tombstone_isolation
    ON observability.deletion_tombstone
    FOR ALL TO observability_app
    USING (site_id = current_setting('app.site_id',
        true));
DROP POLICY IF EXISTS tombstone_audit_read
    ON observability.deletion_tombstone;
CREATE POLICY tombstone_audit_read
    ON observability.deletion_tombstone
    FOR SELECT TO audit_app
    USING (site_id = current_setting('app.site_id',
        true));
DROP POLICY IF EXISTS tombstone_audit_write
    ON observability.deletion_tombstone;
CREATE POLICY tombstone_audit_write
    ON observability.deletion_tombstone
    FOR INSERT TO audit_app
    WITH CHECK (site_id = current_setting(
        'app.site_id', true));

REVOKE ALL ON observability.deletion_tombstone
    FROM PUBLIC;
