-- REQ: REQ-32-001
-- REQ: REQ-25-009
--
-- B1-10 V6 attempts: relay retry counter consumed by the
-- SKIP LOCKED poller (recordAttemptSql) and the resubmit
-- policy (exhausted attempts stay unpublished for MCP-only
-- resubmit). Expand-only additive change: NOT NULL with a
-- DEFAULT keeps pre-existing rows relayable and N-1 code
-- running (REQ-32-001 expand/contract).

ALTER TABLE IF EXISTS outbox.event_publication_app
    ADD COLUMN IF NOT EXISTS attempts INTEGER NOT NULL
    DEFAULT 0;
ALTER TABLE IF EXISTS outbox.event_publication_worker
    ADD COLUMN IF NOT EXISTS attempts INTEGER NOT NULL
    DEFAULT 0;
