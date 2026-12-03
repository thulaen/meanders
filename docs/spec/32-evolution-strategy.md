# Evolution strategy

Status: Approved by the owner on 2026-12-03 (ADR-0077)
Part: 32 of the Meanders specification
Related: [part 3](03-architecture.md), [part 8](08-ranking-learning-evaluation.md),
[part 15](15-quality-gates.md), [part 16](16-release.md),
[part 22](22-operations-and-reliability.md),
[part 25](25-module-topology-and-drift-control.md),
[part 27](27-configuration-registry.md), [part 29](29-test-strategy.md),
[part 31](31-runbooks.md), part 33 (planned),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0028](../adr/0028-feature-flags.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0077](../adr/0077-evolution-and-compatibility-policy.md)

## Purpose

This part turns ADR-0077 into concrete, testable rules so Meanders can evolve
across releases (v2, v3, v4) without downtime, data loss, or silent
regressions. It owns expand/contract database migrations, blue/green search
index aliases, the model and feature registry, event `schemaVersion` and
deterministic upcasters, the `/api/v1` API and contract policy, the feature
flag lifecycle, and the permanent golden regression suite.

## 1. Expand/contract database migrations

Every PostgreSQL Flyway migration follows four phases across at least two
releases. Destructive changes (`DROP COLUMN`, `DROP TABLE`, narrowing a type,
or renaming a column in place) are banned in a single release.

| Phase | Allowed SQL | Compatibility invariant |
|---|---|---|
| Expand (Release N) | Add nullable column, add new table, add non-blocking index (`CREATE INDEX CONCURRENTLY`), dual-write from app | Release N-1 and Release N both run cleanly |
| Backfill (Release N) | Idempotent chunked backfill job (part 26) populating new column/table | Resumable, rate-limited, no long locks |
| Switch (Release N or N+1) | Switch reads to new column/table; add `NOT NULL` constraint (`NOT VALID` then `VALIDATE CONSTRAINT`) | Rollback to Release N still works |
| Contract (Release N+1) | Stop dual-write; drop old column/table only after Release N is no longer a rollback target | Checked by Tier 2 migration linter |

## 2. Search index alias blue/green

OpenSearch indexes are never mutated in place for mapping or analyzer changes
(part 22 item 9, ADR-0077):

* Every logical index is accessed only through a read alias (for example
  `meanders_posts_read`) and a write alias (`meanders_posts_write`).
* Versioned physical indexes are named `<logical>_v<N>_<yyyyMMdd>`.
* Reindex procedure:
  1. Create new physical index with target mapping and settings.
  2. Backfill from PostgreSQL in chunks while dual-writing live updates.
  3. Verify document count, checksum sample, and golden query parity.
  4. Execute one atomic `_aliases` swap pointing `read` and `write` to the new
     index.
  5. Retain the previous physical index for one rollback window (minimum 7 days
     or until the next release is verified) before deletion.

## 3. Model and feature registry

The `modelhub` module maintains a PostgreSQL registry of every embedding,
reranker, ONNX, and ranking model artifact:

| Column | Type | Meaning |
|---|---|---|
| `model_id` | `TEXT` | Logical model name (for example `qwen3-reranker-0.6b`) |
| `version` | `TEXT` | Semantic or digest-pinned version |
| `sha256_digest` | `TEXT` | Verified artifact SHA-256 digest (part 26, part 28) |
| `training_snapshot_id` | `TEXT` | Immutable training dataset snapshot identifier |
| `feature_schema_version` | `INTEGER` | Exact feature vector schema version expected |
| `state` | `TEXT` | `STAGED`, `SHADOW`, `ACTIVE`, `RETIRED` |
| `promoted_at` | `TIMESTAMPTZ` | Promotion timestamp (nullable until `ACTIVE`) |

Every query and ranking run reads a pinned `(model_id, version)` pair. A model
whose `sha256_digest` fails verification or whose `feature_schema_version` does
not match the active feature extractor is blocked from entering `ACTIVE`.

## 4. Event `schemaVersion` and deterministic upcasters

* Every domain event record in `org.meanders.<module>.events` carries an
  explicit `SchemaVersion` field (`int >= 1`, part 25).
