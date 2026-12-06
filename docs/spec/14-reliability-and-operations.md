# Reliability and operations

Status: Approved by the owner on 2026-12-03 (ADR-0044, ADR-0055, ADR-0087, ADR-0093, ADR-0096; amended by ADR-0101 on 2026-12-05)
Part: 14 of the Meanders specification
Related: [part 4](04-infrastructure.md), [part 12](12-dashboard-and-design-system.md),
[part 13](13-security-and-privacy.md),
[part 15](15-quality-gates.md), [part 16](16-release.md),
[part 23](23-aegis-and-quality-loop.md),
[part 22](22-operations-and-reliability.md),
[ADR-0008](../adr/0008-mcp-remote-bridge.md),
[ADR-0009](../adr/0009-opensearch-only-for-vectors.md),
[ADR-0016](../adr/0016-part-17-process-decisions.md),
[ADR-0011](../adr/0011-testcontainers-and-seven-day-pruning.md),
[ADR-0013](../adr/0013-drive-layout-and-external-backups.md),
[ADR-0023](../adr/0023-docker-compose-deployment.md),
[ADR-0101](../adr/0101-local-dell-only-backup-mode.md),
[handoff brief](../handoff-brief.md)

## Context

One owner depends on Meanders running on one machine. The system must survive
restarts, full disks, a failing dependency, bad updates and a lost drive, and it
must tell the owner honestly what is wrong. This part covers backups and
recovery, objectives, observability inside the memory budget, incidents, fault
injection and capacity. It covers gaps 37 to 39, 42, 50, 51, 52, 72 to 75, 87 and 88.

## Goals and non-goals

### Goals

1. Recovery objectives that are stated, measured and tested.
2. Observability that fits in the memory budget and answers real questions.
3. Incidents grouped so that one fault is one incident.
4. Evidence that the system stays consistent under faults.

### Non-goals

* High availability across machines. One host is the design, and recovery is by
  restore.
* Paging a person at night. The owner decides which notices matter.

## Design

### Objectives (gaps 72 and 73)

| Objective | Starting value | Notes |
|---|---|---|
| Recovery point (data loss at most) | 15 minutes for PostgreSQL, 24 hours for rebuildable projections | Write-ahead log archiving every few minutes |
| Recovery time (back to service) | 4 hours on the same hardware, 24 hours on new hardware | Measured in the drill |
| Dashboard availability | 99 percent a month | One owner, one host |
| Sync freshness | 95 percent of forum changes visible in under 15 minutes | Part 5 |
| Search latency | p95 under 1 second for hybrid search, p95 under 2 seconds per online technique | Part 6 |
| Dashboard page load | p95 under 2 seconds for list pages | Part 12 |
| Job success | 99 percent of scheduled runs finish within their window | |

These starting values are accepted (ADR-0029) and are settings. Each has an error budget that the
dashboard shows. When a budget is gone, new feature releases pause until
reliability work restores it, and the dashboard says so.

### Backups (gaps 50, 87)

* **PostgreSQL.** pgBackRest with a full backup weekly, differential daily and
  continuous write-ahead log archiving, encrypted, to the configured backup
  target: local `{DATA_ROOT}/backups/pgbackrest` on the Dell during initial
  deployment (`ADR-0101`), or the second machine `{BACKUP_HOST}` reached over
  SSH in `remote` mode (`ADR-0013`, `ADR-0034`), with the acceptance test of
  part 4. Point-in-time recovery is supported.
* **OpenSearch.** Snapshots to the target. Text and metadata can be rebuilt from
  PostgreSQL, but vectors cannot be rebuilt cheaply (ADR-0009), so vector
  snapshots run daily.
* **Settings and keys.** The encrypted settings file, the registry artifacts and
  the Compose files are backed up. The age key has an offline copy that the
  owner keeps.
* **Kafka.** Not a system of record. The outbox in PostgreSQL holds unsent
  events, and consumers are idempotent, so topics are rebuilt.
