# OpenAI Codex rules for Meanders

These rules govern every OpenAI Codex session working in this repository and
maintain **strict 1:1 operational parity with [`AGENTS.md`](AGENTS.md)** (`ADR-0105`).
The source of truth is `docs/spec/` (Parts 1 to 34 and Appendix A) plus accepted
ADRs in `docs/adr/`, which supersede `docs/handoff-brief.md` where they differ.

## Rules

1. Specification first, with no exceptions (`ADR-0031`, `ADR-0090`). Write or
   edit no code, hook, or skill unless what it implements has a specification
   section, documentation, listed test cases, and listed edge cases, and its
   specification has zero open questions, conflicts, duplications, or overlaps.
   Hook files and skills are included and require `Owner-Approval: ADR-NNNN`.
2. Work directly on `main`. No branches and no pull requests. Run
   `git pull --rebase` before starting and before every push. Once
   `tools/hooks/auto-sync-github.sh` lands under `Owner-Approval: ADR-0104`,
   `post-commit` and `--release <tag>` fast-forward sync `main` and tags
   automatically (never `--force` or `--no-verify`, skipping under
   `MEANDERS_AUTO_SYNC=0`, CI, rebase/merge/cherry-pick, or non-`main`
   worktrees, and failing loudly if remote `origin/main` diverged).
3. Never force-push. Never use `--no-verify`, `--force`, `-f` on push, or any
   history rewrite of pushed commits. Hooks block these commands.
4. No Python, anywhere in repository code, scripts, Docker containers,
   pipelines, or runtime services. Narrow host-only exception: Google's
   official `gcloud` CLI (and its self-contained `bundled-python3-unix`) is
   permitted strictly as a host-side operator CLI under
   `/srv/data/meanders/tools/google-cloud-sdk` with `CLOUDSDK_CONFIG` on
   `/srv/data` (`ADR-0102`). WSL is allowed only as the backend of Docker
   Desktop on a Windows host that the owner sets up (`ADR-0023`). Agents never
   invoke `wsl` directly.
5. Keep every cache, temp file, and package store on `/srv/data`. Run
   `source ~/.bashrc` if the cache variables are missing.
6. Never run the SEO autopilot, connect SEO connectors, or edit the live
   ledger.
7. Code files have at most 300 lines per class (400 lines for non-class scripts,
   80 characters per line, cyclomatic complexity <= 10, <= 5 method params;
   `ADR-0069`). Documentation has no limit. Agent changes stay focused on one
   vertical task (`> 400` non-test changed lines flagged for splitting).
   Anti-cheating gates ban `@Disabled`, `@Ignore`, empty `catch`, `Thread.sleep`
   in tests, `// CHECKSTYLE:OFF`, unapproved `@SuppressWarnings`, and mocking
   PostgreSQL/Flyway/OpenSearch (use Testcontainers + WireMock). Enforce
   `@NullMarked` + NullAway, validated value records, sealed interfaces with
   exhaustive `switch`, schema-first jOOQ/DTO codegen, Meta Infer `v1.3.0`
   (`Pulse` + `RacerD` via `check-infer-racerd.sh`), locked dependencies
   including Google Guava `33.8.0-jre` + `guava-testlib`, AssertJ `3.27.7`, and
   Chaos Monkey `4.0.0` (`chaosTest` wired into `tasks.check`; `ADR-0104`), and
   canonical exemplar files. Every agent MUST orchestrate at least **5 distinct
   subagents per task** with non-overlapping roles (`1. Spec & Architecture
   Scout`, `2. Implementation / Candidate Worker`, `3. Test / Mutation /
   JIT-Tests Specialist`, `4. Core & Domain Review Panel`, `5. Independent
   Adversarial Reviewer` with distinct session ID, plus extra parallel workers
   on multi-module sprints), run the mandatory **Reviews & Subagent Watchdog**
   (`<= 5 min` / `300s`, `process.reviews_watchdog_seconds` and
   `process.subagent_watchdog_seconds`, never `15m`/`900s`) **strictly as a
   non-destructive liveness poll across all active review and worker subagents
   (re-arm if healthy, nudge via `send_message` or respawn only if stuck,
   stalled, or errored so no review or subagent ever hangs; zero timeout on
   mandatory core reviews, domain reviews, coding, thinking, or docs)**, verify
   `>= 5` distinct session IDs across `author_session` and review verdicts in
   `review-receipt.sh` (`GATE_VERSION` `0.10.0+`, `process.min_subagents_per_task`,
   `ADR-0105`), never let two subagents edit the same file concurrently
   (`ADR-0104`, `ADR-0105`), and keep code/doc edits and reviews parallel while
   serializing any local Dell heavy test or build suite under
   `flock /srv/data/meanders/locks/dell-heavy-test.lock` (Rule 9).
