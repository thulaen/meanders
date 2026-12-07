# ADR-0105: <= 3-min target, €50/mo GCP cap, 5-min watchdogs, enforced >= 5 subagents, and searchmodel -> linkmethods adaptation

Status: Accepted
Superseded in part by: [ADR-0107](0107-aws-codebuild-ireland-and-full-gcp-removal.md) (GCP/Spot VM sections and global 3m/5m test SLA superseded by 15m/30m global SLA), [ADR-0108](0108-three-subagent-floor-and-concurrency-cap.md), and [ADR-0109](0109-runtime-errors-checklist-and-two-subagent-cap.md) (`>= 5` subagent floor replaced by `>= 2` distinct subagents/sessions and `<= 2` concurrent running subagents; Dell `<= 3m` local-vs-cloud test-type promotion rule, 5-min watchdogs, Dell lock, and `searchmodel -> linkmethods` decisions remain active)
Date: 2026-12-06
Decided by: Owner (thulaen), who instructed on 2026-12-06 tightening the
heavy-run target to `<= 3 min` (`180s`), promoting `> 3 min` Dell test types
permanently to the Spot VM fleet, serializing Dell heavy tests under a single
`flock` lock, capping monthly GCP spend at `<= €50/month`, enforcing universal
`<= 5-minute` (`300s`) watchdogs and hard-verified `>= 5` subagents per task
across Gemini, Claude Code, and Codex, and adding `searchmodel -> linkmethods`
internal-link adaptation to Google updates.
Drafted by an agent.
Amends: [ADR-0003](0003-interim-ranking-gate-and-agent-labeling.md),
[ADR-0017](0017-method-catalog-approval-and-balance.md),
[ADR-0020](0020-search-model-decisions.md),
[ADR-0085](0085-review-receipts-and-ci-backstop.md),
[ADR-0088](0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0095](0095-maintainability-core-review-and-multi-language-mutation-gates.md),
[ADR-0102](0102-gcloud-cli-and-ephemeral-spot-vm-benchmark.md),
[ADR-0104](0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md)

## Context

Following `ADR-0104`, five operational, cost, governance, and domain-adaptation
gaps required tightening before scaling Stage `B1`–`B5` sprints and post-v1
(`v2`–`v4`) continuous evolution:

1. **Tighter `<= 3 min` (`180s`) fast-feedback target and Dell host safety:**
   Under `ADR-0104`, the warning threshold sat at `240s` and `PITest` Spot shards
   packed `4`–`6` modules per VM, leaving minimal headroom beneath the `300s`
   hard `BLOCK_BUDGET_EXCEEDED` ceiling. Shrinking each `32-vCPU` shard to
   `<= 2–3` backend modules and setting the warning/auto-split trigger at `180s`
   keeps every parallel wave around `~60–110s` with zero serial waves. On the
   Dell host, local heavy suites such as `StrykerJS` (observed at `> 5m 49s`
   locally) exceed `180s`, and overlapping heavy test or build processes from
   parallel subagents risk OOMing the Dell host unless `> 3 min` test types move
   permanently to Spot VMs and remaining `<= 3 min` Dell heavy runs serialize
   under a single host lock.
2. **Bounded `<= €50 / month` GCP spend:** Horizontal parallel Spot VMs
   (`N = 1..6`) risk unnecessary persistent-disk storage charges if every
   shard keeps an `80 GB` `pd-balanced` disk, and lack a hard local monthly
   spend guard plus GCP Billing Budget Alert to guarantee spend stays strictly
   at or below `€50/month`.
3. **Uniform `5-minute` (`300s`) watchdogs and `10-minute` Spot cap:** Some
   agent watchdogs still allowed `15m` (`900s`) hangs while `ADR-0104` left
   GCP `--max-run-duration` at `15m`. Aligning every agent subagent watchdog
   and idle-shutdown trigger to `<= 5 min` (`300s`) and capping Spot
   `--max-run-duration` at `10m` eliminates multi-minute stalls and runaway
   compute.
4. **Cross-agent `>= 5` subagent enforcement:** `AGENTS.md` alone does not
   automatically govern Claude Code or OpenAI Codex sessions unless root
   `CLAUDE.md` and `CODEX.md` mirror it, and an advisory `>= 5` subagent rule
   remains bypassable unless `tools/hooks/review-receipt.sh` verifies `>= 5`
   distinct session IDs on every commit receipt.