* **Temporal.** Its schema is in PostgreSQL and is backed up with it.
* **Backup container.** The `backup` container is a job that the scheduler
  admits (part 4). It is not always on and is not in the always-on total.
* **Test restores.** The weekly test restore is a scheduled job of its own, not
  a Tier 4 check. Weekly, the job restores the latest backup into a
  scratch database and checks row counts, RLS and a sample query. The monthly
  drill adds a full restore of OpenSearch vectors and a start of the stack on
  the scratch copy. A failed test restore is a high-severity incident. The Tier 4 backup gate
  (part 15 item 38) reads the weekly job's latest result and fails if it
  failed or is older than its interval plus slack, and Tier 4 runs the monthly
  drill itself.
* **Backup health.** Last success, size, age and test result are on the
  dashboard, with an alert when a backup is older than its interval plus slack.

### Recovery

All twelve operational runbooks live in the repository under
[part 31](31-runbooks.md) (`Runbooks 1–12`, covering startup/stop, update and
rollback, full restore and corrupt-index recovery, restore drill, disk full,
OOM and container crash, stuck heavy window, dead letters and expired/revoked
credentials, Ed25519/KEK key rotation, Compose PC move with drive-UUID re-bind,
and bulk URL migration plus annual cold-OS bootstrap; verified in Tier 4 per
ADR-0096 Gap 219). The restore-on-a-scratch-machine drill is a Tier 4 check
(ADR-0023).

### Observability within the budget (gap 51)

* **Metrics.** Micrometer with an OpenTelemetry pipeline. Metrics are stored in
  Prometheus with the retention setting `metrics.retention_days` and the size limit `metrics.retention_size_gb` (part 4), and the Grafana stack
  reads them there. OpenSearch holds no metrics. High-cardinality labels such as
  page ids, tokens and error text are forbidden.
* **Logs.** Structured JSON logs with `site_id`, trace id, module and a stable
  event code. Sensitive data is never logged. Logs go via `otel-collector` to
  dedicated `loki` (24/7, ADR-0093), bounded by `logs.retention_days` (default
  14 days) and `logs.retention_size_gb` (part 4). A log sampling rule limits
  noisy events.
* **Traces.** OpenTelemetry traces go via `otel-collector` to dedicated `tempo`
  (24/7, ADR-0093), bounded by `traces.retention_days` and
  `traces.retention_size_gb` (part 4), with a sampling rate setting
  (`traces.sampling_rate_pct`, default 10 percent, always on for errors and
  slow requests). The web SDK joins browser and server traces.
* **Profiling.** Java Flight Recorder with event streaming at under one percent
  overhead. A dump on demand attaches to an incident and exposes a redacted
  summary via MCP (part 30).
* **Slow queries & session timeouts (Gaps 88, 151, 250 / ADR-0097):**
  `pg_stat_statements` and `auto_explain` record slow queries, a Tier 2 check
  fails on N+1 patterns, and PostgreSQL enforces `postgres.statement_timeout_ms`
  (default 30000 ms) on application/worker query roles while explicitly
  exempting Flyway DDL (`CREATE INDEX CONCURRENTLY`, `VALIDATE CONSTRAINT`)
  and `pgBackRest` sessions, alongside `postgres.lock_timeout_ms` (default 5000
  ms), `postgres.idle_in_transaction_timeout_ms` (default 60000 ms), and XID
  wraparound-age alerts (part 30).
* **Disk share.** `loki`, `tempo`, and `prometheus` each hold their own bounded
  local storage under `{DATA_ROOT}` inside the retention caps of part 4, so
  OpenSearch holds only search and vector indexes (ADR-0093).