8. Nothing is hardcoded. Record each significant decision as an ADR in
   `docs/adr/`. Cite canonical settings from Part 27 without restating defaults
   or limits outside their owning part (`ADR-0074`, R14).
9. Fix failed quality gates and heavy-run blocks (`ADR-0032`, `ADR-0100`,
   `ADR-0104`, `ADR-0105`). Until `aegis` ships in Stage B4 (`ADR-0089`), use
   latest gate results,
   `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}`,
   and GitHub Issues. At session start, before every push, and mid-task when
   asked, check Aegis (or latest gate results and GitHub Issues) for failures
   and open P0/P1 issues, and fix them before new work. Any failed heavy run,
   Spot/Dell `BLOCK_BUDGET_EXCEEDED`, or unreviewed fault/finding blocks ALL
   commits, pushes, and releases repo-wide with zero exceptions
   (`check-heavy-gate.sh`) until fixed locally and re-run green (`status:
   "PASS"`, `open_faults: 0`, `unreviewed_findings: 0`) or cleared by a
   time-bound owner override (`ADR-0032`). Every failure, defect, or budget
   breach reports atomically to live `aegis` (or pre-`B4` spool
   `defects.jsonl`), a redacted deduplicated `[P0]` GitHub issue, and
   `status.json`. Heavy Spot VM suites run concurrently across a horizontal
   parallel fleet (`N = 1..6` simultaneous 32-vCPU Spot VMs, `<= 2–3` modules
   per shard, `<= 3m`/`180s` warn/auto-split test-execution target
   `gates.block.target_seconds` and `<= 5m`/`300s` hard `BLOCK_BUDGET_EXCEEDED`
   test-execution cap `gates.block.hard_cap_seconds` applying **ONLY to test
   execution (including heavy tests) and NEVER to mandatory core reviews, domain
   reviews, coding, or docs**, zero sequential waves, `5-min` liveness-only
   **Reviews & Subagent Watchdogs** (`process.reviews_watchdog_seconds` and
   `process.subagent_watchdog_seconds`) plus 4-layer Spot VM auto-shutdown
   timers with `5m` idle and `--max-run-duration=10m`, `<= €50/mo` GCP cost
   guard with `€35` warn / `€45` local cutoff -> Dell fallback, and 1 persistent
   `80 GB` disk on `meanders-spot-bench`
   (`/var/cache/meanders/{gradle,pitest,stryker,npm,composer,playwright,infer}`
   plus `/var/lib/docker` Testcontainers layers for `PG19`, `OpenSearch`,
   `Kafka`, `Valkey`) paired with `--auto-delete` ephemeral shards hydrated via
   warm repo/tarball caches; `ADR-0105`). **Automatic `> 3 min` (`180s`) Dell-to-Spot test-type
   promotion:** any test type that fails to finish in `<= 3 min` (`180s`) on
   the Dell host (`StrykerJS` (observed at `> 5m 49s` locally), multi-module
   or full-backend `PITest`, full `mutate-hooks.sh`, `Infection` PHP mutation,
   `Testcontainers`, `Playwright`, `Jazzer`, `Gatling`) permanently runs on the
   `32-vCPU` / `64 GB` Spot VM fleet (`<= 3 min` SLA, `<= €50/mo`
   `spot.cost.monthly_cap_eur`, `TERMINATED` on exit) rather than on the Dell
   host; Dell keeps ONLY `<= 3 min` checks (plus emergency offline fallback if
   the `€45/mo` `spot.cost.hard_cutoff_eur` cap hits, sharding promoted suites
   into `<= 300s` per-target/per-module blocks inside Tier 3's 45-minute Dell
   fallback window). **Verified `32-vCPU` multi-core/multi-threaded Spot VM
   defaults:** Java JUnit 5 `testForks = 4` JVMs × `junitThreads = 8` threads
   per JVM = `32` concurrent threads (`chaosTest` / stateful
   `@Execution(SAME_THREAD)` protected), Java `pitestThreads = 32`, `StrykerJS`
   `--concurrency 24`, shell `mutate-hooks.sh --jobs 32`, Vitest
   `--maxWorkers=32`, Infection `--threads=32`, and Playwright `--workers=16`.
   **Dell single-heavy-test lock
   (`/srv/data/meanders/locks/dell-heavy-test.lock`):** parallel subagents run
   code/doc edits and reviews simultaneously, while ANY `<= 3 min` local heavy
   test or build suite running on Dell (`./gradlew`, `vitest`, scoped
   `mutate-hooks.sh`, `run-all.sh`, `infer`, `dagger`) and any promoted suite
   running on Dell strictly under `spot.cost.hard_cutoff_eur` offline fallback
   (`stryker --concurrency 2`, `Testcontainers`, full `mutate-hooks.sh`) MUST
   execute one at a time under
   `flock /srv/data/meanders/locks/dell-heavy-test.lock` (with inherited FD /
   `MEANDERS_DELL_HEAVY_LOCK_HELD=1` re-entrancy guard in wrappers and stopping
   Gradle daemons after runs) so parallel subagents never run overlapping heavy
   test processes or OOM the Dell host. **Dell-Lock Non-Blocking Overflow
   (`flock -n` -> Spot VM):** tiny checks (`< 30s`, for example `bash -n`,
   `markdownlint`, small script tests) stay on Dell and bypass
   `dell-heavy-test.lock`; medium suites (`30s–180s`, for example Gradle
   `check`, single-module `PITest`, scoped `mutate-hooks.sh`, Meta Infer,
   `vitest`) check `MEANDERS_DELL_HEAVY_LOCK_HELD=1` / inherited FD **before**
   `flock -n` (Dell-only `B1-19`/`B4-27`/Runbooks/`ADR-0019` tasks wait on
   blocking `flock`), running on Dell (`€0`) if free or overflowing immediately
   onto `meanders-spot-bench` / `--auto-delete` `meanders-spot-shard-2..N`
   (`tools/ci/run-spot-gate.sh`, never stopping an active primary run) if busy
   below `spot.cost.hard_cutoff_eur` (blocking `flock` only at cutoff); heavy
   suites (`> 180s` on Dell) go straight to Spot without touching Dell's queue.
   Never ignore, retry until green, or bypass a gate.