5. **Search-model adaptation to Google updates inside internal linking:**
   [Part 21](../spec/21-search-model.md) trains post-update models and emits
   `signal-weights.updated`, while [Part 25](../spec/25-module-topology-and-drift-control.md)
   previously omitted a direct dependency from Layer 4 `linkmethods` onto Layer
   3 `searchmodel` (`searchmodel -> linkmethods` data flow). Without an
   acyclic `searchmodel -> linkmethods` edge and a bounded, shadow-validated
   `LinkAdaptationProfile` contract, internal-linking families cannot adapt
   bounded multipliers to observed Google update feature-importance shifts and
   placed-link uplift/decay without breaking [ADR-0017](../adr/0017-method-catalog-approval-and-balance.md)
   balance caps or [ADR-0020](../adr/0020-search-model-decisions.md) zero-freeze
   placement.

## Decision

All canonical settings introduced below are registered in
[Part 27](../spec/27-configuration-registry.md) as the single source of truth
(R14).

### 1. Universal `<= 3 min` (`180s`) Target & `<= 5 min` (`300s`) Hard Cap (Zero Serial Waves)

* Tighten the **test and CI execution placement** target/warning and auto-split
  trigger from `240s` to **`180s` (`3 min`, `gates.block.target_seconds`)** while
  keeping the hard `BLOCK_BUDGET_EXCEEDED` failure ceiling at **`300s` (`5 min`,
  `gates.block.hard_cap_seconds`)** across both the Dell host and the horizontal
  parallel `N = 1..6` `32-vCPU` Spot VM fleet (with **zero serial waves**). This
  budget governs **test execution** (including heavy tests) and CI suite
  placement so test runs finish in `<= 3 min` target (`< 5 min` hard cap) via
  persistent warm Spot caches paired with multi-core × multi-threaded
  execution, **never** mandatory core reviews (`code`, `performance`,
  `architecture`, `security`, `tdd`, `observability`, `qa`, `docs`,
  `maintainability`, `jit-tests`, `adversarial`), domain reviews, agent
  thinking, coding, or writing documentation.
* Size every `32-vCPU` Spot VM `PITest` and integration shard to **`<= 2–3`
  backend modules per VM** (`~60–110s` typical wall-clock per shard), instead of
  `4`–`6` modules per VM.
* Any shard or block exceeding `gates.block.target_seconds` (`180s`) emits a
  budget warning and triggers automatic horizontal shard splitting on the next
  plan; any shard or block reaching `gates.block.hard_cap_seconds` (`300s`)
  fails immediately with `BLOCK_BUDGET_EXCEEDED`, triggers all four `ADR-0104`
  failure sinks (live `aegis` / pre-`B4` spool, redacted `[P0]` GitHub issue,
  and `ADR-0100` `status.json` block), and blocks commits/pushes/releases until
  re-sharded or optimized and re-run green.
* **Automatic `> 3 min` (`180s`) Dell-to-Spot test-type promotion:** Any test
  type that fails to finish in `<= 3 min` (`180s`) on the Dell host (`StrykerJS`
  (observed at `> 5m 49s` locally), multi-module or full-backend `PITest`, full
  `mutate-hooks.sh`, `Infection` PHP mutation, `Testcontainers`, `Playwright`,
  `Jazzer`, and `Gatling`) **permanently runs on the `32-vCPU` / `64 GB` Spot
  VM fleet** (`<= 3 min` SLA, `<= €50/mo` `spot.cost.monthly_cap_eur`,
  `TERMINATED` on exit) rather than on the Dell host. The Dell host keeps ONLY
  `<= 3 min` checks (plus emergency offline fallback if the `€45/mo`
  `spot.cost.hard_cutoff_eur` cap hits). On `spot.cost.hard_cutoff_eur` Dell
  offline fallback, promoted heavy suites (`stryker --concurrency 2`,
  multi-module `PITest`, `Testcontainers`, full `mutate-hooks.sh`, etc.)
  shard into `<= 300s` per-target/per-module blocks executed sequentially under
  `flock /srv/data/meanders/locks/dell-heavy-test.lock` inside Tier 3's
  45-minute Dell fallback window (or the `resources.test_stage_ceiling_gb`
  weekend-stage window) so throttled fallback runs never trigger a false
  `BLOCK_BUDGET_EXCEEDED` deadlock.
