-- REQ: REQ-32-001
-- REQ: REQ-26-017
--
-- B1-12 V5 lease fillfactor: hot lease rows get
-- fillfactor = 80 headroom for HOT updates of the
-- fencing token and lease owner columns (matching
-- outbox tables). Expand-only storage parameter
-- change: no schema or data rewrite, N-1 code keeps
-- running (REQ-32-001 expand/contract). Per-table
-- autovacuum tuning stays with the B1-19
-- measurement harness, which proves the settings
-- against real load first.

ALTER TABLE IF EXISTS jobs.lease_job
    SET (fillfactor = 80);
