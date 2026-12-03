# Runbooks

Status: Approved by the owner on 2026-12-03 (ADR-0023, ADR-0075, ADR-0088)
Part: 31 of the Meanders specification
Related: [part 4](04-infrastructure.md), [part 10](10-xenforo-add-on.md),
[part 13](13-security-and-privacy.md),
[part 14](14-reliability-and-operations.md),
[part 22](22-operations-and-reliability.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 27](27-configuration-registry.md), [part 28](28-failure-analysis.md),
[part 30](30-observability-contract.md), [part 32](32-evolution-strategy.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0019](../adr/0019-license-and-site-privacy.md),
[ADR-0023](../adr/0023-docker-compose-deployment.md),
[ADR-0034](../adr/0034-dell-cap-observability-and-backup-host-role.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0075](../adr/0075-single-compose-project-and-queue-scope-rules.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md)

## Purpose

This part owns the eleven operational runbooks for running, recovering, and
moving the single Docker Compose project (ADR-0023, ADR-0075): start, stop,
update with rollback, restore from backup, restore drill, disk full, OOM,
window stuck, dead-letter handling, key rotation, and moving the Compose stack
to another PC. Memory limits live in part 34, probes and alerts live in
part 30, and evolution rules live in part 32.

## Runbook rules

* Every runbook starts with a precondition check and ends with an explicit
  verification step using the readiness probes of part 30.
* No runbook edits the live ledger or runs the SEO autopilot.
* Every operator action that mutates state (rollback, dead-letter replay, key
  rotation, window recovery) records an audit entry in `audit_log` (part 30).
* All paths use `{DATA_ROOT}` and `{BACKUP_HOST}` placeholders (ADR-0019); real
  values live only in the local environment file outside the repository.

## 1. Start the stack

1. **Preconditions:** Confirm `{DATA_ROOT}` is mounted with at least `storage.free_warn_pct` (part 4)
   free space, the environment file is readable (mode `0600`), and the parent
   cgroup limit matches `resources.cap_gb` (part 34).
2. **Start:** Run `docker compose up -d` from the Compose project directory.
3. **Verify:** Wait for all 14 services in day state to pass their readiness
   probes (part 30) and confirm `meanders.degradation.level == 0`.

## 2. Stop the stack

1. **Drain:** Trigger graceful drain on `worker` so running lease jobs
   checkpoint within `lifecycle.shutdown_timeout_seconds` (part 25, part 26)
   and no new leases are claimed.
2. **Stop:** Run `docker compose down` (never `docker compose down -v`, which
   would destroy volumes).
3. **Verify:** Confirm zero running containers in the Compose project and no
   orphaned lock files in `{DATA_ROOT}`.

## 3. Update with rollback

1. **Pre-update backup:** Trigger an on-demand pgBackRest incremental backup to
   `{BACKUP_HOST}` and confirm `DONE` state (part 26). Record the current
   pinned image digests.
2. **Apply update:** Pull the new signed images (part 16), run
   `docker compose up -d --remove-orphans`, and verify expand-only Flyway
   migrations succeed (part 32).
3. **Verify:** Confirm all 14 readiness probes turn green within 3 minutes and
   run the smoke check (health endpoint + read-only query).
4. **Rollback (if verification fails):** Restore the previous pinned image
   digests in the Compose override, run `docker compose up -d`, and confirm
   readiness green. Because migrations follow expand/contract and Flyway
   configures `ignoreMigrationPatterns("*:future")` (part 32, ADR-0077), the
   previous application version passes startup validation and runs safely
   against the expanded schema. If an OpenSearch alias swapped during the
   update, replay deletion tombstones before swapping back (part 32).

## 4. Restore from backup

1. **Stop writers:** Run Runbook 2 (Stop the stack) so no process writes to
   PostgreSQL or OpenSearch.
2. **Restore PostgreSQL:** Run `pgbackrest --stanza=meanders restore` from
   `{BACKUP_HOST}` (or target point-in-time recovery timestamp) into
   `{DATA_ROOT}/postgres`.
3. **Start and reconcile:** Start `postgres` first and verify `SELECT 1` and
   checksums. If restoring onto a replacement drive or new host (including
   dead-source-PC recovery for Runbook 11), run the one-shot audited
   `operations` drive-rebind command (Runbook 11 step 4) before starting
   writer services. Then start the remaining services (`docker compose up -d`).
4. **Reindex check:** Run post-restore verification (part 28). If PostgreSQL
   watermarks are ahead of OpenSearch, keep search in degraded banner mode and
   trigger a full reindex into a new versioned index behind the alias (part 32).
5. **Verify:** Confirm all readiness probes green, zero orphaned leases, and
   record the restore in `audit_log`.

## 5. Restore drill (Tier 4 quarterly)

1. **Provision scratch target:** Run on a scratch directory or scratch machine
   with no access to `{FORUM_ROOT}` or live credentials.