* **Verified `32-vCPU` multi-core and multi-threaded defaults (on `>= 32 GiB` Spot VMs):**
  * **Java JUnit 5:** `testForks = 4` JVMs × `junitThreads = 8` threads per JVM
    = **`32` concurrent threads** (`chaosTest` and stateful tests remain
    `@Execution(SAME_THREAD)` protected).
  * **Java PITest:** **`32` threads** (`pitestThreads = 32` on `>= 32 GiB`).
  * **StrykerJS:** **`--concurrency 24`** on `32-vCPU` Spot VM (`> 3 min`
    promoted off Dell; offline Dell fallback capped at `--concurrency 2`).
  * **Shell `mutate-hooks.sh`:** **`--jobs 32`** parallel scratch sandboxes
    (`> 3 min` promoted off Dell).
  * **Vitest / Angular / PHP / Playwright:** Vitest `--maxWorkers=32`,
    Infection `--threads=32`, and Playwright `--workers=16` on `32-vCPU` Spot
    VMs.
* **Dell single-heavy-test lock (`/srv/data/meanders/locks/dell-heavy-test.lock`):**
  Parallel subagents run code/doc edits and reviews simultaneously, while ANY
  `<= 3 min` local heavy test or build suite running on Dell (`./gradlew`
  single-module checks, `vitest`, scoped `mutate-hooks.sh`, `run-all.sh`,
  `infer`, `dagger`) and any promoted suite executing on Dell strictly under
  `spot.cost.hard_cutoff_eur` offline fallback (`stryker --concurrency 2`,
  `Testcontainers`, full `mutate-hooks.sh`) MUST execute one at a time under
  `flock /srv/data/meanders/locks/dell-heavy-test.lock` (using an inherited lock
  FD or `MEANDERS_DELL_HEAVY_LOCK_HELD=1` re-entrancy guard in wrapper scripts
  so outer orchestrators like `dagger` or `run-all.sh` do not self-deadlock on
  inner tools, and stopping Gradle daemons after runs) so parallel subagents
  never run overlapping heavy test processes or OOM the Dell host.
* **Dell-Lock Non-Blocking Overflow (`flock -n` -> Spot VM):**
  * **Tiny checks (`< 30s`, for example `bash -n`, `markdownlint`, small script
    unit tests):** stay on Dell and bypass `dell-heavy-test.lock` (booting a
    stopped Spot VM + SSH is slower than running locally).
  * **Medium suites (`30s–180s`, for example Gradle `check`, single-module
    `PITest`, scoped `mutate-hooks.sh`, Meta Infer, `vitest`):** check
    `MEANDERS_DELL_HEAVY_LOCK_HELD=1` / inherited FD **before** `flock -n` (so
    nested inner tools stay on Dell). Dell-only tasks (`B1-19`, `B4-27`,
    Runbooks 1–12, `ADR-0019` secret tasks) are exempt from overflow and wait on
    blocking `flock`. Otherwise acquire `dell-heavy-test.lock` with `flock -n`:
    run on Dell (`€0`) if free; if busy below `spot.cost.hard_cutoff_eur`,
    **overflow immediately** onto the horizontal `32-vCPU` Spot fleet
    (`tools/ci/run-spot-gate.sh`, routing concurrent overflows to `--auto-delete`
    `meanders-spot-shard-2..N` when `meanders-spot-bench` is busy so `EXIT`
    traps never stop an active primary run) instead of queueing on Dell, falling
    back to blocking `flock` only at `spot.cost.hard_cutoff_eur`.
  * **Heavy suites (`> 180s` on Dell: `StrykerJS`, multi-module/full `PITest`,
    full `mutate-hooks.sh`, `Infection`, `Testcontainers`, `Playwright`,
    `Jazzer`, `Gatling`):** always go straight to the Spot VM fleet without
    touching Dell's queue.

### 2. Hard `<= €50 / month` GCP Cost Cap

* Retain **only one** persistent `80 GB` `pd-balanced` warm-cache disk for the
  primary Spot VM (`meanders-spot-bench`, `TERMINATED` at `€0/hr` compute when
  idle) carrying the **Persistent Spot VM Cache Layout**:
  * `/var/cache/meanders/gradle`, `/var/cache/meanders/pitest`,
    `/var/cache/meanders/stryker`, `/var/cache/meanders/npm`,
    `/var/cache/meanders/composer`, `/var/cache/meanders/playwright`, and
    `/var/cache/meanders/infer` for warm build, mutation, browser, and static
    analysis caches.
  * `/var/lib/docker` holding pre-pulled container image layers for
    Testcontainers (`PostgreSQL 19`, `OpenSearch`, `Kafka`, `Valkey`), paired
    with Section 1's multi-core × multi-threaded defaults so even all heavy
    suites finish `< 5 min` (`<= 3m` target).