10. Everything passes at 100 percent: every unit, integration, E2E, smoke,
    contract, fuzzing, property-based test, code coverage, static-analysis,
    accessibility, and readiness gate, except mutation testing, which passes at
    **90 percent** (`gates.mutation.min_score`, `ADR-0098`). After at most 3
    fix attempts you may ask the owner for a waiver. Only the owner grants one.
11. Use Aegis (`ADR-0030`). Read its lessons before work, report every failure
    and review finding to it, record the fix and the lesson, and do not repeat
    a recorded mistake. Aegis data never goes into the repository unredacted.
12. Remind the owner in chat about maintenance and quality assurance when the
    application is running, and whenever a scan, gate run, or waiver is overdue
    (Part 23).
13. Talk to the owner in basic, plain English, followed by simple plain-English
    examples. Avoid unnecessary jargon, and explain technical terms simply
    whenever you must use them.

## Mandatory reviews, review receipts, readiness, and GanitEvolve

All skills under `.claude/skills/` (`11` core reviews adding `jit-tests` in
`GATE_VERSION` `0.10.0` + `19` domain reviews + `ganitevolve` = `31` skill
directories; `ADR-0037`, `ADR-0038`, `ADR-0095`, `ADR-0104`) are run
autonomously by every agent; never ask the owner to run them manually.