2. **Execute restore:** Run Runbook 4 against the latest verified backup from
   `{BACKUP_HOST}` using anonymized or read-only verification settings.
3. **Verify:** Measure elapsed time against the RTO target (part 14), run
   integrity queries (`COUNT`, latest watermark, `audit_log` continuity), and
   confirm RPO matches the last WAL archive.
4. **Record:** Save the drill report to Aegis (part 23) and tear down the
   scratch containers so memory returns to the day state (part 34).

## 6. Disk full (`DiskSpaceWarning` / `DiskSpaceCritical`)

1. **Assess:** Run `df -h {DATA_ROOT}` and `du -sh {DATA_ROOT}/*` to identify
   the largest consumer (Docker build cache, old Testcontainers images, JFR
   dumps, OpenSearch logs, or WAL archive backlog).
2. **Reclaim safely:**
   * Prune unused Docker images older than 7 days (`docker image prune`,
     ADR-0011).
   * Confirm pgBackRest WAL archiving to `{BACKUP_HOST}` is succeeding so
     PostgreSQL can recycle WAL segments.
   * Verify log and metric retention janitors (`logs.retention_days`,
     `metrics.retention_days`) are running.
3. **Recover:** If PostgreSQL entered `StorageError.DiskFull` (part 28),
   restart `app` and `worker` after free space exceeds `storage.free_warn_pct` (part 4) and run
   startup reconciliation (part 14).
4. **Verify:** Confirm `DiskSpaceWarning` and `DiskSpaceCritical` alerts clear.

## 7. Out of memory (OOM)

1. **Identify:** Inspect `docker inspect` (`OOMKilled: true`) and the cgroup
   memory metric `meanders.cgroup.memory.non_reclaimable_bytes` (part 30).
2. **Capture evidence:** Collect the latest JFR dump (part 30) and heap/GC
   summary from `{DATA_ROOT}` before clearing state; open an Aegis P1 issue.
3. **Verify isolation:** Confirm only the offending container restarted under
   `-XX:+ExitOnOutOfMemoryError` and `oom_score_adj` (part 34) and that
   `postgres` and `app` remained healthy.
4. **Remediate:** Do not raise a container limit ad hoc. If a job exceeded its
   budget, requeue it for the heavy window or split it; if a service limit is
   too small, update part 34 and its arithmetic proof first (ADR-0076).

## 8. Window transition stuck (`WindowTransitionStuck`)

1. **Inspect:** Query the single window transition state row (part 26) and
   `docker ps` to see which step (`DRAINING`, `ENTERING`, or `LEAVING`) stalled, or whether the row is `FAILED`.
2. **Unstick:**
   * If stuck in `DRAINING`: check which lease job failed to checkpoint, revoke
     its fencing token, and requeue it (part 26).
   * If stuck in `ENTERING` or `LEAVING`: verify `grafana`, `prometheus`, and
     `aegis` container states match the target state, restart `worker` with the
     matching day or heavy override, and let the scheduler resume from the
     first incomplete step (part 34).
   * If `FAILED`: read the incident, fix the failed step, and trigger
     `FAILED -> LEAVING -> IDLE` recovery via an owner action in the dashboard
     (part 26), which reconciles container states (`worker` in day override and
     `aegis`, `prometheus`, `grafana` running per part 34) before returning to
     `IDLE`, then request the transition again.
3. **Verify:** Confirm transition reaches `ACTIVE` or `IDLE` and parent cgroup
   memory stays within `resources.cap_gb` (part 34).

## 9. Dead-letter handling (`DeadLetterNonZero`)

1. **Inspect:** List dead-letter items in the dashboard or via MCP read tool,
   reviewing the redacted payload, `event_code`, and `error_type` (part 28).
2. **Fix root cause:** Resolve the underlying bug, schema mismatch, or
   credential issue before replaying.
3. **Replay or discard:** Invoke the authorized MCP dead-letter replay tool
   with a mandatory operator reason (part 25, part 26). Never edit the outbox
   table manually in SQL.
4. **Verify:** Confirm the item processes once (idempotent by `DerivationKey`),
   `audit_log` records the replay, and `DeadLetterNonZero` clears.

## 10. Key rotation (`AuthFailureBurst` or scheduled)

1. **Generate new secret:** Rotate the target credential (XenForo API key,
   add-on Ed25519 signing key pair per part 10 and ADR-0088, Google OAuth
   token, or Bing API key) at the provider or add-on ACP.
2. **Update encrypted settings:** Write the new credential (or Ed25519 private
   signing key; the add-on holds only the current and previous public
   verification keys during rotation, part 10) to the encrypted settings store /
   environment file outside the repository (ADR-0019).
3. **Reload or restart:** For dynamic credentials, trigger reload via the
   `settings` module; for environment-injected secrets, recreate only the
   affected container (`docker compose up -d <service>`).