* Additive optional fields bump minor compatibility; structural changes bump
  `schemaVersion` and require a deterministic `EventUpcaster<V_old, V_new>`
  registered in the module.
* Upcasters are pure functions (no I/O, no `Clock`, no randomness) chained
  from any historical version `1..N-1` to `N`.
* A Tier 2 replay test deserializes committed historical event fixtures from
  `contracts/events/fixtures/` through the upcaster chain and asserts exact
  output equality.

## 5. API `/api/v1` policy and consumer contracts

* All HTTP REST endpoints live under `/api/v1/...` and MCP tools carry an
  explicit version in their tool schema.
* **Non-breaking changes** (adding optional request fields, adding response
  fields, adding new endpoints) stay on `/api/v1`.
* **Breaking changes** (removing/renaming fields, changing field types or
  semantics) MUST introduce `/api/v2` while keeping `/api/v1` active and tested
  for at least one full release cycle.
* Tier 2 runs an OpenAPI compatibility diff and consumer-driven contract tests
  against `reference/plugin` (ADR-0077).

## 6. Feature flag lifecycle (ADR-0028)

Every OpenFeature flag is registered with an owner, purpose, and mandatory
`removal_date`:

| Stage | Behavior | Exit condition |
|---|---|---|
| `INTRODUCE` | Default off; hidden unfinished feature | Spec approved and Tier 2 tests pass |
| `VERIFY` | Enabled in test or shadow mode | BDD scenarios and golden suite pass |
| `PROMOTE` | Default on in production | Zero regressions for one release |
| `REMOVE` | Flag check and dead branch deleted from code | Removal commit merged before `removal_date` |

A Tier 2 gate fails the build if any flag in the registry has passed its
`removal_date` without an accepted extension ADR.

## 7. Permanent golden regression suite

Before any release is promoted (part 16), the permanent golden suite must pass
with zero regressions:

* **Sealed holdout ranking sets:** NDCG and MRR metrics must meet or exceed the
  recorded baseline.
* **Event replay snapshots:** All historical `contracts/events/fixtures/`
  replay cleanly through current upcasters.
* **Approval files:** Deterministic ledger plans, BBCode AST round-trips, and
  MCP response shapes match committed golden files.
* **Performance and memory benchmarks:** JMH latency (p50/p95) and cgroup
  memory use stay within part 16 and part 34 limits.

## Test cases

1. Add a Flyway migration containing `DROP COLUMN` in the same release that
   adds its replacement; expect the Tier 2 migration linter to fail
   (REQ-32-001).
2. Run a blue/green OpenSearch reindex with live writes; expect atomic alias
   swap with zero query errors and the previous index retained (REQ-32-002).
3. Attempt to promote a model with a mismatched `feature_schema_version` or
   corrupted `sha256_digest`; expect `modelhub` to reject promotion
   (REQ-32-003).
4. Replay a `schemaVersion = 1` event fixture through a `1 -> 2 -> 3` upcaster
   chain; expect deterministic v3 output with zero I/O calls (REQ-32-004).
5. Remove a response field from an `/api/v1` endpoint; expect the Tier 2
   OpenAPI diff and `reference/plugin` contract test to fail (REQ-32-005).
6. Set a feature flag's `removal_date` in the past relative to the build
   clock; expect the Tier 2 flag-expiry gate to fail (REQ-32-006).
7. Introduce a 2 percent NDCG drop or an approval-file diff in the golden
   suite; expect the release promotion gate to fail (REQ-32-007).

## Edge cases

* A rollback occurs after an atomic OpenSearch alias swap: swap the read/write
  aliases back to the retained previous physical index without reindexing.
* Two consecutive schema versions are skipped by an old dead-letter event:
  the upcaster chain applies `v1 -> v2 -> v3` sequentially and idempotently.
* A golden baseline legitimately improves (for example higher NDCG): the
  baseline file is updated in a dedicated commit citing the evaluation run id
  and owner review.

## Module contract

Cross-cutting policy enforced by Tier 2/3 gates and implemented by `storage`
(Flyway), `retrieval` (OpenSearch aliases), `modelhub` (model registry),
`kernel`/`events` (upcasters), `web`/`mcp` (API versioning), and `settings`
(OpenFeature flag registry).

## Open questions

None. All seven evolution rules implement ADR-0077 directly.