* Spawn all extra horizontal shard VMs (`meanders-spot-shard-2..N`) with
  `--auto-delete` ephemeral boot disks hydrated via warm repo/tarball caches
  from the primary cache/bucket or clean-room `git archive` snapshots and
  **destroyed immediately** on the `EXIT` trap via `gcloud compute instances
  delete --quiet`, leaving zero orphan disks or external IP charges.
* Maintain a local append-safe spend ledger at
  `/srv/data/meanders/logs/gcp-spend-YYYY-MM.json` guarded by `flock`:
  * **Soft warning (`spot.cost.soft_warn_eur`):** **`€35/mo`**: logs a
    budget warning and notifies the operator in status output.
  * **Hard local cutoff (`spot.cost.hard_cutoff_eur`):** **`€45/mo`**:
    leaves a `€5` safety buffer below the **`€50/mo`** cap
    (`spot.cost.monthly_cap_eur`); once reached, `tools/ci/run-spot-gate.sh`
    refuses further GCP Spot VM launches for the calendar month and
    **automatically falls back to the Dell offline runner**.
* Document the owner-authorized GCP Billing Budget Alert configured in GCP
  Billing at **`€50/mo`** with notification thresholds at **`50%`**,
  **`80%`**, **`90%`**, and **`100%`** (kept strictly outside the repository per
  `ADR-0019`, with zero real GCP project IDs or billing account IDs committed).

### 3. Universal `5-Minute` (`300s`) Watchdog & Auto-Shutdown Timers

* **No timeout on reviews, coding, thinking, or docs (`process.reviews_watchdog_seconds`):**
  The `<= 3 min` / `<= 5 min` (`300s`) test-budget rule applies **ONLY to test
  execution** (including heavy tests) and Spot VM idle shutdown, **NEVER** to
  mandatory core reviews (`code`, `performance`, `architecture`, `security`,
  `tdd`, `observability`, `qa`, `docs`, `maintainability`, `jit-tests`,
  `adversarial`), domain reviews, coding, or documentation. Agents take whatever
  time they need to engineer 100% quality code, specifications, and reviews.
* **Universal `<= 5 min` (`300s`) Reviews & Subagent Watchdogs:** Register
  **`process.reviews_watchdog_seconds`** (`300s` default, range `60..300`)
  alongside `process.subagent_watchdog_seconds` (`300s` default, range
  `60..300`) across Gemini (Antigravity), Claude Code, and Codex as a
  **strictly non-destructive `<= 5 min` liveness poll** monitoring all active
  review and worker subagents:
  * Every `<= 5 min`, the orchestrator checks whether each active review or
    worker subagent has finished or is still making live progress.
  * If healthy and progressing, re-arm the watchdog cleanly with zero forced
    completion deadline or abort.
  * Nudge via `send_message` or respawn **only** if a subagent is stuck,
    stalled, or errored so no review or worker subagent ever hangs indefinitely.
  * `15m` (`900s`) watchdogs remain forbidden.
* Standardize all four Spot VM auto-shutdown layers (amending `ADR-0102` and
  `ADR-0104`):
  * **Layer 1 (`EXIT` trap):** Immediate `gcloud compute instances stop` on
    the primary warm-cache VM (`meanders-spot-bench*`) and immediate
    `gcloud compute instances delete` on ephemeral shard VMs
    (`meanders-spot-shard-2..N`) on every normal or error exit path.
  * **Layer 2 (In-VM idle timer):** `meanders-idle-shutdown.timer` checks every
    `1m` and shuts down at **`5 min` idle** (`spot.idle_shutdown_minutes`).
  * **Layer 3 (Dell host reaper):** `meanders-spot-reaper.timer` sweeps every
    **`2 min`** (`spot.reaper_sweep_minutes`), stopping the primary VM or
    deleting ephemeral shard VMs whenever idle **`>= 5 min`** or running
    **`>= 10 min`** total uptime.
  * **Layer 4 (GCP Spot provisioning cap):** Tighten GCP Spot provisioning
    flags to `--max-run-duration=10m` (`spot.max_run_minutes`, lowered from
    `15m` in `ADR-0104`), pairing `--instance-termination-action=STOP` on the
    primary warm-cache VM (`meanders-spot-bench*`) with
    `--instance-termination-action=DELETE` on ephemeral shard VMs
    (`meanders-spot-shard-2..N`) so `--auto-delete` boot disks are purged
    immediately even if a shard hits `10m` before `EXIT`-trap cleanup.

