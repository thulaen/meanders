# Test strategy and end-to-end BDD specification

Status: Approved by the owner on 2026-12-06 (ADR-0049, ADR-0069, ADR-0079, ADR-0080, ADR-0086, ADR-0088, ADR-0089, ADR-0091, ADR-0093, ADR-0094, ADR-0095, ADR-0096, ADR-0097, ADR-0098, ADR-0100, ADR-0103, ADR-0104, ADR-0105, ADR-0107)
Part: 29 of the Meanders specification
Related: [part 15](15-quality-gates.md), [part 16](16-release.md),
[part 23](23-aegis-and-quality-loop.md), [part 24](24-foresight-workflow.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 27](27-configuration-registry.md), [part 28](28-failure-analysis.md),
[part 32](32-evolution-strategy.md), [part 33](33-build-order-and-maintenance.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0011](../adr/0011-testcontainers-and-seven-day-pruning.md),
[ADR-0032](../adr/0032-hundred-percent-pass-bar-and-waivers.md),
[ADR-0049](../adr/0049-mutation-testing-gate.md),
[ADR-0069](../adr/0069-ultra-quality-engineering-gates.md),
[ADR-0070](../adr/0070-evidence-bound-ganitevolve-foresight-workflow.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0079](../adr/0079-staged-weekend-suites-on-the-dell.md),
[ADR-0080](../adr/0080-weekend-run-window-on-demand-stages-and-priority.md),
[ADR-0086](../adr/0086-mandatory-ganitevolve-all-coding-tasks.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0089](../adr/0089-unified-build-stage-sequence.md),
[ADR-0100](../adr/0100-global-heavy-run-failure-and-fault-blocking.md),
[ADR-0103](../adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md)

## Purpose

This part owns the test pyramid, the complete Given/When/Then BDD scenario
specification for all fourteen end-to-end journeys, Testcontainers and WireMock
rules, mutation and fuzz targets, the definition of done at task, vertical
slice, build-stage, and release levels, and the mapping of weekend suites to
ADR-0079 and ADR-0080. Quality gate tiers and the mutation score bar live in
part 15, the weekend window lives in part 23, and memory ceilings live in
part 34.

## Test pyramid

