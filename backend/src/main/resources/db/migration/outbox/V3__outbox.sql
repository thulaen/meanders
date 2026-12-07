-- REQ: REQ-32-001
-- REQ: REQ-25-007
--
-- B1-09 V3 outbox: relay tables polled with
-- FOR UPDATE SKIP LOCKED (relay lands in B1-10).
-- Row isolation is by site_id; both relay roles touch
-- both tables during handoff.
-- fillfactor = 80 leaves headroom for HOT updates of the
-- publication state columns. Third of the V1..V5 chain.

CREATE SCHEMA IF NOT EXISTS outbox;

CREATE TABLE IF NOT EXISTS outbox.event_publication_app (
    event_id UUID NOT NULL,
    site_id TEXT NOT NULL,
    aggregate_id TEXT NOT NULL,
    event_type TEXT NOT NULL,
    schema_version INTEGER NOT NULL,
    payload JSONB NOT NULL,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    published_at TIMESTAMPTZ,
    PRIMARY KEY (event_id)
) WITH (fillfactor = 80);

CREATE TABLE IF NOT EXISTS outbox.event_publication_worker (
    event_id UUID NOT NULL,
    site_id TEXT NOT NULL,
    aggregate_id TEXT NOT NULL,
    event_type TEXT NOT NULL,
    schema_version INTEGER NOT NULL,
    payload JSONB NOT NULL,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    published_at TIMESTAMPTZ,
    PRIMARY KEY (event_id)
) WITH (fillfactor = 80);

GRANT USAGE ON SCHEMA outbox TO outbox_app;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON ALL TABLES IN SCHEMA outbox TO outbox_app;

GRANT USAGE ON SCHEMA outbox TO outbox_worker;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON ALL TABLES IN SCHEMA outbox TO outbox_worker;

ALTER TABLE outbox.event_publication_app
    ENABLE ROW LEVEL SECURITY;
ALTER TABLE outbox.event_publication_app
    FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS outbox_app_isolation
    ON outbox.event_publication_app;
CREATE POLICY outbox_app_isolation
    ON outbox.event_publication_app
    FOR ALL TO outbox_app
    USING (site_id = current_setting('app.site_id', true));

ALTER TABLE outbox.event_publication_worker
    ENABLE ROW LEVEL SECURITY;
ALTER TABLE outbox.event_publication_worker
    FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS outbox_worker_isolation
    ON outbox.event_publication_worker;
CREATE POLICY outbox_worker_isolation
    ON outbox.event_publication_worker
    FOR ALL TO outbox_worker
    USING (site_id = current_setting('app.site_id', true));

REVOKE ALL ON SCHEMA outbox FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA outbox FROM PUBLIC;