### 4. Hard-Enforced `>= 5` Subagents Per Task Across Gemini, Claude Code, and Codex

* Add root [`CLAUDE.md`](../../CLAUDE.md) (Claude Code) and
  [`CODEX.md`](../../CODEX.md) (OpenAI Codex) mirroring
  [`AGENTS.md`](../../AGENTS.md) so all three agent runtimes enforce identical
  rules: `>= 5` distinct non-overlapping subagents per task, `<= 5-min`
  (`300s`) watchdogs, `<= 3-min` (`180s`) warn/auto-split target and `<= 5-min`
  (`300s`) hard `BLOCK_BUDGET_EXCEEDED` cap, automatic `> 3-min` Dell-to-Spot
  test-type promotion, serialized Dell heavy tests under
  `flock /srv/data/meanders/locks/dell-heavy-test.lock`, `<= €50/mo` GCP cost
  guard, Meta Infer `Pulse` + `RacerD`, locked Guava/AssertJ/Chaos Monkey
  gates, 11 core reviews (including `jit-tests` from `GATE_VERSION` `0.10.0`),
  zero-skip `GanitEvolve` Mode A/B, Aegis lessons/blocking, plain-English owner
  communication, and `ADR-0019` privacy placeholders.
* Require `tools/hooks/review-receipt.sh` (from `GATE_VERSION` `0.10.0` onward,
  landing under `Owner-Approval: ADR-0105` per readiness rule R11) to verify
  **`>= 5` distinct session IDs** (`process.min_subagents_per_task`) across
  `author_session` and the recorded review verdicts (`code`, `performance`,
  `architecture`, `security`, `tdd`, `observability`, `qa`, `documentation`,
  `maintainability`, `jit-tests`, `adversarial`, plus required domain reviews)
  so no agent (Gemini, Claude Code, or Codex) can commit with fewer than 5
  distinct subagent sessions.

### 5. Search Model -> Internal Linking Adaptation to Google Updates

* **Acyclic Part 25 Topology Edge (`searchmodel -> linkmethods`):**
  * Update [Part 25](../spec/25-module-topology-and-drift-control.md) to add
    the Layer 3 -> Layer 4 edge `searchmodel -> linkmethods`: Layer 4
    `linkmethods` is permitted to depend on Layer 3 `searchmodel` immutable
    contracts/snapshots (`LinkAdaptationProfile`), preserving strict
    topological ordering (`Layer 3 -> Layer 4 -> Layer 5`) and the acyclic DAG
    (`retrieval/knowledge/searchmodel -> linkmethods -> ranking`).
  * Require matching updates to
    [`backend/src/test/java/org/meanders/Part25Topology.java`](../../backend/src/test/java/org/meanders/Part25Topology.java)
    and the `org.meanders.linkmethods` `package-info.java` in the subsequent
    Stage `B3` code PR.
* **Additive `signal-weights.updated` Schema & `LinkAdaptationProfile` Contract:**
  * Extend the `signal-weights.updated` Kafka event schema additively (new
    `schemaVersion`, backward-compatible consumers) and update
    [Part 21](../spec/21-search-model.md), [Part 7](../spec/07-methods-framework.md),
    [Part 8](../spec/08-ranking-learning-evaluation.md), and
    [Part 29](../spec/29-test-strategy.md) with an immutable `searchmodel.api` /
    `searchmodel.events` record `LinkAdaptationProfile` (mapped into `kernel`
    snapshots where required by stateless `linkmethods`) containing:
    * `updateState` enum: `PRE_ANNOUNCED`, `ROLLING_OUT`, `COMPLETE`, or
      `UNCONFIRMED`.
    * TreeSHAP feature-importance deltas measured across settled Google update
      windows (`Part 21`).
    * Placed-link uplift and decay signals segmented by topic cluster and
      anchor/placement family.
    * Bounded per-family / per-cluster weight multipliers strictly clamped to
      `[search_model.link_adaptation.min_multiplier,
      search_model.link_adaptation.max_multiplier]` with per-cycle step delta
      capped at `search_model.link_adaptation.max_step_delta`.
