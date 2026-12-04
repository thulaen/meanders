# Evolution strategy

Status: Approved by the owner on 2026-12-03 (ADR-0077, ADR-0087, ADR-0088, ADR-0096)
Part: 32 of the Meanders specification
Related: [part 2](02-domain-model-and-glossary.md), [part 3](03-architecture.md),
[part 4](04-infrastructure.md), [part 6](06-language-and-retrieval.md),
[part 7](07-methods-framework.md), [part 8](08-ranking-learning-evaluation.md),
[part 10](10-xenforo-add-on.md), [part 11](11-mcp-toolkit-and-policy.md),
[part 13](13-security-and-privacy.md), [part 15](15-quality-gates.md),
[part 16](16-release.md), [part 22](22-operations-and-reliability.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 27](27-configuration-registry.md), [part 29](29-test-strategy.md),
[part 30](30-observability-contract.md), [part 31](31-runbooks.md),
[part 33](33-build-order-and-maintenance.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0010](../adr/0010-apache-age-for-knowledge-graph.md),
[ADR-0028](../adr/0028-feature-flags.md),
[ADR-0053](../adr/0053-temporal-knowledge-graph.md),
[ADR-0064](../adr/0064-lora-adapter-continual-learning.md),
[ADR-0067](../adr/0067-ban-wasm-and-runtime-plugin-loading.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0077](../adr/0077-evolution-and-compatibility-policy.md),
[ADR-0087](../adr/0087-heavy-worker-modes-and-budget-alignment.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md)

## Purpose

This part turns ADR-0077 into concrete, testable rules so Meanders can evolve
across releases (v2, v3, v4) without downtime, data loss, or silent
regressions. It owns expand/contract database migrations, blue/green search
index aliases, the model and feature registry, event `schemaVersion` and
deterministic upcasters, the `/api/v1`, MCP, and XenForo add-on protocol
policies, the feature flag and method retirement lifecycles, Apache AGE graph
evolution, multi-site and remote-GPU expansion contracts, and the permanent
golden regression suite.

## 1. Expand/contract database migrations

Every PostgreSQL Flyway migration (owned per module in each module's Flyway
location, part 3 and part 25) follows four phases across at least two releases.
Destructive changes (`DROP COLUMN`, `DROP TABLE`, narrowing a type, or renaming
a column in place) are banned in a single release.

| Phase | Allowed SQL | Compatibility invariant |
|---|---|---|
| Expand (Release N) | Add nullable column, add new table, add non-blocking index (`CREATE INDEX CONCURRENTLY`), dual-write from app | Release N-1 and Release N both run cleanly |
| Backfill (Release N) | Idempotent chunked backfill job (part 26) populating new column/table | Resumable, rate-limited, no long locks |
| Switch (Release N or N+1) | Switch reads to new column/table; add `NOT NULL` constraint (`NOT VALID` then `VALIDATE CONSTRAINT`) | Rollback to Release N still works |
| Contract (Release N+1) | Stop dual-write; drop old column/table only after Release N is no longer a rollback target | Checked by Tier 2 migration linter |

Additional Flyway and PostgreSQL upgrade invariants:
* **Rollback validation safety (Runbook 3):** Flyway configures
  `ignoreMigrationPatterns("*:future")` so rolling `app` back to Release N-1
  after Release N's expand migration ran never fails startup validation.
* **Non-transactional concurrent indexes:** Any migration containing
  `CREATE INDEX CONCURRENTLY` sets `executeInTransaction=false` in its Flyway
  script config, and startup/Tier 2 verification checks `pg_index.indisvalid`
  so an interrupted `INVALID` index is dropped and recreated cleanly.
* **PostgreSQL major upgrades (for example PG 19 -> PG 20):** Performed via
  clean backup (`pgBackRest`), verified AGE compatibility check (Section 8),
  `pg_upgrade` or logical dump/restore on a scratch test target first, and
  `pgbackrest stanza-upgrade` before promoting to production.

## 2. Search index alias blue/green

OpenSearch indexes are never mutated in place for mapping or analyzer changes
(part 22 item 9, ADR-0077):

* Every logical index is accessed only through a read alias (`meanders_posts_read`
  for v1 single-site with mandatory `site_id` query filter, or per-site aliases
  `meanders_<site_id>_posts_read` / `meanders_<site_id>_posts_write` once
  multiple sites are onboarded in v2/v3, reconciling part 2 and part 6) and a
  write alias (`meanders_posts_write`).
