-- REQ: REQ-32-001
-- REQ: REQ-25-007
-- REQ: REQ-04-069
--
-- B1-09 V1 settings: schema, shared roles, app_settings table,
-- grants, site_id RLS. First of the V1..V5 per-module chain
-- (one version per Flyway location, REQ-32-001 expand only:
-- no DROP COLUMN/TABLE in the baseline release).
--
-- PostgreSQL is initialized with data_checksums = on (Gap 152)
-- and superuser_reserved_connections = 2 inside the
-- 30-connection budget. Idempotent: IF NOT EXISTS guards keep
-- Flyway repairs and N-1 rollback validation clean.

CREATE SCHEMA IF NOT EXISTS settings;

-- Roles (one per module schema; created once here in V1,
-- app switches with SET LOCAL ROLE; idempotent DO blocks).
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles
            WHERE rolname = 'settings_app') THEN
        CREATE ROLE settings_app WITH LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles
            WHERE rolname = 'observability_app') THEN
        CREATE ROLE observability_app WITH LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles
            WHERE rolname = 'audit_app') THEN
        CREATE ROLE audit_app WITH LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles
            WHERE rolname = 'outbox_app') THEN
        CREATE ROLE outbox_app WITH LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles
            WHERE rolname = 'outbox_worker') THEN
        CREATE ROLE outbox_worker WITH LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles
            WHERE rolname = 'jobs_app') THEN
        CREATE ROLE jobs_app WITH LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles
            WHERE rolname = 'operations_app') THEN
        CREATE ROLE operations_app WITH LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles
            WHERE rolname = 'aot_training') THEN
        CREATE ROLE aot_training WITH LOGIN;
    END IF;
END
$$;

-- settings: versioned per-site setting rows (B1-08 store).
CREATE TABLE IF NOT EXISTS settings.app_settings (
    site_id TEXT NOT NULL,
    setting_key TEXT NOT NULL,
    setting_value JSONB NOT NULL,
    version BIGINT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (site_id, setting_key)
);

GRANT USAGE ON SCHEMA settings TO settings_app;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON ALL TABLES IN SCHEMA settings TO settings_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA settings
    TO settings_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA settings
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES
    TO settings_app;

ALTER TABLE settings.app_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE settings.app_settings FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS settings_isolation
    ON settings.app_settings;
CREATE POLICY settings_isolation ON settings.app_settings
    FOR ALL TO settings_app
    USING (site_id = current_setting('app.site_id', true));

REVOKE ALL ON SCHEMA settings FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA settings FROM PUBLIC;