* **Safety, Balance, and Zero-Freeze Invariants:**
  * Every adapted multiplier respects `M1` and `M5` hard vetoes and
    [ADR-0017](../adr/0017-method-catalog-approval-and-balance.md) method
    floor, ceiling, and share caps (no method can ever be switched off or
    starved below its minimum share).
  * Candidates must run in shadow mode and pass forward-in-time holdout
    validation on `nDCG@10` and `Precision@6` ([ADR-0003](../adr/0003-interim-ranking-gate-and-agent-labeling.md)
    floors and no-worse gate) before publication, with automatic `M1.3`
    rollback and one-click owner rollback on metric degradation.
  * Per [ADR-0020](../adr/0020-search-model-decisions.md), Google core and
    spam updates **never pause internal-link placement or tuning**; update
    windows only flag rows for training/lift isolation and drive bounded
    post-settling adaptation.

## Alternatives considered

* **Keep `240s` warning and `4`–`6` modules per Spot shard:** Rejected; leaves
  too little margin under `300s` `BLOCK_BUDGET_EXCEEDED` as Stage `B2`–`B3`
  modules grow.
* **Keep `> 3 min` mutation/integration suites or concurrent heavy runs on Dell:**
  Rejected; local `StrykerJS` (`> 5m 49s`) exceeds the `<= 3 min` feedback
  target and overlapping heavy suites from parallel subagents risk OOMing the
  Dell host, whereas permanent Spot promotion plus
  `flock /srv/data/meanders/locks/dell-heavy-test.lock` keeps Dell fast and
  memory-safe.
* **Give every parallel Spot shard a persistent `80 GB` disk or rely only on
  GCP billing emails:** Rejected; persistent disks across `6` shards burn
  monthly storage quota even while `TERMINATED`, and billing emails arrive too
  late without a local `flock`-guarded `€45/mo` cutoff and Dell fallback.
* **Keep `>= 5` subagents as prose-only guidance in `AGENTS.md`:** Rejected;
  Claude Code and Codex read `CLAUDE.md` / `CODEX.md`, and without receipt
  enforcement in `review-receipt.sh` agents could collapse reviews into fewer
  than 5 sessions.
* **Route `searchmodel` adaptation exclusively through `ranking` without
  `searchmodel -> linkmethods`:** Rejected; `linkmethods` families (anchor,
  placement, cluster, and uplift-sensitive link selection) need direct access
  to `LinkAdaptationProfile` topic-cluster and anchor-family multipliers while
  keeping `linkmethods` stateless and pure via immutable snapshots.

## Consequences

* **Easier:** Heavy CI waves consistently finish in `~60–110s` (`<= 180s`
  target) with zero serial waves; `> 3 min` heavy suites run permanently on the
  `32-vCPU` Spot fleet while Dell keeps only `<= 3 min` checks serialized cleanly
  under `flock`; monthly GCP spend stays deterministically capped under
  `€50/mo` with automatic Dell fallback at `€45/mo`; Gemini, Claude Code, and
  Codex share identical, hook-verified multi-agent rules; and internal-linking
  families adapt safely to Google updates via bounded, shadow-validated
  `LinkAdaptationProfile` signals.
* **Harder:** Parallel `32-vCPU` shard runs must spin up ephemeral `--auto-delete`
  shards (`2..N`) cleanly within the `EXIT` trap; every local heavy run on Dell
  must wrap in `flock /srv/data/meanders/locks/dell-heavy-test.lock` (capping
  fallback `stryker --concurrency 2` and stopping Gradle daemons after runs);
  every commit under `GATE_VERSION` `0.10.0+` must record at least `5` distinct
  session IDs in its review receipt; and `searchmodel` / `linkmethods` contract
  tests must verify schema compatibility, multiplier clamps, shadow holdout
  gating, and `M1.3` rollback.
* **To revisit:** Revisit `spot.cost.monthly_cap_eur` (`€50/mo`) and shard
  counts (`N <= 6`) if post-v1 (`v3`–`v4`) load suites exceed `€45/mo` before
  month-end, and review `search_model.link_adaptation.*` bounds once Stage
  `B3`–`B5` post-update evaluation telemetry accumulates.
