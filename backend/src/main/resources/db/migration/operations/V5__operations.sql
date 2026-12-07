-- REQ: REQ-32-001
-- REQ: REQ-25-007
--
-- B1-09 V5 operations: weekend stage and backup run
-- lifecycles. Grants plus site_id RLS; aot_training
-- keeps read-only access. Last of the V1..V5 chain.

CREATE SCHEMA IF NOT EXISTS operations;

CREATE TABLE IF NOT EXISTS operations.backup_run (
    run_id TEXT NOT NULL,
    site_id TEXT NOT NULL,
    state TEXT NOT NULL,
    started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    finished_at TIMESTAMPTZ,
    PRIMARY KEY (run_id)
);

GRANT USAGE ON SCHEMA operations TO operations_app;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON ALL TABLES IN SCHEMA operations TO operations_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA operations
    TO operations_app;

GRANT USAGE ON SCHEMA operations TO aot_training;
GRANT SELECT ON ALL TABLES IN SCHEMA operations
    TO aot_training;

ALTER TABLE operations.backup_run ENABLE ROW LEVEL SECURITY;
ALTER TABLE operations.backup_run FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS backup_run_isolation
    ON operations.backup_run;
CREATE POLICY backup_run_isolation ON operations.backup_run
    FOR ALL TO operations_app
    USING (site_id = current_setting('app.site_id', true));

-- Read-only per-site view for offline-cache training reads.
DROP POLICY IF EXISTS backup_run_aot_read
    ON operations.backup_run;
CREATE POLICY backup_run_aot_read ON operations.backup_run
    FOR SELECT TO aot_training
    USING (site_id = current_setting('app.site_id', true));

REVOKE ALL ON SCHEMA operations FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA operations FROM PUBLIC;