* **Grafana LGTM stack.** Grafana, Prometheus, `loki`, `tempo`, and
  `otel-collector` run on the Dell (part 4, ADR-0093). Metrics go to Prometheus,
  logs to `loki`, and traces to `tempo` with full Exemplar -> Trace -> Log
  cross-linking. Errors and slow spans are grouped by fingerprint and sent to
  Aegis (part 23, ADR-0034). No Python error tracker is used.
* **Dashboards and alerts.** Alerts are on symptoms (objectives and error
  budgets), not on every cause. Each alert says what it means and what to do.
  Alert fatigue is a tracked metric: alerts per week and the share that led to
  an action.

### Incidents (part 22 item 5)

Failures are grouped into incidents by a stable key built from the failing
component, the error class and the affected scope. One fault raises one
incident that counts occurrences, shows the first and last time, the affected
jobs and a suggested next step. An incident can be acknowledged, snoozed with a
time limit or resolved by a check that the cause is gone. Severity follows the
effect on objectives.

### Retry classes and dead letters (part 22 item 3)

Every outside call and job has a retry class: transient (back off and retry),
rate limited (wait for the limit), permanent (fail with a reason, no retry) and
poison (move to a dead letter after the limit). A dead-letter item is visible,
shows its payload with redaction and can be replayed after a fix. A retry
episode has a total time limit.

### Fault injection and consistency (gap 75)

* Resilience4j and test harnesses inject: slow and failing HTTP calls,
  PostgreSQL restarts, OpenSearch red status, Kafka pauses, a model container
  killed mid-call, a full disk, a clock jump and a worker lost mid-lease.
* The checks assert that the system stays consistent: no duplicate output, no
  lost event, no half-written file, correct state after recovery and honest
  status on the dashboard.
* A subset runs in Tier 3. The full set runs in Tier 4 on a scratch copy.

### Load and capacity (gaps 74 and part 22 item 8)

Gatling tests drive the application and the MCP endpoint with realistic mixes.
Capacity uses weighted work units with p50, p95 and p99 service times, and the
dashboard shows an honest drain estimate, or "No finite drain estimate at
current capacity" with the limiting resource. A load test at twice the expected
load must stay within the memory cap (`resources.cap_gb`, part 34, REQ-34-001).

### Test data (gap 52)

Tests use two complementary fixtures: (1) a committed, clean-room **synthetic
bootstrap corpus generator** (multi-page BBCode threads, nested/custom markup,
stack-trace logs, non-English snippets, and synthetic GSC/GA4/owner-decision
histories with zero real forum data, Gap 260 / ADR-0097) powering Stages B1 to
B4 and public Tier 3 CI before live forum connection; and (2) an anonymized copy
of the forum database for the local test forum (part 10) plus scheduled refresh
and staleness checks in Tier 4. Anonymization removes personal data and real
names, and it is verified by a test that scans the output for the blocklist
(part 13).

### Host care

The Dell is always on and runs heavy suites, so the host has its own checks:

