# ADR-0044: Reliability engineering upgrade, checkpointing, recovery, and anti-OOM guardrails

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval; defaults confirmed by owner on 2026-12-02)

## Context

Meanders runs long-running batch, sync, indexing, and model workflows on a
single primary host under a strict 13 GB memory cap (ADR-0034) using Temporal,
Spring Batch, PostgreSQL, Kafka, and OpenSearch. While parts 14 and 22 already
specify basic pause/resume, fencing tokens, contiguous watermarks, dead-letter
handling, and backups, an architectural audit identified gaps in:

1. A universal, schema-versioned checkpoint contract with atomic commit
   boundaries and retention limits.
2. Distinction between a pause request (`PAUSING`) and a confirmed paused state
   (`PAUSED`), plus hysteresis-bounded automatic resumption.
3. Startup recovery, periodic reconciliation, and structured recovery reports.
4. Controlled step-by-step execution and dry-run/checkpoint-replay controls.
5. Explicit JVM anti-OOM flags, cgroup v2 `oom_score_adj` priorities, keyset
   pagination, ONNX resource-cleanup rules, ArchUnit architectural bans, and a
   Chaos Test gate.
6. Read-only DuckDB OLAP/backtesting over Parquet snapshots (extending ADR-0025),
   bitemporal event timestamps (`valid_from`/`valid_to` + `recorded_at`), and
   lossless BBCode AST round-tripping for XenForo link edits.

## Decision

Amend part 14 (`docs/spec/14-reliability-and-operations.md`) and its
traceability matrix (`docs/traceability/14-reliability-and-operations.md`) with
requirements `REQ-14-068` through `REQ-14-077`:

1. **Universal checkpoint contract (`REQ-14-068`):** Every eligible long-running
   job writes a schema-versioned checkpoint row in PostgreSQL containing
   `execution_id`, `attempt`, `schema_version`, `last_completed_unit`,
   `source_revision`, `watermark`, `pipeline_version`, `model_version`,
   `settings_version`, durable `input_ref`/`output_ref` pointers (never large
   payloads in Temporal history), and `checksum`. Checkpoints commit atomically
   with or strictly after the durable output commit. Retention defaults to
   30 days or the latest 3 successful runs per job, whichever retains more.
2. **Pause, resume, and hysteresis (`REQ-14-069`):** Distinguish `PAUSING`
   (requested) from `PAUSED` (confirmed at a safe stopping boundary). Auto-resume
   after transient outages, memory pressure, or worker loss uses a 10-minute
   hysteresis window before re-admitting jobs; incompatible version upgrades or
   corrupted checkpoints require explicit operator intervention.
3. **Startup recovery and reconciliation (`REQ-14-070`):** On startup and on a
   scheduled reconciliation cadence, Meanders scans for expired leases, partial
   writes, pending outbox/Kafka events, interrupted OpenSearch bulk updates, and
   corrupted checkpoints, emitting a structured recovery report (what was found,
   repaired, or quarantined) and running post-recovery validation.
4. **Controlled step execution (`REQ-14-071`):** Operators can run eligible
   workflows in single-step or bounded-batch mode from the dashboard or MCP,
   inspecting the checkpoint state between steps.
5. **Graceful shutdown and drill cadence (`REQ-14-072`):** Docker Compose
   `stop_grace_period` is set to `45s` for core services so in-flight
   checkpoints flush cleanly; full crash-and-recovery drills run quarterly in
   Tier 4.
6. **Alert state and Aegis cache (`REQ-14-073`):** `SNOOZED` alerts are distinct
   from `QUIET` hours; the local Aegis lessons cache uses a 15-minute TTL so
   outages never block core reliability loops.
7. **Anti-OOM, cgroup v2, and ArchUnit guardrails (`REQ-14-074`):** Core JVMs
   enforce `-XX:+ExitOnOutOfMemoryError`, bounded heap/metaspace, and container
   cgroup v2 `oom_score_adj` priority tiers (ephemeral workers sacrificed before
   PostgreSQL and core Spring Boot). ArchUnit rules in Tier 2 ban `OFFSET`
   pagination on large tables (keyset pagination required), unclosed ONNX
   `OrtSession`/`OnnxTensor` resources (try-with-resources required), and
   unbounded `findAll()` calls.
8. **Chaos test gate (`REQ-14-075`):** Tier 4 includes a fault-injection chaos
   test that kills a worker mid-batch and verifies zero duplicate outputs,
   intact checkpoint recovery, and exact resumption.
9. **DuckDB OLAP over Parquet (`REQ-14-076`):** DuckDB is permitted strictly as
   an embedded, read-only OLAP/backtesting engine over Parquet snapshots
   (ADR-0025). It never replaces PostgreSQL for OLTP state, never runs as a
   persistent server, and SQLite remains forbidden.
10. **Bitemporal events and lossless BBCode AST (`REQ-14-077`):** Domain events
    and knowledge edges support bitemporal timestamps (`valid_from`, `valid_to`,
    `recorded_at`) for point-in-time replay, and XenForo BBCode link insertions
    use a lossless AST parser/serializer that preserves unrelated formatting
    byte-for-byte.

## Alternatives considered

* **Custom PostgreSQL `FOR UPDATE SKIP LOCKED` job queue:** Rejected; part 22
  assigns durable execution to Temporal and Spring Batch.
* **SQLite / `sqlite-vec` / `pgvector` for local state or vectors:** Rejected
  by owner and ADR-0009 (OpenSearch is the sole vector store).
* **16 GB memory template:** Rejected; ADR-0034 fixes the primary host cap at
  13 GB.
* **Live 10% canary traffic:** Rejected; part 22 establishes shadow mode because
  Meanders serves no live ranking traffic.

## Consequences

* Long-running jobs survive restarts, reboots, OOM kills, and outages with
  deterministic, auditable recovery and zero silent partial commits.
* Tier 2 and Tier 4 gain ArchUnit anti-OOM/pagination checks and a mid-batch
  kill chaos test.
* Amends `docs/spec/14-reliability-and-operations.md` and
  `docs/traceability/14-reliability-and-operations.md`. No new modules are
  added.