* Versioned physical indexes are named `<logical>_v<N>_<yyyyMMdd>`.
* Reindex procedure:
  1. Create new physical index with target mapping and settings (confirming
     disk and RAM headroom against part 4 and part 34 when re-embedding holds
     two vector indexes temporarily).
  2. Backfill from PostgreSQL in chunks while dual-writing live updates and
     deletions.
  3. Verify document count, checksum sample, and golden query parity.
  4. Execute one atomic `_aliases` swap pointing `read` and `write` to the new
     index.
  5. Retain the previous physical index for one rollback window (minimum 7 days
     or until the next release is verified) before deletion.
* **Rollback deletion safety (part 13, part 26):** Before swapping aliases back
  to the retained previous physical index on rollback, `retrieval` replays all
  PostgreSQL privacy deletion tombstones recorded since the original swap onto
  the retained index so deleted or newly restricted posts are never resurrected.

## 3. Model and feature registry

The `modelhub` module is the sole owner of the PostgreSQL registry of every
embedding, reranker, ONNX, LoRA adapter, and ranking model artifact (ADR-0088):

| Column | Type | Meaning |
|---|---|---|
| `model_id` | `TEXT` | Logical model name (for example `qwen3-reranker-0.6b`) |
| `version` | `TEXT` | Semantic or digest-pinned version |
| `site_id` | `TEXT` | Nullable: `NULL` for host-shared base models, site identifier for site-specific rankers/adapters |
| `sha256_digest` | `TEXT` | Verified artifact SHA-256 digest (part 26, part 28) |
| `artifact_format_version` | `TEXT` | Binary format/runtime version (`GGUF`, `ONNX`, `XGBoost4J`) checked before load |
| `base_model_id` | `TEXT` | Nullable: required for LoRA adapters (ADR-0064), pinning the parent base model |
| `base_model_sha256` | `TEXT` | Nullable: required for LoRA adapters, pinning exact base weights digest |
| `quantization_format` | `TEXT` | Quantization identifier (for example `Q4_K_M`, `Q8_0`) |
| `embedding_space_id` | `TEXT` | Vector space identifier and dimension count (part 8) |
| `training_snapshot_id` | `TEXT` | Immutable training dataset snapshot identifier |
| `feature_schema_version` | `INTEGER` | Exact feature vector schema version expected |
| `state` | `TEXT` | Sealed lifecycle: `STAGED`, `SHADOW`, `ACTIVE`, `RETIRED` (part 26) |
| `promoted_at` | `TIMESTAMPTZ` | Promotion timestamp (nullable until `ACTIVE`) |

Evolution safeguards:
* Every query and ranking run reads a pinned `(model_id, version)` pair. A
  model whose `sha256_digest`, `artifact_format_version`, or
  `feature_schema_version` fails verification is blocked from entering `ACTIVE`.
* **LoRA <-> base model compatibility (ADR-0064):** When a base model upgrades
  (changing `base_model_sha256`), `modelhub` automatically quarantines all LoRA
  adapters pinned to the old base digest by transitioning them to `RETIRED`
  (within the sealed 4-state lifecycle of part 26, inventing no extra state),
  falls back safely to the new base model, emits a warning incident, and queues
  fresh adapter retraining.
* **Dual-version feature extraction:** When `feature_schema_version` bumps from
  `vN` to `vN+1`, the feature extractor MUST emit both `vN` and `vN+1` vectors
  in parallel until a `vN+1` model is trained, passes shadow mode, and replaces
  the `vN` champion in `ACTIVE`, preventing deployment deadlock.

## 4. Event `schemaVersion` and deterministic upcasters

* Every domain event record in `org.meanders.<module>.events` carries an
  explicit `SchemaVersion` field (`int >= 1`, part 25) and a stable logical
  event type name in `outbox` (never a raw Java class FQCN, so class/package
  refactors never break deserialization of pending publications).
* Additive optional fields bump minor compatibility; structural changes bump
  `schemaVersion` and require a deterministic `EventUpcaster<V_old, V_new>`
  registered in the module.
* Upcasters are pure functions (no I/O, no `Clock`, no randomness) chained
  from any historical version `1..N-1` to `N`.
* Kafka consumer deduplication keys solely on `event_id` (part 26), so
  replaying an upcast event never double-applies side effects.
* Changing Kafka partition counts requires introducing a new versioned topic
  (`<topic>.v2`) and draining `<topic>.v1` to preserve per-aggregate ordering.