* **Disk wear (Gap 164 / #68).** SMART health, NVMe/SATA Total Bytes Written
  (TBW) write-wear budget, and write endurance of both SSDs are monitored
  alongside part 4's `noatime` and `fstrim.timer`, and every heavy run reports
  its write volume. A health or endurance alert becomes an Aegis issue.
* **Patching.** Operating system and Docker updates run in a window that the
  owner sets, never during the weekend run (the weekend full run of part 23, which starts
  on Saturday night, ADR-0034, start time in part 23), with a reboot plan and a health
  check afterward.
* **Time and certificates.** Time sync is checked, and certificate expiry raises
  an alert before it happens.
* **Power & automated UPS shutdown (Gap 162 / #66):** A power plan and BIOS
  power-return rule are recorded. A UPS daemon (`nut` or `apcupsd`) wired to
  Runbook 2 executes a clean `worker` drain and `docker compose down` on low
  battery before battery exhaustion can abruptly cut PostgreSQL or OpenSearch.
* **CPU thermal & throttle monitoring (Gap 169 / #73):** Linux `hwmon` CPU
  package temperatures and thermal throttle counters feed `operations` alerts
  whenever temperature exceeds `host.cpu.temp_warn_c` (default 85 C) during
  multi-hour heavy AI or NLP runs.
* **Post-restore OpenSearch delta catch-up & Dell <-> `{FORUM_ROOT}`
  reconciliation (Gaps 160, 173 / #64, #77):** Before `app` reports ready after
  a restore (Runbook 4), startup reconciliation automatically re-indexes the up
  to 24-hour delta between PostgreSQL PITR and the daily OpenSearch vector
  snapshot (pruning orphaned vectors from rolled-back transactions), replays
  privacy deletion tombstones across PostgreSQL, OpenSearch, and Parquet
  (Gap 178 / #82), and runs the `bridge <-> add-on` placed-link reconciliation
  handshake against live `{FORUM_ROOT}` to resolve any post-restore split-brain.
* **Second machine & dead-man's switch (Gap 220 / #124, ADR-0101):** When
  `{BACKUP_HOST}` is attached (`remote` mode), it holds append-only backups,
  mirrored offline container image tarballs and Sigstore trust roots (Gap 177 /
  #81), the cold tier, and a git mirror, and its free space, SSH reachability,
  and last backup age are monitored. In initial Dell-only `local` mode
  (`ADR-0101`), pinned offline image tarballs and Sigstore trust roots live
  locally under `{DATA_ROOT}/offline-cache/{images,sigstore-tuf,manifests}`,
  and the add-on ACP banner (plus `{BACKUP_HOST}` once attached) provides an
  external private dead-man's switch if the Dell goes silent for over 24 hours.

### Red trunk notice (ADR-0016)

When the tier 3 run turns `main` red, the dashboard shows a banner on the
health page, sends a browser notification and, if configured, an email. The
state comes from the latest check run, read through the `gh` CLI by a small
scheduled job on the Dell. The notice names the failing check and the
commit, and clears when `main` is green again. No other work lands while it is
red (part 17).

### Updates and rollback (gap 37, 39)

Part 4 specifies the update procedure. This part adds the checks: the update
drill in Tier 4 on a scratch copy, with a deliberately failing new version to
prove automatic rollback, and a check that migrations are expand-then-contract.

### Telemetry path (gap 42)

Part 13 (Privacy) states the rule that telemetry stays on the home network.
This part implements it: all telemetry goes to the local collector, then to
Prometheus for metrics, `loki` for logs, and `tempo` for traces (ADR-0093). Version checks and advisory feeds are outbound pulls of public data that
carry no identifying content.

### Windows MCP bridge signing (gap 38)

If a dedicated bridge is built later, it follows part 16 for signing. The
`mcp-remote` bridge is verified by its published checksum and pinned (ADR-0008).

### Reliability engineering upgrade (ADR-0044)

* **Universal checkpoint contract:** Eligible long-running jobs persist a
  schema-versioned checkpoint in PostgreSQL (`execution_id`, `attempt`,
  `schema_version`, `last_completed_unit`, `source_revision`, `watermark`,
  `pipeline_version`, `model_version`, `settings_version`, durable
  `input_ref`/`output_ref`, and `checksum`). Checkpoints commit atomically with
  or strictly after the durable output commit and never store large payloads in
  Temporal history. Retention is `checkpoint.retention_days` (default 30 days) or the latest 3 successful
  runs per job (`checkpoint.retention_min_runs`), whichever retains more.
* **Pause, resume, and hysteresis:** Jobs distinguish `PAUSING` (requested) from
  `PAUSED` (confirmed at a safe stopping boundary). Automatic resumption after
  transient outages, memory pressure, or worker loss waits for the 10-minute
  hysteresis window (`checkpoint.hysteresis_minutes`, fixed); incompatible version upgrades or corrupted checkpoints
  require operator intervention.
* **Startup recovery and reconciliation:** Startup and periodic reconciliation
  scan for expired leases, partial writes, pending events, interrupted
  OpenSearch bulk updates, and corrupted checkpoints, emitting a structured
  recovery report and running post-recovery validation.
* **Controlled step execution:** Operators can run eligible workflows in
  single-step or bounded-batch mode from the dashboard or MCP, inspecting
  checkpoint state between steps.
* **Graceful shutdown, drills, alerts, and Aegis cache:** Core Compose services
  use `stop_grace_period: 45s`; full crash-and-recovery drills run quarterly in
  Tier 4. `SNOOZED` alerts are distinct from `QUIET` hours. The local Aegis
  lessons cache uses a 15-minute TTL (`aegis.lessons_cache.ttl_minutes`).
* **Anti-OOM, cgroup v2, ArchUnit, and chaos gate:** Core JVMs set
  `-XX:+ExitOnOutOfMemoryError` and bounded heap/metaspace; cgroup v2
  `oom_score_adj` sacrifices job containers and `worker` before PostgreSQL and
  core Spring Boot (`app`). Tier 2 ArchUnit rules ban `OFFSET` pagination on
  large tables (keyset pagination required), unclosed ONNX resources, and
  unbounded `findAll()`. Tier 4 runs a mid-batch worker-kill chaos test
  verifying zero duplicate outputs and exact checkpoint resumption.
* **DuckDB OLAP, bitemporal events, and lossless BBCode AST:** DuckDB is
  permitted strictly for embedded read-only OLAP/backtesting over Parquet
  snapshots (ADR-0025; SQLite remains forbidden). Domain events and graph edges
  support bitemporal timestamps (`valid_from`, `valid_to`, `recorded_at`), and
  XenForo BBCode edits use a lossless AST round-trip.

### Adaptive degradation ladder (ADR-0055, ADR-0087)

* Under the memory cap (`resources.cap_gb`, part 34, REQ-34-001), the scheduler
  enforces a five-step degradation ladder (`L0_FULL`, `L1_DEFER_HEAVY`,
  `L2_REDUCE_CANDIDATES`, `L3_READ_ONLY_CORE`, `L4_EMERGENCY_SHED`) triggered
  by **kernel memory PSI** (`meanders.cgroup.psi.some_avg10{resource="memory"}`)
  combined with **non-reclaimable utilization relative to the active state's
  available headroom** (`reliability.degradation.thresholds_pct`, default
  `[75, 82, 88, 93]`, ADR-0087)—never raw percent of `resources.cap_gb`, so
  proven healthy day and heavy-window states stay at `L0_FULL`—and stepping
  back down only after the 10-minute hysteresis window
  (`checkpoint.hysteresis_minutes`, ADR-0044).
* The active ladder step, triggering metric, and reason are shown in the
  dashboard health banner and health MCP tool, with every transition audited.

## Alternatives considered

* **High availability with two hosts.** Too much for one owner.
* **Hosted monitoring.** Breaks the home-network rule for telemetry.
* **Backups to the same drive.** Rejected as the permanent target by ADR-0013;
  permitted temporarily for initial Dell-only deployment in `local` mode under
  `ADR-0101` with `0750` isolation, `expire-auto=n`, and an explicit dashboard
  reminder until `{BACKUP_HOST}` or offline encrypted third copies are attached.

## Cross-cutting concerns

* **Security.** Backups are encrypted. Runbooks never contain secrets.
* **Privacy.** Logs and diagnostics carry no personal data. Backups follow the
  deletion tombstone list (part 13).
* **Testing.** Drills in Tier 4, restores weekly, fault injection in Tiers 3 and
  4.
* **Rollout.** Release 1 (`B1`–`B5`, ADR-0089, ADR-0091), because every other
  module depends on reliability and observability from Stage B1.

## Open questions

Open questions: none. Resolved by ADR-0029. The backup target is resolved by
ADR-0034.