4. **Verify:** Run the integration health check, confirm `AuthFailureBurst`
   clears, remove the retired previous Ed25519 public key from the add-on once
   in-flight batches drain, and record the rotation in `audit_log`.

## 11. Move the Compose stack to another PC (ADR-0075)

1. **Preconditions on target PC:** Docker Engine with Compose v2 installed,
   cgroup v2 enabled with parent cap configured to `resources.cap_gb` (part 34),
   and free disk space at least 1.5x the current `{DATA_ROOT}` size.
2. **Stop source cleanly:** Run Runbook 2 (Stop the stack) on the source PC so
   PostgreSQL, OpenSearch, and Kafka flush cleanly to disk.
3. **Copy data and config:**
   * Copy `{DATA_ROOT}` intact to the target PC (for example `rsync -aHAX`
     preserving permissions and ownership) and verify file checksums.
   * Copy the single Compose file, override files, and the environment file
     (mode `0600`) to the target PC.
4. **Re-bind target filesystem UUID (part 4 drive identity):**
   * Start `postgres` alone (`docker compose up -d postgres`) and confirm
     `SELECT 1`.
   * Run the one-shot audited `operations` drive-rebind CLI invocation
     (`docker compose run --rm --no-deps app ...`), which updates the target
     PC's `{DATA_ROOT}` filesystem UUID via `storage.api` and logs the re-bind
     via `observability.api` in `audit_log` (preventing part 4's drive-UUID
     write lockout on startup).
5. **Start remaining services on target PC:** Run `docker compose up -d` on the
   target PC.
6. **Verify:**
   * Confirm all 14 services pass their readiness probes (part 30) and the
     `storage` drive-UUID check is green.
   * Confirm PostgreSQL row counts, latest sync watermark, and OpenSearch
     alias match the pre-move snapshot.
   * Confirm `{BACKUP_HOST}` SSH connectivity and run one verification backup.
   * Only after verification passes, retire or archive the source PC copy.

## Test cases

1. Execute Runbook 1 (Start) and Runbook 2 (Stop) against the Compose stack;
   expect all 14 readiness probes green on start and clean drain within
   `lifecycle.shutdown_timeout_seconds` on stop (REQ-31-001).
2. Execute Runbook 3 (Update with rollback) with an intentionally failing
   smoke check on the new image; expect rollback to previous digest and green
   readiness with zero data loss (REQ-31-002).
3. Execute Runbook 4 and Runbook 5 (Restore and drill) on a scratch target;
   expect verified PostgreSQL recovery, watermark check, and RTO/RPO report
   (REQ-31-003).
4. Simulate `DiskSpaceCritical` and OOM (`SIGKILL`/tight `-Xmx`) and follow
   Runbooks 6 and 7; expect clean recovery without raising limits ad hoc
   (REQ-31-004).
5. Stall a window transition in `DRAINING` and inject one dead-letter event;
   follow Runbooks 8 and 9 and expect clean resume and audited replay
   (REQ-31-005).
6. Rotate a WireMock API key using Runbook 10; expect `AuthFailureBurst` to
   clear and `audit_log` to record the rotation (REQ-31-006).
7. Execute Runbook 11 (Compose move) by stopping the stack, copying
   `{DATA_ROOT}` and the environment file to a second directory/host with a new
   filesystem UUID, verifying that starting writers before UUID re-bind fails
   closed per part 4, then running step 4 (`postgres` + one-shot `operations`
   drive-rebind CLI) followed by `docker compose up -d`; expect all 14 probes
   green, `storage` drive-UUID check green, and identical watermarks
   (REQ-31-007).

## Edge cases

* Source PC dies before Runbook 2 can run during a move: follow Runbook 4
  (Restore from `{BACKUP_HOST}`) on the target PC — including its step 3
  new-host drive-UUID re-bind — instead of copying a dirty `{DATA_ROOT}`.
* Writer services start on a moved or replacement drive before running the
  Runbook 11 step 4 drive-UUID re-bind: part 4's drive-identity check fails
  closed, blocks writes, and raises a critical incident until re-bound.
* `docker compose down -v` is typed by mistake: Compose files mark persistent
  volumes `external: true` or bind-mounted under `{DATA_ROOT}` so `-v` cannot
  delete production data.
* Key rotation happens while a suggestion batch is in flight: the add-on
  channel holds both current and previous Ed25519 public verification keys
  during the grace window (part 10), or fails closed and resends with a fresh
  nonce after the new public key is installed.

## Module contract

Owned by the `operations` module (`org.meanders.operations`), which exposes
drain, backup, dead-letter replay, and window-recovery endpoints to the
dashboard and MCP toolkit, plus the one-shot drive-rebind CLI mode used in
Runbooks 4 and 11.

## Open questions

None. All memory limits cite part 34, probes and alerts cite part 30, and
evolution rules cite part 32.