* On rollback (`v2 -> v1`), unknown `v2` events route cleanly to the dead-letter
  queue (part 25) and replay idempotently after re-upgrading.
* A Tier 2 replay test deserializes committed historical event fixtures from
  `contracts/events/fixtures/` through the upcaster chain and asserts exact
  output equality.
* **Temporal workflow N-1 rollback safety (Gap 250 / ADR-0097):** Structural
  workflow changes use Expand/Contract versioned workflow types or versioned
  task queues so rolling `worker` back to Release N-1 (Runbook 3) never throws
  `NonDeterministicException` on running workflows; `PayloadCodec` keys include
  a `key_id` envelope header retaining retired decryption keys for `>= 60` days.

## 5. API `/api/v1`, MCP, and XenForo add-on protocol policy

* **HTTP REST API:** All endpoints live under `/api/v1/...`. Non-breaking
  changes (adding optional request fields, response fields, or new endpoints)
  stay on `/api/v1`. Breaking changes MUST introduce `/api/v2` while keeping
  `/api/v1` active and tested for at least one full release cycle.
* **MCP toolkit versioning (part 11):** Non-breaking additive tool fields stay
  on the existing tool name with an updated schema version. Breaking tool
  input/output changes MUST register a new tool name (`<tool>_v2`) while
  keeping `<tool>` active and tested for at least one full release cycle.
* **XenForo add-on <-> Meanders wire protocol negotiation (part 10):** Because
  the add-on installs manually in the XenForo ACP, the Dell and the forum
  upgrade asynchronously.
  * Every request between `bridge` and `xenforo/` carries
    `X-Meanders-Protocol-Version: <major>.<minor>`.
  * The add-on's `/status` endpoint advertises its supported protocol range and
    capabilities (for example `interleaving_session_id`, reject-code list
    version, dual Ed25519 key support).
  * `bridge` negotiates down to the highest mutually supported minor protocol
    (for example omitting optional v2 fields when talking to a v1 add-on), and
    fails closed with a clear compatibility incident only on an unsupported
    major mismatch.
* **Consumer contract tests:** Tier 2 runs an OpenAPI compatibility diff and
  consumer-driven contract tests against both `reference/plugin` and
  `contracts/xenforo/` (covering `xenforo/`, ADR-0077, ADR-0088).

## 6. Feature flag and method retirement lifecycles (ADR-0028, ADR-0017)

Every OpenFeature flag is registered in [part 27](27-configuration-registry.md)
with default `off` (REQ-27-008), an owner module, purpose, and mandatory
`removal_date`. No OpenFeature flag ever ships with default `on`, eliminating
the conflict between temporary flags and permanent settings:

| Stage | Behavior | Exit condition |
|---|---|---|
| `INTRODUCE` | Default `off`; hidden unfinished feature | Spec approved and Tier 2 tests pass |
| `VERIFY` | Enabled in test or shadow mode via explicit site override (default remains `off`) | BDD scenarios and golden suite pass |
| `GRADUATE_AND_REMOVE` | Feature becomes permanent always-on behavior (backed by an M1.10 kill switch where required by part 7); flag check and registry row are deleted from code and part 27 | Removal commit merged before `removal_date` |

A Tier 2 gate fails the build if any flag in part 27 has passed its
`removal_date` without an accepted extension ADR, or if an AI/method flag is
removed before its permanent M1.10 kill switch test passes.

**Method deprecation and retirement (part 7, ADR-0017, ADR-0067):**
* Methods follow `ACTIVE -> DEPRECATED -> RETIRED`. Deprecating or retiring a
  method requires an ADR/migration note and updates its family's starting
  weights so active weights continue to sum to `1.00` while retaining historical
  method version descriptors for experiment replay.
* Synthesized candidate methods from ADR-0059 are emitted strictly as reviewed
  git/release artifacts compiled at build time (never dynamically loaded at
  runtime, ADR-0067).

## 7. Permanent golden regression suite

Before any release is promoted (part 16), the permanent golden suite must pass
with zero regressions:

* **Sealed holdout ranking sets:** NDCG and MRR metrics must meet or exceed the
  recorded baseline.
* **Event replay snapshots:** All historical `contracts/events/fixtures/`
  replay cleanly through current upcasters.
* **Approval files:** Deterministic ledger plans, BBCode AST round-trips,
  XenForo protocol payloads, and MCP response shapes match committed golden
  files.
