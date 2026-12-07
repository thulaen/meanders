-- REQ: REQ-32-001
-- REQ: REQ-25-007
--
-- B1-09 V4 jobs: fenced lease rows claimed by worker
-- heartbeats (lifecycle lands in B1-12). Grants plus
-- site_id RLS. Fourth of the V1..V5 chain.

CREATE SCHEMA IF NOT EXISTS jobs;

CREATE TABLE IF NOT EXISTS jobs.lease_job (
    lease_id TEXT NOT NULL,
    site_id TEXT NOT NULL,
    state TEXT NOT NULL,
    fencing_token BIGINT NOT NULL DEFAULT 0,
    lease_owner TEXT,
    expires_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (lease_id)
);

GRANT USAGE ON SCHEMA jobs TO jobs_app;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON ALL TABLES IN SCHEMA jobs TO jobs_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA jobs
    TO jobs_app;

ALTER TABLE jobs.lease_job ENABLE ROW LEVEL SECURITY;
ALTER TABLE jobs.lease_job FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS lease_isolation ON jobs.lease_job;
CREATE POLICY lease_isolation ON jobs.lease_job
    FOR ALL TO jobs_app
    USING (site_id = current_setting('app.site_id', true));

REVOKE ALL ON SCHEMA jobs FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA jobs FROM PUBLIC;
