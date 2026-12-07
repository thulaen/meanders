-- REQ: REQ-32-001
-- REQ: REQ-25-007
-- REQ: REQ-32-013
--
-- B1-09 V2 observability: incidents plus append-only
-- audit_log partitioned monthly by RANGE (REQ-32-013),
-- grants, site_id RLS. Second of the V1..V5 chain.
-- Host-level rows use the reserved sentinel site_id = 'SYSTEM'.

CREATE SCHEMA IF NOT EXISTS observability;

CREATE TABLE IF NOT EXISTS observability.incident (
    incident_id TEXT NOT NULL,
    site_id TEXT NOT NULL,
    event_code TEXT NOT NULL,
    summary TEXT NOT NULL,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (incident_id)
);

CREATE TABLE IF NOT EXISTS observability.audit_log (
    audit_id BIGSERIAL NOT NULL,
    site_id TEXT NOT NULL,
    occurred_at TIMESTAMPTZ NOT NULL,
    actor TEXT NOT NULL,
    action TEXT NOT NULL,
    detail JSONB NOT NULL DEFAULT '{}',
    PRIMARY KEY (audit_id, occurred_at)
) PARTITION BY RANGE (occurred_at);

CREATE TABLE IF NOT EXISTS observability.audit_log_default
    PARTITION OF observability.audit_log DEFAULT;

-- Monthly template partition; later months arrive via expand
-- migrations pre-created ahead of the retention window.
CREATE TABLE IF NOT EXISTS observability.audit_log_2026_12
    PARTITION OF observability.audit_log
    FOR VALUES FROM ('2026-12-01') TO ('2027-01-01');

GRANT USAGE ON SCHEMA observability TO observability_app;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON ALL TABLES IN SCHEMA observability TO observability_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA observability
    TO observability_app;

GRANT USAGE ON SCHEMA observability TO audit_app;
GRANT SELECT, INSERT ON ALL TABLES IN SCHEMA observability
    TO audit_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA observability
    TO audit_app;

ALTER TABLE observability.incident ENABLE ROW LEVEL SECURITY;
ALTER TABLE observability.incident FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS incident_isolation
    ON observability.incident;
CREATE POLICY incident_isolation ON observability.incident
    FOR ALL TO observability_app
    USING (site_id = current_setting('app.site_id', true));

ALTER TABLE observability.audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE observability.audit_log FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS audit_isolation
    ON observability.audit_log;
CREATE POLICY audit_isolation ON observability.audit_log
    FOR ALL TO audit_app
    USING (site_id = current_setting('app.site_id', true));

REVOKE ALL ON SCHEMA observability FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA observability FROM PUBLIC;