* **Performance, memory, and cross-CPU SIMD benchmarks (Gap 141 / #45):** JMH
  latency (p50/p95) and cgroup memory use stay within part 16 and part 34
  limits. Quantized `llama.cpp` and ONNX embedding/reranker parity across CPU
  SIMD instruction sets (for example AVX2 -> AVX-512/VNNI during Runbook 11)
  validates cosine delta `<= 1e-4` and identical top-K rank order rather than
  brittle bit-exact float equality.
* **Monthly declarative partitioning on infinite-retention tables (Gap 148 /
  #52):** Daily GSC, GA4, and Bing `(page, query, day)` metric tables plus
  `audit_log` use PostgreSQL `PARTITION BY RANGE` monthly partitions with
  automated pre-creation of future partitions so B-tree indexes stay compact
  inside `shared_buffers`.
* **Startup model-weight SHA-256 verification (Gap 180 / #84):** `llm-embed`,
  `llm-rerank`, and `onnx` verify pinned SHA-256 digests of local GGUF and ONNX
  weight files on disk before reporting readiness green, catching silent bit-rot.
* **N-1 Flyway rollback CI gate (Gap 210 / #114):** Tier 2/3 CI applies new
  expand migrations and executes the previous release's contract suite against
  the migrated schema to prove rollback safety mechanically.
* **Fast XenForo security-patch harness & add-on Safe Read-Only Mode (Gap 223 /
  #127):** If `{FORUM_ROOT}` receives an urgent XenForo patch above the tested
  minor version, the add-on automatically enters Safe Read-Only Mode (pausing
  post edits gracefully without breaking the forum) until the 10-minute
  `xenforo-test` upgrade smoke command certifies the new patch version.

## 8. Apache AGE knowledge graph evolution (ADR-0010, ADR-0053)

* **Versioned graphs:** Structural graph schema changes create a new named
  Apache AGE graph (`meanders_graph_v<N>`) and switch the active graph pointer
  in `knowledge` only after chunked backfill and edge-count verification pass.
* **Bitemporal backfill (ADR-0053):** Enabling `knowledge.temporal_graph` runs
  an idempotent chunked Cypher backfill setting `valid_from = recorded_at` and
  `valid_to = null` on existing `agtype` edges before activating point-in-time
  queries.
* **Site isolation on `agtype`:** Because AGE stores `site_id` inside `agtype`
  properties rather than a relational column, every `knowledge` graph query
  runs through a `knowledge`-owned parameterized wrapper that binds
  `current_setting('app.site_id', true)` on every vertex/edge predicate,
  explicitly rejects `NULL` or blank `site_id` fail-closed (part 13), and is
  verified by a Tier 2 cross-site leakage test.
* **AGE <-> relational fallback cutover (ADR-0010):** If a future PostgreSQL
  major upgrade lacks Apache AGE support, `knowledge` exports active vertices
  and edges into its versioned relational graph tables + JGraphT behind the
  unchanged `org.meanders.knowledge.api` contract and verifies parity against
  golden graph queries before switching.

## 9. Multi-site and remote GPU worker expansion (v2/v3)

* **Host vs site table classification:** Host-scoped tables (`jobs`
  lease/window tables, `aegis`) are explicitly classified separate from
  site-RLS tables; `modelhub` applies a hybrid RLS policy
  (`site_id IS NULL OR site_id = current_setting('app.site_id')`) so
  host-shared base models (`site_id IS NULL`) remain readable across sites
  while site-specific rankers/adapters stay strictly isolated; host-level
  `audit_log` rows use the reserved sentinel `site_id = 'SYSTEM'` so
  `audit_log.site_id` remains `NOT NULL` (part 30).
* **Multi-site isolation and fairness:** Adding Site 2 configures per-site
  credentials, Ed25519 key pairs, quiet-hours time zone, and OpenSearch
  aliases/filters. `FairScheduler` (part 22) enforces per-site share caps
  alongside class floors so one site cannot starve another, and `operations`
  supports per-site logical export/restore alongside cluster-wide `pgBackRest`.
* **Remote GPU worker plane (part 3, part 4):** Because only `app` publishes a
  network port, a remote GPU worker in v2/v3 never connects directly to
  PostgreSQL or mounts `{DATA_ROOT}`. Instead, `app` exposes an mTLS-only
  internal worker API (`/internal/worker/v1/leases`, `/checkpoints`,
  `/artifacts`) behind mutual TLS certificates (part 13) so remote workers
  claim leases, stream chunked Parquet/model artifacts with SHA-256 checks,
  and submit fenced results safely.

## Test cases

1. Add a Flyway migration containing `DROP COLUMN` in the same release that
   adds its replacement; expect the Tier 2 migration linter to fail
   (REQ-32-001).
2. Run a blue/green OpenSearch reindex with live writes and a post-swap
   deletion tombstone, then roll back to the retained index; expect atomic
   alias swap with zero query errors and zero deleted posts resurrected
   (REQ-32-002).
3. Attempt to promote a model with a mismatched `feature_schema_version`,
   corrupted `sha256_digest`, or upgrade a base model while a LoRA adapter
   points to the old digest; expect `modelhub` to reject invalid promotion and
   auto-quarantine the stale LoRA adapter with base-model fallback
   (REQ-32-003).
4. Replay a `schemaVersion = 1` event fixture through a `1 -> 2 -> 3` upcaster
   chain using a stable logical event name after refactoring the Java class
   name; expect deterministic v3 output with zero I/O calls (REQ-32-004).
5. Remove a response field from an `/api/v1` endpoint, test a breaking MCP tool
   rename without `<tool>_v2`, and run `bridge` v2 against a WireMock v1
   XenForo add-on advertising protocol `1.0`; expect OpenAPI/MCP contract gates
   to catch breaking removals and `bridge` to negotiate down cleanly
   (REQ-32-005).
6. Set a feature flag's `removal_date` in the past relative to the build
   clock, and test deprecating a method while rebalancing its family weight
   table; expect the Tier 2 flag-expiry gate to fail on expiry and the weight
   check to enforce `sum = 1.00` (REQ-32-006).
7. Introduce a 2 percent NDCG drop or an approval-file diff in the golden
   suite; expect the release promotion gate to fail (REQ-32-007).
8. Roll back `app` to Release N after Release N+1's expand migration and a
   non-transactional `CREATE INDEX CONCURRENTLY` migration ran; expect Flyway
   startup validation (`ignoreMigrationPatterns("*:future")`) and `indisvalid`
   verification to pass (REQ-32-008).
9. Enable `knowledge.temporal_graph` on a pre-existing AGE graph, run a
   cross-site query test against `agtype` properties, and execute the AGE ->
   relational + JGraphT fallback cutover test; expect zero cross-site leakage
   and identical golden query outputs (REQ-32-009).
10. Upgrade `feature_schema_version` from `v1` to `v2` while a `v1` champion is
    `ACTIVE`; expect dual-version feature extraction to keep `v1` serving
    without deadlock until the `v2` challenger promotes (REQ-32-010).
11. Onboard a second test site with heavy backlog while Site 1 runs live sync;
    expect `FairScheduler` per-site caps to preserve Site 1 progress and
    per-site logical export/restore to isolate Site 2 cleanly (REQ-32-011).
12. Connect a test remote worker over mTLS to `app`'s `/internal/worker/v1/*`
    API without direct PostgreSQL or `{DATA_ROOT}` access; expect lease claim,
    checksummed artifact download, and fenced result submission to succeed
    while rejecting unauthenticated calls (REQ-32-012).

## Edge cases

* A rollback occurs after an atomic OpenSearch alias swap with intervening
  post deletions: deletion tombstones replay onto the retained previous
  physical index before switching aliases back, preventing post resurrection.
* Two consecutive schema versions are skipped by an old dead-letter event:
  the upcaster chain applies `v1 -> v2 -> v3` sequentially and idempotently,
  and Kafka consumer dedup on `event_id` prevents double execution.
* A `CREATE INDEX CONCURRENTLY` migration is interrupted mid-build leaving an
  `INVALID` index: startup/migration verification detects `indisvalid = false`,
  drops the invalid index, and re-runs creation cleanly.
* A golden baseline legitimately improves (for example higher NDCG): the
  baseline file is updated in a dedicated commit citing the evaluation run id
  and owner review.

## Module contract

Cross-cutting policy enforced by Tier 2/3 gates and implemented by each module
owning its own Flyway location (part 3, part 25), `retrieval` (OpenSearch
aliases and tombstone rollback), `knowledge` (AGE graph versioning and
relational fallback), `modelhub` (model, LoRA, and artifact registry),
`kernel`/`events` (upcasters), `web`/`mcp`/`bridge` (API, MCP, and XenForo
protocol versioning), `settings` (OpenFeature flag registry), and
`operations`/`jobs` (multi-site fairness, per-site export, and mTLS worker API).

## Open questions

None. All evolution rules implement ADR-0077, ADR-0087, and ADR-0088 directly.
