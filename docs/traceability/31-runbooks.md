# Traceability: part 31, Runbooks

Status: Approved with its part (ADR-0023, ADR-0075) (format: [README](README.md))
Part: [31](../spec/31-runbooks.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-31-001 | Start and stop runbooks verify preconditions, drain worker leases within `lifecycle.shutdown_timeout_seconds` (part 25), and confirm all 14 readiness probes (part 30). | 1. Start the stack | Test case 1. | `docker compose down -v` invoked by mistake, expect bind-mounted `{DATA_ROOT}` data to remain intact. | none yet |
| REQ-31-002 | Update with rollback runbook takes a pre-update backup, deploys signed images with expand-only migrations, runs smoke checks, and rolls back to previous pinned digests on failure. | 3. Update with rollback | Test case 2. | Smoke check fails after expand migration, expect previous image digest to start cleanly against expanded schema. | none yet |
| REQ-31-003 | Restore from backup and quarterly Tier 4 restore drill runbooks restore PostgreSQL from `{BACKUP_HOST}`, reconcile OpenSearch watermarks, measure RTO/RPO, and record results in Aegis. | 4. Restore from backup | Test case 3. | PostgreSQL watermark is ahead of OpenSearch after restore, expect degraded banner and full reindex behind alias. | none yet |
| REQ-31-004 | Disk full and OOM runbooks reclaim space safely, capture JFR evidence, verify container isolation, and forbid ad hoc limit increases outside part 34. | 6. Disk full (`DiskSpaceWarning` / `DiskSpaceCritical`) | Test case 4. | Service hits OOM under load, expect only offending container to restart and Aegis P1 issue opened. | none yet |
| REQ-31-005 | Window stuck and dead-letter runbooks recover stalled transitions by revoking hung leases and replay dead letters only through the audited MCP tool after fixing root cause. | 8. Window transition stuck (`WindowTransitionStuck`) | Test case 5. | Operator attempts manual SQL edit of outbox, expect runbook and role permissions to forbid it. | none yet |
| REQ-31-006 | Key rotation runbook updates encrypted settings outside the repository (ADR-0019), reloads or recreates only the affected service, verifies health, and writes an `audit_log` entry. | 10. Key rotation (`AuthFailureBurst` or scheduled) | Test case 6. | Key rotates while suggestion batch is in flight, expect fail-closed and resend with fresh nonce after sync. | none yet |
| REQ-31-007 | The Compose move procedure stops the source cleanly, copies `{DATA_ROOT}` and the environment file to the target PC, starts with `docker compose up -d`, and verifies all 14 probes, watermarks, and backup connectivity (ADR-0075). | 11. Move the Compose stack to another PC (ADR-0075) | Test case 7. | Source PC dies before clean stop, expect fallback to Runbook 4 restore from `{BACKUP_HOST}` on target PC. | none yet |