### 1. Reviews and diff-bound receipts (ADR-0039, ADR-0085, ADR-0095, ADR-0104, ADR-0105)

Before every commit to `main`, including documentation commits, run all
mandatory core reviews (`code-review`, `performance-review`,
`architecture-review`, `security-review`, `tdd-review`,
`observability-review`, `qa-review`, `documentation-review`,
`maintainability-review`, `jit-tests-review` from `GATE_VERSION` `0.10.0`, and
`adversarial-review`) plus every path-required domain review reported by:

```bash
bash tools/hooks/review-receipt.sh required --domain-only
```

The adversarial review **must** run in an independent subagent that did not
write the change (distinct session ID), and from `GATE_VERSION` `0.10.0`
onward `tools/hooks/review-receipt.sh` enforces **`>= 5` distinct session IDs**
(`process.min_subagents_per_task`, `ADR-0105`) across `author_session` and all
recorded review verdicts. Record every PASS verdict into the diff-bound receipt
on `/srv/data/meanders/review-receipts/` before committing:

```bash
bash tools/hooks/review-receipt.sh init --author-session "<author-session-id>"
bash tools/hooks/review-receipt.sh record --skill "<name>" --verdict PASS --session "<session-id>"
```

When amending an unpushed commit, set `MEANDERS_AMEND=1` for both the receipt
commands and `git commit --amend`.

### 2. Specification readiness trailers (ADR-0042, Part 23)

Every commit touching code, tests, hooks, skills, `pipeline/`, or `lefthook*`
must satisfy readiness rules R7–R11:

* Include `Spec: REQ-<id>[,REQ-<id>...]` naming active, approved requirements.
* Annotate every staged code file with the exact comment marker (`// REQ: ...`,
  `# REQ: ...`, `-- REQ: ...`, or `/* REQ: ... */`).
* Annotate at least one existing test file for every cited requirement (R9).
* Update the `Code` cell in the staged `docs/traceability/*.md` row (R10).
* Any commit touching `tools/hooks/*`, `.claude/*`, `.githooks/*`, or
  `lefthook*` requires `Owner-Approval: ADR-<NNNN>` naming an already-accepted
  owner ADR (R11).

### 3. Zero-skip GanitEvolve for every coding task (ADR-0086, Part 24)

`GanitEvolve: skipped (plumbing)` is permanently retired and rejected. Every
code commit (`*.java`, `*.ts`, `*.tsx`, `*.php`, and `tools/hooks/**/*.sh`
excluding `tools/hooks/tests/*`) must run `GanitEvolve`, write
`${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/ganitevolve}/<run-id>/evidence.json`
matching `git write-tree`, and carry `GanitEvolve: <run-id>`:

* **Mode A (`"mode": "standard"`):** Non-algorithmic code (`>= 2–3` candidates,
  F1–F6 and F8: 100% tests/coverage, `>= 90%` mutation score, reviews PASS,
  lessons checked, pre-flight mutants, winning candidate).
* **Mode B (`"mode": "ultra"`):** Diffs with `// EVOLVE-BLOCK-START` or
  algorithmic paths (`ranking`, `retrieval`, `embedding`, `nlp`, `knowledge`,
  `linkgraph`, `searchmodel`, `contentmethods`, `linkmethods`, `meta`); adds
  clean-room research (F10), multi-island evolution (F11), and locked holdout
  non-regression (F12).

### 4. Commit message format

```text
<type>(<scope>): <subject <= 72 chars>

<why this change exists>

Reviews: code,performance,architecture,security,tdd,observability,qa,docs,maintainability[,jit-tests],adversarial
Domain-Reviews: privacy-redaction,aegis-lessons[,<path-required domain skills>]
Spec: REQ-...                   # required for code/test/hook/skill commits
GanitEvolve: <run-id>           # required for code and hook script commits
Owner-Approval: ADR-<NNNN>      # required for hook/skill/lefthook commits
```