| Layer | Scope | Runtime target (`gates.block.target_seconds` / `gates.block.hard_cap_seconds`, part 15; `<= 3m` Dell local cutoff) | Tier | Tools |
|---|---|---|---|---|
| Unit and property | Pure domain records, value validation, state transitions, ranking math, upcasters | Warn/auto-split at `gates.block.target_seconds` and hard fail at `gates.block.hard_cap_seconds` (part 15); `~40`–`110s` per changed module on Dell | 2 | JUnit 5, jqwik, AssertJ (`3.27.7`), Google Guava (`33.8.0-jre` + `guava-testlib`) |
| Architecture, static, and contract | Modulith boundaries, ArchUnit rules (`de.codecentric.chaos..` main-code ban), Guava `EqualsTester`/`NullPointerTester`, Meta Infer `v1.3.0` (`Pulse` + `RacerD`), OpenAPI diff, event schema compatibility, `reference/plugin` and `xenforo/` consumer contracts | Warn/auto-split at `gates.block.target_seconds` and hard fail at `gates.block.hard_cap_seconds` (part 15); Infer `~25s` | 1 / 2 | Spring Modulith, ArchUnit, Meta Infer `v1.3.0`, Guava `guava-testlib`, Pact / OpenAPI diff |
| Integration (real backends) | Repositories, Flyway migrations, RLS, jOOQ queries, OpenSearch indexing/search, Kafka relay, Temporal replay | Test/CI target and hard cap per concurrent AWS CodeBuild shard (`gates.block.*`, part 15; permanently promoted off Dell) | 2 / 3 | Testcontainers (via `{ECR_REGISTRY}` pull-through cache), WireMock |
| Mutation and fuzz | Changed classes/modules/scripts (Tier 2 with S3 incremental history), parallel AWS CodeBuild `2XLARGE` full modules (`codebuild.shard.max_modules_per_build`, part 4), parsers and deserializers | Test/CI target and hard cap per concurrent CodeBuild shard (time-boxed fuzzing block within `gates.block.hard_cap_seconds`, part 15; `StrykerJS`, full `PITest`/`mutate-hooks.sh`, `Infection`, `Jazzer` permanently promoted off Dell) | 2 / 3 | PITest (`pitestThreads = 72`), StrykerJS (`--concurrency 48..64`), Infection (`--threads=72`), `tools/hooks/tests/mutate-hooks.sh` (`--jobs 72`) on `2XLARGE` (ADR-0049, ADR-0095, ADR-0103, ADR-0107, Gap 207 / #111); Jazzer |
| End-to-end, load, and chaos | Browser journeys (Playwright), Gatling load at 2x expected traffic, `@Tag("chaos")` `chaosTest` (`chaos-monkey` profile), mid-batch worker kill, backup/restore drill | Test/CI target and hard cap per concurrent AWS CodeBuild shard (`gates.block.*`, part 15; Playwright/Gatling permanently promoted off Dell) | 2 / 3 / 4 | Playwright (`--workers=32..48` on `2XLARGE`), Gatling, Chaos Monkey for Spring Boot (`4.0.0`), Resilience4j fault harness |

Anti-cheating rules (ADR-0069): `@Disabled`, `@Ignore`, empty `catch`,
`Thread.sleep` in tests, `// CHECKSTYLE:OFF`, unapproved `@SuppressWarnings`,
and mocking PostgreSQL, Flyway, or OpenSearch are banned and fail Tier 1/2
gates.

## End-to-end BDD scenarios (all 14 journeys)

Every build stage and vertical slice implements executable Given/When/Then
scenarios covering happy paths, error/failure paths, security/policy denials,
and boundary/idempotency behavior before code is accepted (ADR-0031).

### Journey 1: Walking skeleton, startup validation, and module boundaries (Slice 1)

* **Happy path:** **Given** a valid SOPS/age encrypted settings file, a fresh PostgreSQL Testcontainer, and all 24 modules registered in `backend/` **When** `app` starts **Then** Flyway applies schemas in layer order `0..6` (part 25), `GET /actuator/health/readiness` returns HTTP 200, and `ApplicationModules.verify()` passes with zero cycles.
* **Invalid config fail-fast:** **Given** `lease.heartbeat_seconds = 35` with `lease.duration_seconds = 60` (violating part 27's cross-field invariant) **When** `app` starts **Then** startup fails immediately with a typed configuration error naming both settings and zero partial migrations or HTTP listeners open.
* **Corrupted secrets fail-closed:** **Given** a tampered SOPS/age settings file **When** `app` starts **Then** startup exits non-zero with `SecurityError.SecretDecryptFailed` and zero secret bytes in stdout or logs (part 28).

### Journey 2: XenForo sync, revisions, deletions, and permission boundaries (Slice 2)

* **Idempotent sync with 429 retry:** **Given** a WireMock `{FORUM_ROOT}` with 50 threads and HTTP 429 injected on page 2 **When** incremental sync runs twice **Then** all 50 threads commit once under unique `(item_id, revision)`, the contiguous watermark advances only after page commit, and the second run creates zero duplicates (part 26, part 28).
* **Post edit, thread move, and deletion text-purge:** **Given** an already synced thread whose post 1 is edited, moved to a new node, and then soft-deleted on `{FORUM_ROOT}` **When** incremental sync and periodic reconciliation run **Then** the new revision supersedes the old one cleanly, the node move updates metadata without duplicating the thread, and the deleted post's text is purged while aggregate numeric counts remain (part 2, part 5).
* **Restricted permission exclusion:** **Given** a staff-only forum node that returns HTTP 403 to the logged-out crawl and is marked restricted in XenForo **When** sync and crawl execute **Then** no restricted post text enters OpenSearch or public caches, and a privacy tombstone prevents leakage (part 13).

### Journey 3: Google Search Console and GA4 ingest, lag windows, and quota recovery (Slice 2)

* **OAuth loopback and 16-month backfill:** **Given** valid OAuth credentials and WireMock GSC/GA4 endpoints **When** the owner completes the localhost OAuth loopback and backfill starts **Then** GSC rows commit idempotently by `(source, page, date, device)`, GA4 rows commit by `(site, page, date, event_name)`, and dates inside `guard.fresh.gsc_lag_days` / `guard.fresh.ga4_lag_days` are tagged `provisional`.
* **Provisional replacement and GA4 sampling lineage:** **Given** provisional rows from 2 days ago and a GA4 response carrying a `sampled` metadata flag **When** the reporting lag passes and GA4 returns final data **Then** provisional rows are replaced cleanly without duplicates and the GA4 lineage badge records sampling metadata (part 5, part 28).
* **Token quota and `invalid_grant` revocation:** **Given** GA4 returns HTTP 429 token-bucket exhaustion on one run and GSC returns `401 invalid_grant` on the next **When** pulls run **Then** GA4 backs off until bucket refill without affecting GSC, while GSC immediately halts retries (permanent `GoogleError.AuthRevoked`), opens one grouped P1 incident in `observability`, and keeps serving the last committed snapshot.

### Journey 4: Retrieval, OpenSearch blue/green alias, and Apache AGE knowledge graph (Slice 3)

* **Zero-downtime blue/green reindex:** **Given** a corpus indexed behind the active read and write aliases (`meanders_posts_read` and `meanders_posts_write`, part 32, filtered by `site_id` per part 6) **When** a mapping/embedding reindex creates a new versioned index, backfills chunks while dual-writing live edits, verifies counts/checksums/golden parity, and executes an atomic `_aliases` swap **Then** queries return updated results with zero errors and the previous index stays retained for the part 32 rollback window.
* **Hybrid learned-sparse + dense RRF (no BM25):** **Given** an indexed corpus with ONNX learned-sparse and dense vectors **When** a composer duplicate query runs **Then** OpenSearch executes doc-only inference-free sparse + dense + exact/phrase RRF with zero BM25 clauses and zero ONNX calls inside the `app` JVM (part 6, ADR-0052).
* **OpenSearch outage fallback:** **Given** the OpenSearch container stops mid-request **When** a dashboard search or bulk index job runs **Then** search degrades to PostgreSQL fallback with a degraded banner (`SearchError.ClusterUnhealthy`), failed bulk item IDs requeue without corrupting the read alias, and recovery replays cleanly.

### Journey 5: Content analysis pipeline (`C1–C20`) (Slice 4)

* **End-to-end article plan audit:** **Given** a proposed article topic with existing related threads in PostgreSQL, OpenSearch, and Apache AGE **When** the `contentmethods` engine runs `C1–C20` (information gain, claims/entities, cannibalization `C6`, rule checking `C9`, content safety `C17`) **Then** every method runs purely with no I/O, outputs deterministic scores and reason codes, renorm-clamps weights under M1.1 bounds, and records any missing-input method as `"not run"` (never zero, part 7).
* **Hard rule veto (cannibalization or exclusion):** **Given** a candidate topic matching an existing thread above `C6` cannibalization thresholds or hitting a `C9` / `C17` exclusion rule **When** `contentmethods` evaluates the plan **Then** the failing rule vetoes the candidate with an explicit reason code without altering the scores of other candidates.
* **Zero-data cold boundary:** **Given** an empty forum fixture with zero threads and zero Search Console rows **When** `contentmethods` runs **Then** it produces zero errors, zero divide-by-zero exceptions, and zero recommendations (part 28).

### Journey 6: Internal linking pipeline (`L1–L30`) (Slice 4)

* **Full linking pipeline:** **Given** a source post and 200 candidate destinations with `Heavy-JVM` pre-computed cross-pollination tables (ADR-0091) **When** `linkmethods` runs candidate retrieval (`L1–L4`), destination need (`L5`), source suitability (`L6`), sentence/anchor selection (`L7–L9`), reranking (`L12`), ranking (`L13`), business rules (`L10`, `L11`, `L14`, `L15`), cross-pollination biology/physics/law/game-theory scorers (`L21–L30`), and explanation (`L20`) **Then** every suggested link respects `ledger.link.*` pacing limits, passes quote/code/signature/hidden-BBCode placement safety (`L10`), avoids cannibalization (`L15`), finishes online scoring under 2 s p95, and includes plain-English `L20` reason codes.
* **Pacing cap enforcement:** **Given** a destination page that has already reached `ledger.link.max_30_days` (part 9) inside its rolling window **When** `linkmethods` runs **Then** `L11` vetoes any additional link to that page and records the pacing reason code.
* **Reranker outage recovery:** **Given** `llm-rerank` is killed with `SIGKILL` mid-batch **When** a linking batch runs **Then** the adapter waits within `integration.model.read_timeout_ms`, returns typed `ModelError.Unavailable`, requeues the batch without losing committed progress, and `app` stays healthy (part 28, part 34).
* **Bounded search-status link adaptation without pausing (`ADR-0105`):** **Given** an active `LinkAdaptationProfile` emitted by `searchmodel` with `search_model.link_adaptation.enabled` enabled (part 21) **When** `linkmethods` (`L1–L30`) scores candidates during a Search Status `ROLLING_OUT` or `COMPLETE` window **Then** feature weights adapt within `search_model.link_adaptation.min_multiplier`, `search_model.link_adaptation.max_multiplier`, and `search_model.link_adaptation.max_step_delta` (part 21) alongside `M1`/`M5` and `ADR-0017` caps while continuous link placement never pauses (`ADR-0020`).

### Journey 7: Ledger, planning, Sheet migration, and reservations (Slice 5)

* **Sheet migration and parallel run:** **Given** an exported sample of the legacy Claude Sheet ledger **When** the migration importer runs twice **Then** rows import idempotently by `sheet_row_id`, a parallel run lasting `migration.parallel_run_weeks` (part 5) diffs Meanders against the Sheet with zero unexplained divergence, and switch-over retires Sheet writes (part 5, part 9).
* **Atomic run, plan approval, and OPA gate:** **Given** Search Console snapshots and active OPA rules **When** `ledger.start_run` and `ledger.approve_plan` execute **Then** candidate pool, `C6` duplicate checks, and planned article rows (`PLANNED`) commit atomically, while an OPA denial (`PolicyError.Denied`) blocks mutation and writes an `audit_log` entry.
* **Reservation contention and expiry + page lifecycle:** **Given** Agent A holds an active reservation on topic X **When** Agent B requests duplicate/candidate checks on topic X **Then** Agent B sees topic X as reserved until expiry; once the owner pastes the article on `{FORUM_ROOT}`, normal sync transitions the row `WRITTEN -> PUBLISHED`, and `page_state` transitions follow `ACTIVE -> HOLDING -> GRADUATED | RETIRED` (only explicit owner action re-opens `GRADUATED -> ACTIVE` or `RETIRED -> ACTIVE`, part 26).

### Journey 8: XenForo add-on bridge, Ed25519 signing, ACP decisions, and Revert (Slice 6)

* **Ed25519 push, timeout resend, and deduplication:** **Given** a suggestion batch signed with the Dell's Ed25519 private key and a WireMock add-on endpoint that times out on attempt 1 **When** `bridge` retries **Then** attempt 2 sends a fresh nonce and timestamp (reusing the old nonce returns HTTP 409 `ReplayRejected`), the add-on verifies the Ed25519 public key and deduplicates by `suggestion_id`, and feedback polling acknowledges cleanly (part 10, part 26).
* **ACP accept, anchor edit, reject, and Revert:** **Given** pushed suggestions in the XenForo Admin Control Panel **When** the owner accepts suggestion 1 (editing its anchor text), rejects suggestion 2 with a reason code, applies suggestion 1, and then clicks **Revert** **Then** BBCode AST round-trip preserves all unrelated post bytes verbatim, Revert restores the exact original post text, and `bridge` replays the ordered transition log (`PUSHED -> ACCEPTED -> APPLIED -> REVERTED`) into `ranking.api` (part 10, part 26, ADR-0088).
* **Stale post and unsafe-block refusal:** **Given** a forum post edited after the suggestion was created (SHA-256 mismatch) or a match inside a `[QUOTE]` / `[CODE]` block or signature **When** the add-on attempts to apply the suggestion **Then** it refuses cleanly, marks the suggestion `STALE` with reason code, leaves the post untouched, and reports the refusal on the next poll (part 10).

### Journey 9: MCP toolkit, permission tiers, Dangerous approval, and OPA fail-closed (Slice 7)

* **Tier and version-conflict enforcement:** **Given** an agent key scoped to `Tune` tier **When** it calls `settings.set` with a stale `version` number **Then** the server rejects the write with `VersionConflict` including the current value and diff; when it retries with the current version within M1 limits and outside M5.2 cooldown, the write succeeds and records an append-only `audit_log` row (part 11, part 30).
* **Dangerous approval lifecycle:** **Given** an agent invokes a `Dangerous` MCP tool (`data.purge`, destructive `restore.start`, or owner-only security/key write, ADR-0094) **When** submitted **Then** the server returns `PENDING` in the Async Approval Inbox with a request ID bound to the exact request hash; if `mcp.approval.inbox_expiry_hours` (part 11) elapses without owner dashboard approval, the request transitions to `EXPIRED` and replay is rejected; if approved within that window with matching hash and passing staleness check, it executes once (`EXECUTED`) and rejects any modified payload.
* **OPA fail-closed outage:** **Given** the `opa` container is stopped **When** an agent calls any mutating MCP tool **Then** the call fails closed within `integration.opa.timeout_ms` with `PolicyError.Unavailable` and an `audit_log` denial row, while non-restricted read diagnostics continue.

### Journey 10: Dashboard, authentication, MFA, recovery codes, SSE, and diagnostics (Slice 7)

* **Auth, MFA, and offline recovery codes:** **Given** an unauthenticated browser session **When** the owner logs in with password + TOTP authenticator code (or hardware key) **Then** the session activates; when a lost MFA device uses one of the offline recovery codes (`security.recovery_codes.count` / `security.recovery_codes.length`, part 13), that single code is invalidated and a warning appears once fewer than `security.recovery_codes.warn_below` remain (part 13).
* **First-run wizard, SSE replay, and accessibility:** **Given** an authenticated operator session and an active grouped incident in `observability` **When** the operator walks through the wizard or opens the dashboard, disconnects for 30 seconds, reconnects with `Last-Event-ID`, snoozes an alert, triggers an audited dead-letter replay, and clicks **Copy diagnostics** **Then** missed SSE events replay without loss (or prompt snapshot refresh if buffer expired), the diagnostic bundle omits all seeded secrets via allowlist `Redactor`, `audit_log` records actor and reason, and Playwright + `axe-core` passes with zero WCAG 2.2 AA violations (part 12, part 22, part 30).

### Journey 11: Ranking, autotuner, shadow mode, interleaving, and M1 rollbacks (Slice 4)

* **Deterministic golden ranking and shadow promotion:** **Given** a sealed holdout set and a pinned `(model_id, version)` in `modelhub` **When** the ranking pipeline executes **Then** scores match deterministic golden baselines with zero regression; a challenger ranker enters `SHADOW`, collects `ranking.shadow.min_decisions` (part 8) decisions across the M4.6 shadow duration (`alloc.shadow.min_days`) and `ranking.interleaving.min_sessions` (part 8) team-draft interleaving sessions, and promotes `SHADOW -> ACTIVE` only on statistically significant gain with zero gate violations (part 8, part 32).
* **Automatic rollback (M1.3) and owner kill switch (M1.10):** **Given** an `ACTIVE` ranker whose key metric drops past M1.3's guard threshold **When** the evaluation job runs **Then** M1.3 automatically rolls back to the prior validated version with a "why this changed" note; when the owner flips an M1.10 kill switch in the dashboard, the method stops immediately without restart and no agent or autotuner can override it (part 7, part 8).
* **Forward-in-time shadow validation of link-adaptation multipliers (`ADR-0105`):** **Given** a challenger `LinkAdaptationProfile` in `SHADOW` mode evaluated on forward-in-time holdout data **When** `ranking` measures `nDCG@10` and `Precision@6` against baseline **Then** bounded multipliers promote only on holdout gain with zero gate violations and automatically roll back via `M1.3` if post-promotion metrics regress.

### Journey 12: Search model, Search Status updates, forecasting, and MCTS (Slice 4)

* **Search Status update-window parsing and preliminary vs final analysis:** **Given** a WireMock Google Search Status feed announcing a core update (`PRE_ANNOUNCED -> ROLLING_OUT -> COMPLETE`, plus a cancelled incident landing in `UNCONFIRMED`) **When** `searchmodel` polls the feed **Then** affected page-day rows are flagged (never pausing link placement or tuning, ADR-0020), preliminary vs final update models run in forward-in-time validation with zero future leakage, TreeSHAP feature-importance deltas drive bounded `LinkAdaptationProfile` multipliers (`search_model.link_adaptation.*`, part 21, `ADR-0105`), and `signal-weights.updated` publishes via `outbox` to Kafka (part 21).
* **World model MCTS and synthetic cold-start retirement:** **Given** `search_model.world_model_mcts` and `search_model.synthetic_cold_start` enabled on fixture data **When** MCTS runs within `search_model.mcts.max_rollouts` (part 21) **Then** every emitted plan passes Z3 SMT verification (`policy.smt_invariants`), `SYNTHETIC_COLD_START` rows are strictly excluded from real release-gate evaluation, and advancing the injected `Clock` past `search_model.synthetic.retire_after_real_days` (part 21) prunes synthetic rows while keeping real history intact (part 21).

### Journey 13: Aegis, quality loop, weekend suites, and backup/restore DR (Slice 7)

* **Aegis defect lifecycle, lessons, waivers, and Kafka buffering:** **Given** a failing quality gate or review finding **When** posted to `aegis` **Then** duplicate events merge into one defect, an open P0/P1 blocks new work in that area until fixed or granted an expiring owner waiver (ADR-0032), and lessons feed review skills and `GanitEvolve`; while `aegis` is stopped during the heavy/weekend window, defects buffer on Kafka, `operations` evaluates alerts in process and writes the weekend report to `{DATA_ROOT}`, and `aegis` imports everything once on restart (part 23, part 30, part 34).
* **Backup, PITR restore, watermark reconciliation, and quarterly drill:** **Given** a verified pgBackRest backup on `{BACKUP_HOST}` **When** Runbook 4 restores PostgreSQL to a point in time ahead of OpenSearch on a scratch target (Runbook 5) **Then** post-restore verification detects the watermark/index mismatch, blocks stale search with a banner, triggers a blue/green OpenSearch reindex, verifies RTO/RPO targets and `audit_log` continuity, and saves the drill report to Aegis (part 28, part 31).

### Journey 14: Memory degradation ladder, heavy-window modes, and v2/v3/v4 upgrades (Slice 1 & Release)

* **PSI/headroom degradation ladder and Heavy-JVM / Heavy-Native-AI transitions:** **Given** healthy day operation (`L0_FULL`, part 34 day always-on budget) **When** kernel memory PSI and active-state headroom cross `reliability.degradation.thresholds_pct` (part 14) **Then** the scheduler escalates `L0_FULL -> L1_DEFER_HEAVY -> L2_REDUCE_CANDIDATES -> L3_READ_ONLY_CORE -> L4_EMERGENCY_SHED` and steps down only after `checkpoint.hysteresis_minutes` (part 14); when a pure-native `llama.cpp` job within part 34's heavy-window native RSS cap enters the heavy window, `worker` drains, switches to the `Heavy-Native-AI` override (part 34, ADR-0087), and keeps total memory strictly `<= resources.cap_gb` while remaining at `L0_FULL`.
* **v2/v3/v4 upgrade, rollback, event upcasting, and Compose PC move:** **Given** Release N running with an expand-only Flyway migration and historical `v1` event fixtures **When** Release N+1 fails its smoke check and Runbook 3 rolls back to Release N **Then** Release N runs cleanly against the expanded schema (part 31, part 32), `v1 -> v2 -> v3` pure event upcasters replay historical fixtures deterministically (part 32), OpenSearch rollback preserves privacy deletion tombstones (part 26, part 32), and Runbook 11 moves `{DATA_ROOT}` to a second host with all 16 readiness probes green including 24/7 `loki` and `tempo` (part 31, ADR-0093).

## Testcontainers and WireMock rules

* **Real backends only.** PostgreSQL (with Flyway and RLS roles), OpenSearch,
  Kafka, Temporal, and OPA tests MUST run against real Testcontainers images
  pinned by digest (ADR-0011, ADR-0069). Mocking them is forbidden.
* **External HTTP APIs.** XenForo API, add-on channel, Google Search Console,
  GA4 Data API, Bing Webmaster, PageSpeed/CrUX, Wikidata, and the search status
  feed MUST be tested against WireMock stubs that replay recorded or synthetic
  fixtures, including rate-limit (429), auth failure (401/403), timeout, and
  malformed payloads (part 28).
* **Container hygiene.** Testcontainers reuse is disabled in CI/weekend stages
  so each stage starts clean and tears down every container before the next
  stage starts (ADR-0079). Unused images are pruned on the 7-day schedule
  (ADR-0011).
* **Deterministic clock and randomness.** Every test injects a fixed
  `java.time.Clock` and seeded random generator (part 25); no `Thread.sleep`
  (use Awaitility with bounded timeouts).
* **Clean-room synthetic bootstrap corpus (Gap 260 / ADR-0097).** A committed
  clean-room synthetic fixture corpus under `contracts/fixtures/synthetic-forum/`
  (synthetic XenForo threads, BBCode edge cases, GSC/GA4/Bing time series, and
  golden ranking labels with zero real site data per ADR-0019) powers Stages
  `B1`–`B4` 24-hour soak tests, Tier 3 CI, Day 1–60 cold-start `NaN`/0-div
  guards, and `L24.4` `<= 500`-node scale-cap tests before live forum sync.

## Mutation and fuzz targets

* **Mutation testing (ADR-0049, ADR-0095, Gap 207 / #111).** Every code
  language has a wired, memory-bounded mutation engine capped inside
  `resources.day_job_ceiling_gb` (weekday single-module runs) and
  `resources.test_stage_ceiling_gb` (weekend Stage S4, part 34):
  * **Java (`backend/`):** `PITest` on changed classes in Tier 2 and all
    critical domain, policy, locking, state-machine, and ranking modules in
    Stage S4.
  * **TypeScript / Angular (`frontend/`, `pipeline/`):** `StrykerJS`
    (`@stryker-mutator/core`, concurrency capped to fit `resources.day_job_ceiling_gb`).
  * **PHP (`xenforo/`):** `Infection` (bounded concurrency against pinned
    PHPUnit suite).
  * **Shell hooks (`tools/hooks/**/*.sh`):** deterministic bash mutation harness
    `tools/hooks/tests/mutate-hooks.sh` (mutating conditionals, exit codes,
    regex anchors, and arithmetic operators).
  * The minimum score across all four engines is governed by
    `gates.mutation.min_score` (part 15, ADR-0098) for `GanitEvolve` (`R13`,
    ADR-0086, ADR-0098), while every unit, integration, E2E, smoke, contract,
    fuzz, property-based, and coverage gate stays strictly at 100 percent.
* **Fuzz targets (Jazzer).** Continuous and weekend fuzzing targets every
  untrusted input boundary:
  1. XenForo BBCode AST parser and round-trip serializer.
  2. HTML/text sanitizer and tokenizer.
  3. Ed25519 signature/nonce verifier and add-on payload parser (part 10, ADR-0088).
  4. MCP JSON-RPC argument parser and idempotency key canonicalizer.
  5. Event upcaster chain and `schemaVersion` deserializer.
  6. OPA policy input serializer and allowlist `Redactor` filter.
* Every fuzz crash produces a minimized regression input committed to the
  unit test suite.

## Definition of done

| Level | Required evidence before marking done |
|---|---|
| Task | Spec requirement ID cited (`Spec: REQ-...`), code and test annotations present (R7–R10), all Tier 1 and Tier 2 tests (`tasks.check` including Guava `EqualsTester`/`NullPointerTester`, AssertJ, `@Tag("chaos")` `chaosTest`, Meta Infer `Pulse` + `RacerD`) and coverage gates pass at 100 percent within the per-block SLA (`gates.block.hard_cap_seconds`, part 15; ADR-0032, ADR-0104, ADR-0107) with mutation meeting `gates.mutation.min_score` (part 15, ADR-0098), real `GanitEvolve: <run-id>` (Mode A Standard or Mode B Ultra, zero skips, ADR-0086) verified by R13, all mandatory core reviews (`10` in `0.7.0`–`0.9.0` per ADR-0095; `11` adding `jit-tests` in `0.10.0+` per ADR-0104) + applicable domain reviews passed (including fresh-subagent adversarial review) with verified patch-bound review receipt (ADR-0085) |
| Vertical slice | All BDD scenarios for the slice's journeys pass against real Testcontainers/WireMock, mutation gate passes, module diagrams regenerated if topology changed (part 25), zero open P0/P1 issues in the slice |
| Build stage | All slices in the build stage (`B0`, `B0.5`, `B1`..`B5`) complete, build stage exit gate in part 33 passes, Tier 3 weekend stages green, Aegis (or GitHub Issues through B3) lessons updated |
| Release | All seven release gates (part 16) pass, golden regression suite passes with zero regressions (part 32), Tier 4 restore drill and load test pass, SBOM and provenance signed |

## Weekend suite stage mapping (ADR-0079 and ADR-0080) and block budget SLA (ADR-0104, ADR-0105, ADR-0107)

Every test and CI block on **both** the Dell and serverless **AWS CodeBuild**
in Ireland (`eu-west-1`, `BUILD_GENERAL1_2XLARGE`: `72 vCPUs`, `144 GiB RAM`,
`824 GB NVMe SSD` with `€0/hr` idle cost, plus per-second `BUILD_LAMBDA_10GB`
for docs-only pushes per `ADR-0107`) enforces a **zero-wave test/CI placement
target and hard wall-clock SLA** (warning/auto-split trigger via
`gates.block.target_seconds` in part 15; hard `BLOCK_BUDGET_EXCEEDED` SLA fail
via `gates.block.hard_cap_seconds` in part 15). When a CodeBuild run crosses
`gates.block.hard_cap_seconds`, it finishes cleanly inside AWS's safety
kill-switch (`codebuild.kill_timeout_minutes` in part 4) so warm S3 caches and
JUnit/JaCoCo Report Groups persist, then stops all background daemons
(`./gradlew --stop`), exits immediately, fails the SLA gate, and emits all four
reporting sinks. Per-test timeouts plus a container no-output/no-progress stall
watchdog (`codebuild.stall_kill_minutes` in part 4) kill genuinely hung or
deadlocked tests early, dump thread/stack diagnostics, report to all four
sinks, and stop the container immediately so hung runs never burn
`codebuild.kill_timeout_minutes`. Fast warm builds stop all daemons and exit
immediately after cache and report upload so billing stops the instant results
are in. All CodeBuild runs operate in **full defect-capture mode**
(`batch.fast-fail: false`, Gradle `--continue`, full-run mutation testing
across PITest/StrykerJS/Infection/`mutate-hooks.sh`/`mutate-codebuild-gate.sh`
listing every surviving mutant without aborting on the first survivor, and all
parallel stacks Java/Angular/Shell/Infer/PHP running to completion). Dynamic
test splitting (`codebuild-tests-run` + `batch.build-fanout` / `build-list`)
fans out across parallel `2XLARGE` containers whenever a build crosses
`gates.block.target_seconds` or exceeds
`codebuild.shard.max_modules_per_build` (part 4), with monthly AWS CodeBuild
spend guarded by the local spend ledger (`codebuild.cost.soft_warn_eur` and
`codebuild.cost.hard_cutoff_eur` automatic Dell fallback in part 4) plus an AWS
Budgets 95% IAM `codebuild:StartBuild*` deny action at
`codebuild.cost.monthly_cap_eur` (part 4).

Inside `BUILD_GENERAL1_2XLARGE`, a runtime sizing script reads `nproc` (`72`)
and `/proc/meminfo` (`144 GiB`) and allocates `100%` CPU and `85–90%` RAM
(reserving `10–15%` OS/Docker headroom): Java JUnit 5 `testForks = 9` JVMs ×
`junitThreads = 8` threads per JVM = `72` concurrent threads (`chaosTest` and
stateful tests remain `@Execution(SAME_THREAD)` protected), Java
`pitestThreads = 72`, `StrykerJS` `--concurrency 48..64`, Vitest / Infection /
`mutate-hooks.sh` at `72` workers, and Playwright `--workers=32..48`, running
Backend, Frontend/Pipeline, Shell, and Meta Infer concurrently while skipping
untouched stacks. `< 32 GiB` hosts (including the `15 GiB` Dell) remain capped
at `16` (`stryker --concurrency 2` on offline fallback) and constrained
containers stay capped at `1`–`2`.

When executing locally on the Dell, suites run in the weekend state with the
worker in its day setting (part 34), one stage at a time inside a parent cgroup
capped at `resources.test_stage_ceiling_gb` (part 34), until
`weekend.window_end` (part 23). When executing on AWS CodeBuild
(`tools/ci/buildspec.yml` and `tools/ci/run-codebuild-gate.sh`), all shard
groups run concurrently across parallel `2XLARGE` containers with zero
sequential waves within the universal test/CI target
(`gates.block.target_seconds` in part 15) and hard SLA
(`gates.block.hard_cap_seconds` in part 15):

| Shard Group / Dell Stage | Concurrent AWS CodeBuild `2XLARGE` shards (`gates.block.*`, part 15; zero sequential waves, `batch.fast-fail: false`) | Dell cgroup / offline fallback (`codebuild.cost.hard_cutoff_eur` or weekend) | Checkpoint boundary | Weekday on-demand allowed? |
|---|---|---|---|---|
| `CB S1` / `Dell S1` | Full static analysis, fast unit/property, Guava/AssertJ contracts, `@Tag("chaos")` `chaosTest`, Meta Infer `Pulse` + `RacerD`, Angular unit (`--maxWorkers=72`), PHPUnit/PHPStan, shell hook tests | `Dell S1`: `<= 3m` local unit/Infer/vitest under `dell-heavy-test.lock`; `postgres` fallback slice | Per module / test class | Yes (Dell `<= 3m` local or CB S1) |
| `CB S2` (`S2-1..S2-N`) / `Dell S2` | Concurrent Java `PITest` (`pitestThreads = 72`, S3 `.pitest-history` incremental on commits / zero-cache full sweep on releases and weekends, full mutant run) via `codebuild-tests-run` + `batch.build-fanout` (`codebuild.shard.max_modules_per_build` in part 4) | `Dell S2`: scoped single-module `<= 3m` `PITest`; `opensearch` / multi-module offline fallback | Per concurrent shard / index fixture | Yes (scoped single-module on Dell; parallel CB shards) |
| `CB S3` / `Dell S3a`–`S3b` | Non-Java mutation permanently promoted off Dell (`StrykerJS --concurrency 48..64` with S3 `--incremental` + `Infection --threads=72` PHP + `mutate-hooks.sh --jobs 72` shell; zero-cache full sweep on releases/weekends; full mutant run listing all survivors) | `Dell S3a`/`S3b`: offline fallback only (`stryker --concurrency 2`, sharded inside `gates.block.hard_cap_seconds`) + weekend `postgres`/`kafka`/`temporal` | Per language / target shard | Yes on CB S3; Dell only on offline fallback or weekend |
| `CB S4` / `Dell S4` | Concurrent `Testcontainers` integration shards permanently promoted off Dell pulling via `{ECR_REGISTRY}` pull-through cache (`PostgreSQL/pgvector/AGE`, `OpenSearch`, `Kafka`, `Temporal`, `WireMock`) | `Dell S4`: offline fallback (sharded inside `gates.block.hard_cap_seconds`) or bounded weekend slice | Per container shard / module | Yes on CB S4; Dell only on offline fallback or weekend |
| `CB S5` / `Dell S5` | Concurrent Playwright (`--workers=32..48`) + `axe-core` WCAG 2.2 AA browser journeys + chaos/fault checks permanently promoted off Dell | `Dell S5`: offline fallback (sharded inside `gates.block.hard_cap_seconds`) or bounded fuzz fallback | Per journey shard / target | Yes on CB S5; Dell only on offline fallback or weekend |
| `CB S6` / `Dell S6` | Time-boxed Jazzer fuzzing and Gatling load bursts permanently promoted off Dell across parallel `2XLARGE` containers | `Dell S6`: target subset per test (waits for weekend or offline fallback) | Per scenario / target | Yes on CB S6; Dell waits for weekend |

Priority, budget, and resume rules (ADR-0080, ADR-0100, ADR-0104, ADR-0105, ADR-0107):

* **Dell `<= 3m` local rule and automatic CodeBuild test-type promotion (`ADR-0105`, `ADR-0107`):**
  Tier 1 pre-commit/docs/readiness (`~3`–`10s`), cached `clean check` (`~0.6s`),
  Meta Infer `Pulse` + `RacerD` (`~25s`), `vitest`, scoped `mutate-hooks.sh`
  (`<= 3m`), and `<= 3m` single changed-module `check + chaosTest + scoped PITest`
  (`~40`–`120s`) stay on Dell. Any test type that fails to finish in `<= 3
  minutes` on the Dell host (`StrykerJS`, multi-module or full-backend `PITest`,
  full `mutate-hooks.sh`, `Infection` PHP mutation, `Testcontainers`,
  `Playwright`, `Jazzer`, `Gatling`) permanently runs on AWS CodeBuild
  `BUILD_GENERAL1_2XLARGE` (`gates.block.target_seconds` in part 15, monthly
  spend cap via `codebuild.cost.monthly_cap_eur` in part 4, `€0/hr` idle) with
  dynamic `72-vCPU` sizing (`9 × 8 = 72` JUnit, `pitestThreads = 72`, StrykerJS
  `--concurrency 48..64`, Vitest/Infection/shell `72`, Playwright `32..48`),
  plus post-v1 runs while live Meanders occupies `resources.cap_gb`. Docs-only
  pushes route to `BUILD_LAMBDA_10GB` (per-second billing). Dell runs promoted
  heavy types only as an offline fallback if `codebuild.cost.hard_cutoff_eur`
  (part 4) hits, sharding promoted suites into per-target/per-module blocks
  within `gates.block.hard_cap_seconds` (part 15) sequentially inside Tier 3's
  45-minute Dell fallback window so throttled runs never deadlock
  `BLOCK_BUDGET_EXCEEDED`. Note that the global test SLA
  (`gates.block.target_seconds` and `gates.block.hard_cap_seconds` in part 15)
  applies strictly to **test execution** (including heavy tests), never
  to mandatory core reviews (`code` through `adversarial`), domain reviews,
  coding, or documentation, which run under liveness-only monitoring
  (`process.reviews_watchdog_seconds` and `process.subagent_watchdog_seconds`,
  part 17; core and domain reviews are never skipped even on a quota stop).
* **Three-layer always-warm CodeBuild caching and compact Dell pruning (`ADR-0107`):**
  CodeBuild uses (1) pre-baked Amazon ECR toolchain image
  (`tools/ci/Dockerfile.codebuild` in `{ECR_REGISTRY}`), (2) CodeBuild native
  `S3` cache (`{CODEBUILD_BUCKET}/caches/cb-native`, inheriting the `caches/`
  lifecycle expiry at `codebuild.artifact_retention_days`, part 4) paired with
  the `824 GB` local NVMe scratch disk (`Cache.Type: LOCAL` is unsupported on
  `BUILD_GENERAL1_2XLARGE`), and (3) parallel `s5cmd` + shared Gradle remote
  build cache + incremental mutation state in `{CODEBUILD_BUCKET}` (`eu-west-1`,
  lifecycle expiry `codebuild.artifact_retention_days`, part 4), plus
  `{ECR_REGISTRY}` pull-through cache for Testcontainers. Dell downloads only
  compact JUnit/JaCoCo summaries, failure logs, and redacted `status.json`
  into `/srv/data/meanders/ci-artifacts/<build-id>/`, pruned on every
  `run-codebuild-gate.sh` invocation and daily via `meanders-ci-prune.timer`
  (`tools/ci/codebuild-prune.sh`) enforcing `codebuild.artifact_retention_days`
  and `codebuild.dell_artifact_cap_gb` (part 4).
* **Dell single-heavy-test lock (`/srv/data/meanders/locks/dell-heavy-test.lock`, `ADR-0105`, `ADR-0107`):**
  Parallel subagents run code/doc edits and reviews simultaneously, while any
  `<= 3m` local test or build suite running on Dell (`./gradlew`, `vitest`,
  scoped `mutate-hooks.sh`, `run-all.sh`, `infer`, `dagger`) and any promoted
  suite running on Dell strictly under `codebuild.cost.hard_cutoff_eur` offline
  fallback (`stryker --concurrency 2`, `Testcontainers`, full
  `mutate-hooks.sh`, multi-module `PITest`) MUST acquire
  `flock /srv/data/meanders/locks/dell-heavy-test.lock` (using an inherited
  lock FD or `MEANDERS_DELL_HEAVY_LOCK_HELD=1` re-entrancy guard in wrappers
  and stopping Gradle daemons after runs) so parallel coding/doc/review
  subagents never run overlapping heavy test processes or OOM the Dell. These
  parallel review and worker subagents operate with zero completion timeout,
  monitored only by liveness-only watchdogs
  (`process.reviews_watchdog_seconds` and `process.subagent_watchdog_seconds`,
  part 17).
* **Dell-Lock non-blocking overflow (`flock -n` -> AWS CodeBuild, `REQ-29-024`, `REQ-29-025`):**
  Tiny checks (`< 30s`, for example `bash -n`, `markdownlint`, small script
  unit tests) stay on Dell and bypass `dell-heavy-test.lock`. Medium suites
  (`30s–180s`, for example Gradle `check`, single-module `PITest`, scoped
  `mutate-hooks.sh`, Meta Infer, `vitest`) check the inherited lock FD /
  `MEANDERS_DELL_HEAVY_LOCK_HELD=1` re-entrancy guard **before** `flock -n` (so
  inner tools stay on Dell). Dell-only tasks (`B1-19`, `B4-27`, Runbooks,
  `ADR-0019` secrets) are exempt and wait on blocking `flock`. Otherwise,
  `flock -n` runs on Dell (`€0`) if free or overflows immediately onto AWS
  CodeBuild (`tools/ci/run-codebuild-gate.sh`) when busy below
  `codebuild.cost.hard_cutoff_eur` (part 4), falling back to blocking `flock`
  only at cutoff. Heavy suites (`> 180s` on Dell) always go straight to AWS
  CodeBuild without touching Dell's queue.
* **Daily four-sink reporting (`BLOCK_BUDGET_EXCEEDED` and failures):** Any
  shard crossing `gates.block.target_seconds` (part 15) emits a warning and
  auto-split signal; any shard crossing `gates.block.hard_cap_seconds` (part
  15) finishes cleanly inside `codebuild.kill_timeout_minutes` (part 4) to save
  warm caches and Report Groups, then fails the SLA gate with
  `BLOCK_BUDGET_EXCEEDED` and triggers dynamic splitting across parallel
  `2XLARGE` containers (zero sequential waves). Every failure, defect,
  hung-test stall kill (`codebuild.stall_kill_minutes`, part 4), or
  `BLOCK_BUDGET_EXCEEDED` SLA breach on Dell or AWS CodeBuild (plus weekend
  stage failures) reports atomically to (1) live `aegis` (from `B4` onward and
  daily post-v1,
  deduplicated by Part 28/30 `IncidentKey`), (2) the redacted pre-`B4` Aegis
  spool
  (`${MEANDERS_AEGIS_SPOOL_DIR:-/srv/data/meanders/aegis-spool}/defects.jsonl`),
  (3) a redacted deduplicated `[P0]` GitHub issue (`priority:p0`,
  `codebuild`/`dell-ci`, `mandatory-fix`), and (4) `{DATA_ROOT}/heavy-runs/status.json`
  (`ADR-0100` global block across all commits, pushes, and releases until fixed
  and re-run green or cleared by an unexpired owner override).
* If an agent starts a build or test during a Dell weekend stage, the stage
  stops at its next checkpoint boundary, tears down all stage containers (never
  pauses them), yields to the agent job, and resumes from the checkpoint when
  the agent job completes.
* Any stage still unfinished at `weekend.window_end` is flagged overdue in the
  weekend report and runs first on the next weekend or on-demand trigger.
* Hardware and cgroup memory-budget proofs (`B1-19`, `B4-27`), Runbooks 1–12
  drills, and tasks touching encrypted real-site secrets (`ADR-0019`) always
  stay Dell-only; offloaded AWS CodeBuild runs use clean-room repository commits
  only (zero tokens, SOPS secrets, real AWS account IDs, or owner site domains)
  and download only compact redacted verdicts and failure logs back to the Dell
  (`ADR-0107`).

## Test cases

1. Run Tier 2 checks with a `@Disabled` annotation or `Thread.sleep` in a test
   file; expect the anti-cheating gate to fail (REQ-29-001).
2. Run a repository test that attempts to mock PostgreSQL instead of using
   Testcontainers; expect the architecture/anti-cheating check to fail
   (REQ-29-003).
3. Execute all 14 end-to-end BDD journeys (Journeys 1 through 14) against
   Testcontainers and WireMock; expect 100 percent pass across happy, error,
   policy-denial, and boundary scenarios (REQ-29-002, REQ-29-007 through
   REQ-29-020).
4. Introduce a surviving mutant in a state-machine transition method; expect
   PITest to fail below `gates.mutation.min_score` (REQ-29-004).
5. Feed a malformed nested BBCode corpus and tampered Ed25519 payload to the
   Jazzer fuzz targets; expect bounded memory and zero uncaught exceptions
   (REQ-29-004).
6. Start an agent build while weekend stage S2 is running; expect S2 to stop
   at its checkpoint, tear down `opensearch`, yield to the agent build, and
   resume from its checkpoint afterward (REQ-29-006).
7. Reach `weekend.window_end` while stage S6 is unfinished; expect the report
   to be written and S6 flagged overdue (REQ-29-006).
8. Request an on-demand run of stage `S2`, `S3a`, or `S3b` on a weekday; expect
   an on-demand weekday `heavy` test-stage transition under
   `resources.test_stage_ceiling_gb`, while requesting stage `Dell S6` on a
   weekday queues for the weekend (and `CB S6` runs concurrently within
   `gates.block.hard_cap_seconds`, part 15) (REQ-29-006, ADR-0097 / Gap 235,
   ADR-0104, ADR-0107).
9. Attempt to mark a task done without a real `GanitEvolve: <run-id>` evidence
   record or verified review receipt; expect task DoD check to fail
   (REQ-29-005).
10. **Given** an AWS CodeBuild `BUILD_GENERAL1_2XLARGE` run (`eu-west-1`,
    three-layer cache, dynamic `codebuild-tests-run` + `batch.build-fanout` at
    `codebuild.shard.max_modules_per_build` in part 4, zero sequential waves,
    `batch.fast-fail: false`) or Dell block, **when** a shard runs `960s`
    (above `gates.block.target_seconds`) vs. `1830s` (above
    `gates.block.hard_cap_seconds` while inside
    `codebuild.kill_timeout_minutes`, part 4) vs. exceeds
    `codebuild.kill_timeout_minutes`, **then** `960s` emits a
    `gates.block.target_seconds` warning and auto-split signal and passes,
    `1830s` finishes cleanly so warm S3 caches and JUnit/JaCoCo Report Groups
    save before stopping daemons, failing the SLA gate with
    `BLOCK_BUDGET_EXCEEDED`, and writing all four sinks (`aegis` / pre-`B4`
    spool `defects.jsonl`, redacted deduplicated `[P0]` issue labeled
    `codebuild`, and `ADR-0100` `status.json`), and a container hitting
    `codebuild.kill_timeout_minutes` terminates hard and writes all four sinks;
    simulating `codebuild.cost.hard_cutoff_eur` trips automatic Dell fallback
    and `95%` of `codebuild.cost.monthly_cap_eur` triggers AWS Budgets IAM deny
    on `codebuild:StartBuild*` (REQ-29-021, REQ-29-022, REQ-29-024,
    REQ-29-025).
11. Run `tasks.check` and `check-infer-racerd.sh` with Guava
    `EqualsTester`/`NullPointerTester`, AssertJ `3.27.7`, Chaos Monkey `4.0.0`
    (`chaosTest`), and Meta Infer `v1.3.0` (`Pulse` + `RacerD`); expect 100
    percent pass and ArchUnit failure if `de.codecentric.chaos..` enters
    `src/main/java` (REQ-29-023).
12. Execute Journeys 6, 11, and 12 with `search_model.link_adaptation.enabled`
    active across WireMock Search Status `PRE_ANNOUNCED -> ROLLING_OUT ->
    COMPLETE` and `UNCONFIRMED` states; verify bounded `LinkAdaptationProfile`
    weight multipliers (`search_model.link_adaptation.*`, part 21) drive
    `linkmethods` under `M1`/`M5` and `ADR-0017` limits, pass forward-in-time
    shadow holdout `nDCG@10`/`Precision@6`, roll back cleanly on `M1.3` drop,
    and never pause continuous link placement (`ADR-0020`, `ADR-0105`)
    (REQ-29-024).
13. **Given** permanent `> 3m` Dell-to-CodeBuild test-type promotion
    (`StrykerJS` `--concurrency 48..64`, multi-module/full-backend `PITest`
    `pitestThreads = 72`, JUnit `9 × 8 = 72` threads, full `mutate-hooks.sh`
    `--jobs 72`, `Infection --threads=72`, Vitest `--maxWorkers=72`, Playwright
    `--workers=32..48`, `Testcontainers`, `Jazzer`, `Gatling`), **when** two
    parallel subagents run Dell-local suites or sharded offline-fallback suites
    (`stryker --concurrency 2`, `Testcontainers`), **then** Dell runs serialize
    cleanly via `flock /srv/data/meanders/locks/dell-heavy-test.lock` with
    re-entrancy guard and stop Gradle daemons after runs without blocking
    concurrent coding/doc/review subagents (which run with zero completion
    deadline under `process.reviews_watchdog_seconds`, part 17, and
    never skip core or domain reviews); a second medium `30s–180s` suite
    finding `dell-heavy-test.lock` held via `flock -n` overflows immediately to
    AWS CodeBuild when below `codebuild.cost.hard_cutoff_eur` (part 4), inner
    tools with `MEANDERS_DELL_HEAVY_LOCK_HELD=1` stay on Dell, Dell-only tasks
    wait on blocking `flock`, `< 30s` tiny checks bypass the lock, and `> 180s`
    heavy suites go straight to AWS CodeBuild (REQ-29-024, REQ-29-025).
14. **Given** all eight AWS CodeBuild accelerators (`ADR-0107`), compact Dell
    artifact downloads in `/srv/data/meanders/ci-artifacts/<build-id>/`, and
    zero-GCP cleanup, **when** testing (a) a docs-only push (`BUILD_LAMBDA_10GB`
    routing), (b) rapid back-to-back commits (auto-cancel superseded build via
    `aws codebuild stop-build`), (c) S3 incremental mutation + shared Gradle
    remote cache + `{ECR_REGISTRY}` pull-through cache + JUnit/JaCoCo Report
    Groups, (d) `tools/ci/codebuild-prune.sh` (invoked by
    `run-codebuild-gate.sh` and daily `meanders-ci-prune.timer`) enforcing both
    `codebuild.artifact_retention_days` and `codebuild.dell_artifact_cap_gb`
    (part 4), (e) Git SHA-256 `NO_SOURCE` compatibility (`Source.Type:
    NO_SOURCE` with fail-closed inline `Source.BuildSpec` and zero `Triggers` /
    webhook blocks, in-place container `git 2.47+` bootstrap preserving warm
    `.meanders-cache/` and validating GitHub `MEANDERS_REPO_URL` plus `64`-char
    hex `MEANDERS_COMMIT_SHA` / `MEANDERS_PREV_SHA` fail-closed,
    `--buildspec-override` + `MEANDERS_COMMIT_SHA`/`MEANDERS_PREV_SHA`/
    `MEANDERS_HEAD_REF` overrides in both `.github/workflows/codebuild-ci.yml`
    and `run-codebuild-gate.sh`, `MEANDERS_HEAD_REF`-driven `refs/tags/v*`
    full sweeps and `cancel_superseded`, single-build `start-build` default for
    non-docs pushes with opt-in `AWS_CODEBUILD_BATCH_ENABLED=true` gating
    `start-build-batch` only above `codebuild.shard.max_modules_per_build`
    (part 4) touched modules or on `refs/tags/v*` (respecting new-account
    single-build concurrency quotas), workflow polling + cancel-stop,
    optional `GitHubOidcProviderArn`, and GitHub OIDC `CodeBuildTriggerRole`
    trust scoped strictly to `main` and `refs/tags/v*` with zero static AWS
    keys), and (f) a zero-GCP repository audit, **then** every accelerator and
    SHA-256 `NO_SOURCE` / OIDC check executes cleanly, expired and oldest-first
    excess artifacts prune accurately, and zero active GCP Compute/Spot/
    `gcloud` references or real AWS identifiers remain (REQ-29-025).
15. **Given** a deadlocked test inside CodeBuild producing no output/progress
    for `codebuild.stall_kill_minutes` (part 4), a fast warm run finishing in
    `2` minutes, and a multi-defect commit (Java unit failure + two surviving
    mutants across PITest/StrykerJS/shell mutation + Angular/Infer failure),
    **when** executing each scenario on AWS CodeBuild, **then** (a) the stall
    watchdog kills the deadlocked test early without burning
    `codebuild.kill_timeout_minutes` (part 4), dumps thread/stack diagnostics,
    emits all four sinks, and stops the container immediately; (b) the fast
    warm run executes `./gradlew --stop` and exits immediately after cache and
    report upload so billing ends at `2` minutes; and (c) full defect-capture
    mode (`batch.fast-fail: false`, Gradle `--continue`, full-run mutation
    across all mutants, all parallel stacks running to completion) surfaces
    every failure and surviving mutant in one pass before exiting non-zero and
    emitting all four sinks (REQ-29-025).

## Edge cases

* A Testcontainers image pull fails due to offline network: pinned local cache
  under `{DATA_ROOT}` (or `{ECR_REGISTRY}` pull-through cache on CodeBuild)
  serves the image; if missing, the stage fails closed and reports an
  infrastructure failure (never silently skips tests).
* A stage or sharded block exceeds `resources.test_stage_ceiling_gb` (part 34)
  or `gates.block.hard_cap_seconds` (part 15, `BLOCK_BUDGET_EXCEEDED`) during a
  run: on CodeBuild the container finishes cleanly within
  `codebuild.kill_timeout_minutes` (part 4) so warm caches and Report Groups
  persist, stops background daemons, fails the SLA gate, writes all four
  reporting sinks (`aegis` / pre-`B4` spool `defects.jsonl`, redacted
  deduplicated `[P0]` issue, `status.json`), and splits into finer parallel
  shards (or is flagged not feasible under ADR-0032 if still impossible).
* A genuinely hung or deadlocked test produces zero output/progress for
  `codebuild.stall_kill_minutes` (part 4): the stall watchdog kills it early
  without burning `codebuild.kill_timeout_minutes` (part 4), dumps
  thread/stack diagnostics, emits all four sinks, and terminates the container
  immediately.
* A `NO_SOURCE` CodeBuild invocation supplies a non-GitHub/missing
  `MEANDERS_REPO_URL` or an invalid/non-64-hex `MEANDERS_COMMIT_SHA` or
  `MEANDERS_PREV_SHA`, or an untrusted branch/PR tries to assume
  `CodeBuildTriggerRole` via GitHub OIDC: the buildspec in-place bootstrap and
  IAM OIDC `sub`/`aud` trust policy fail closed immediately, while a warm
  non-empty `$CODEBUILD_SRC_DIR` preserves `.meanders-cache/`.
* A new AWS account enforces a single-concurrent-build quota:
  `.github/workflows/codebuild-ci.yml` defaults non-docs pushes to single
  `start-build` (`AWS_CODEBUILD_BATCH_ENABLED` defaults to `'false'`) and
  enables `start-build-batch` only when `AWS_CODEBUILD_BATCH_ENABLED=true` and
  either touched modules exceed `codebuild.shard.max_modules_per_build`
  (part 4) or a `refs/tags/v*` release tag runs, avoiding
  `AccountLimitExceededException` on normal pushes.
* A slow non-hung CodeBuild container hits `codebuild.kill_timeout_minutes`
  (part 4): AWS kills the container hard, `run-codebuild-gate.sh` marks
  `TIMED_OUT`, writes all four sinks, and incurs zero idle billing.
* A fast warm build finishes with lingering Gradle/browser background daemons:
  `post_build` runs `./gradlew --stop` and terminates background helpers before
  exit so CodeBuild stops billing immediately.
* A multi-defect build hits a failure in Java, a surviving mutant in PITest or
  StrykerJS or `mutate-hooks.sh` / `mutate-codebuild-gate.sh`, and a Meta Infer
  issue: `batch.fast-fail: false`, Gradle `--continue`, and full-run mutation
  prevent aborting on the first failure or first surviving mutant, reporting
  every defect and survivor together before exiting non-zero.
* A fuzz target discovers a crash during a time-boxed fuzzing block (within
  `gates.block.hard_cap_seconds`, part 15): the reproducer artifact is saved
  under `{DATA_ROOT}`, four-sink failure reporting opens an Aegis/spool entry
  plus deduplicated `[P0]` issue, and `ADR-0100` `status.json` blocks all
  commits, pushes, and releases until fixed and re-run green or explicitly
  overridden by the owner.
* Parallel subagents invoke local `30s–180s` suites simultaneously, or
  `codebuild.cost.hard_cutoff_eur` (part 4) / AWS Budgets 95% IAM deny forces
  offline Dell fallback: inner tools check `MEANDERS_DELL_HEAVY_LOCK_HELD=1` /
  inherited FD **before** `flock -n` so they stay on Dell without spurious
  CodeBuild overflow; `< 30s` tiny checks bypass the lock; Dell-only tasks
  (`B1-19`, `B4-27`, Runbooks, `ADR-0019` secrets) and cutoff fallback wait on
  blocking `flock`; otherwise, busy medium suites overflow immediately via
  `flock -n` onto AWS CodeBuild (`tools/ci/run-codebuild-gate.sh`). Cutoff
  fallback shards promoted heavy suites inside Tier 3's 45-minute window, caps
  Dell `stryker --concurrency 2`, and stops Gradle daemons after each run while
  parallel coding, doc, and review subagents continue with zero completion
  timeout under `process.reviews_watchdog_seconds` (part 17).
* `tools/ci/codebuild-prune.sh` runs while `/srv/data/meanders/ci-artifacts/`
  contains both expired directories (older than
  `codebuild.artifact_retention_days`, part 4) and newer artifacts exceeding
  `codebuild.dell_artifact_cap_gb` (part 4): expired directories delete first,
  then oldest remaining build directories delete until usage is within cap
  without touching any in-flight staging directory.

## Module contract

No runtime module owns test code; each Java module owns its unit, contract,
integration, and BDD tests under `backend/src/test/` and its fuzz targets under
`backend/src/fuzz/` (ADR-0088). Frontend tests live under `frontend/` and
XenForo add-on tests under `xenforo/`. The `operations` module owns the weekend
stage runner and checkpoint state.

## Open questions

None. All memory ceilings cite part 34, the weekend window cites part 23, and
the mutation score bar cites part 15.