Include `jit-tests` in `Reviews:` from `GATE_VERSION` `0.10.0` onward
(`ADR-0104`). The `commit-msg` hook appends `Gates-Passed: commit@<version>`,
`Review-Receipt: <patch-key>`, and `Review-Skills: ...`.

## Architecture and specification map (Parts 24 to 34)

Before writing code in any area, read its owning specification part:

* **Part 24 (`docs/spec/24-foresight-workflow.md`):** Zero-skip `GanitEvolve`
  Mode A/B and `evidence.json` schema (R13, `ADR-0086`).
* **Part 25 (`docs/spec/25-module-topology-and-drift-control.md`):** Canonical
  8-directory layout (`backend/`, `frontend/`, `xenforo/`, `pipeline/`,
  `compose/`, `contracts/`, `tools/`, `docs/`), base package `org.meanders`,
  acyclic 24-module + `kernel` DAG (`bridge -> ranking`, plus Layer 3 ->
  Layer 4 `searchmodel -> linkmethods` under `ADR-0105`), dedicated `outbox`
  schema, `modelhub` registry owner, and `observability` incident owner
  (`ADR-0088`, `ADR-0105`).
* **Part 26 (`docs/spec/26-idempotency-locking-and-state-machines.md`):**
  25-path idempotency matrix, Kafka `event_id` dedup, injected `Clock` / seeded
  random ban on static calls, `DerivationKey`, fencing tokens, and all 10
  mutable sealed lifecycles.
* **Part 27 (`docs/spec/27-configuration-registry.md`):** Single source of
  truth for all operational settings, feature-flag lifecycle metadata, and R14
  (`ADR-0074`).
* **Part 28 (`docs/spec/28-failure-analysis.md`):** Unified error reporting
  pipeline (`DomainError -> Problem Details -> OTel -> IncidentKey -> Kafka ->
  Aegis`), Ed25519 signing, and all 20 integration failure contracts.
* **Part 29 (`docs/spec/29-test-strategy.md`):** Full Given/When/Then BDD
  scenarios for all 14 journeys, mutation/fuzz targets, zero-skip DoD, and
  weekend stages S1–S6.
* **Part 30 (`docs/spec/30-observability-contract.md`):** Structured log/MDC
  fields, `IncidentKey`/`Redactor`, metrics, traces, probes, and JFR.
* **Part 31 (`docs/spec/31-runbooks.md`):** Twelve operational runbooks.
* **Part 32 (`docs/spec/32-evolution-strategy.md`):** Expand/contract DB
  migrations, OpenSearch blue/green aliases, `modelhub` atomic pinning,
  Kafka/Temporal upcasters, `/api/v1` compatibility, and multi-site `site_id` /
  RLS rules.
* **Part 33 (`docs/spec/33-build-order-and-maintenance.md`):** Unified build
  stage order `B0 -> B0.5 -> B1 -> B2 -> B3 -> B4 -> B5` (`ADR-0089`) and
  locked stack versions (`ADR-0081`).
* **Part 34 (`docs/spec/34-operating-profile-and-resource-budget.md`):** Memory
  budget proof under `resources.cap_gb` (`ADR-0087`).
* **Ownership (`docs/ownership.md`):** Claim a module or area before editing.

## More rules from the brief

* Every module has a specification before it has code.
* Methods inspired by patents or papers follow the clean-room rule.
* Unfinished features stay hidden behind feature flags (default `off`).
* Install hooks with `lefthook install` (`/srv/data/meanders/tools/node_modules/.bin/`)
  and confirm `.git/hooks/pre-commit` exists; never edit hook files without
  `Owner-Approval: ADR-NNNN`.
* A finding is blocking when it states something false, contradicts the brief
  or an accepted ADR, or makes a common, plausible action fail.
* Never write the owner's site names or identifying details anywhere in the
  repository, in commits, in issues, or in published pages (domains,
  subdomains, other owned sites, hosting providers, audience countries,
  audience languages, topic list, or real GCP project IDs). Use placeholders
  such as `{SITE_DOMAIN}`, `{FORUM_ROOT}`, `{DATA_ROOT}`, and `{BACKUP_HOST}`.
  Real values live in encrypted settings outside the repository (`ADR-0019`).
