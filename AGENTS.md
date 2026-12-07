# Agent rules for Meanders

These rules apply to every agent that works in this repository (Claude Code,
Antigravity and others). The source of truth is `docs/spec/` (Parts 1 to 34 and
Appendix A) plus accepted ADRs in `docs/adr/`, which supersede
`docs/handoff-brief.md` where they differ.

## Rules

1. Specification first, with no exceptions (ADR-0031, ADR-0090). Write or edit
   no code, hook or skill unless what it implements has a specification section,
   documentation, listed test cases and listed edge cases, and its specification
   has zero open questions, conflicts, duplications and overlaps. No specs,
   docs, test cases or edge cases means no code. Hook files and skills are
   included, and still need the owner's approval (`Owner-Approval: ADR-NNNN`).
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
   pipelines, or runtime services. Narrow host-only exception: the official
   standalone AWS CLI v2 binary is permitted strictly as a host-side operator
   CLI under `/srv/data/meanders/tools/aws-cli` with AWS config/cache on
   `/srv/data` (`ADR-0107`), paired with the standalone Go binary `s5cmd`
   inside CodeBuild containers. WSL is allowed only as the backend of Docker
   Desktop on a Windows host that the owner sets up (`ADR-0023`). Agents never
   invoke `wsl` directly. Narrow host-only exception: the open-source
   OpenEvolve framework (Python 3.10+, Apache-2.0) is permitted strictly as a
   host-side operator tool under `/srv/data/meanders/tools/openevolve` with
   workspaces on `/srv/data` (`ADR-0111`).
5. Keep every cache, temp file and package store on `/srv/data`. Run
   `source ~/.bashrc` if the cache variables are missing.
6. Never run the SEO autopilot, connect SEO connectors or edit the live
   ledger.
7. Code files have at most 300 lines per class (400 lines for non-class scripts,
   80 characters per line, cyclomatic complexity <= 10, <= 5 method params;
   ADR-0069). Documentation has no limit. Agent changes stay focused on one
   vertical task (`> 400` non-test changed lines flagged for splitting).
   Anti-cheating gates ban `@Disabled`, `@Ignore`, empty `catch`, `Thread.sleep`
   in tests, `// CHECKSTYLE:OFF`, unapproved `@SuppressWarnings`, and mocking
   PostgreSQL/Flyway/OpenSearch (use Testcontainers + WireMock). Enforce
   `@NullMarked` + NullAway, validated value records, sealed interfaces with
   exhaustive `switch`, schema-first jOOQ/DTO codegen, locked dependencies
   (owner approval for bumps), and canonical exemplar files (established in the
   first vertical slice). Every agent MUST orchestrate at least **2 distinct
   subagents per task** (`process.min_subagents_per_task`, `ADR-0109`) with
   non-overlapping roles (for example: `1. Author / Implementation Worker` +
   `2. Independent Review & Adversarial Reviewer` with a distinct session ID,
   plus optional sequential specialist or helper workers), enforce the hard
   **max 2 running subagents at a time** cap
   (`process.max_concurrent_subagents`, counting the active orchestrator/worker
   plus any active nested, worker, or review subagent: `1` active
   orchestrator/worker + `<= 1` active reviewer/helper at a time, running
   additional reviewers sequentially one at a time so zero reviews are ever
   skipped), run the mandatory **Reviews &
   Subagent Watchdog** (`<= 5 min` / `300s`, `process.reviews_watchdog_seconds`
   and `process.subagent_watchdog_seconds`, never `15m`/`900s`) **strictly as a
   non-destructive liveness poll across all active core review subagents,
   domain review subagents, and worker subagents (re-arm if healthy, nudge via
   `send_message` or respawn only if stuck, stalled, or errored so no review or
   subagent ever hangs; zero timeout on mandatory core reviews, domain reviews,
   coding, thinking, or docs; core reviews and domain reviews are NEVER skipped
   (not even on a quota stop; wait or switch models instead))**, verify
   `>= 2` distinct session IDs across `author_session` and path-required review
   verdicts in `review-receipt.sh` (`GATE_VERSION` `0.10.0+`, `ADR-0109`),
   never let two subagents edit the same file concurrently (`ADR-0104`,
   `ADR-0105`, `ADR-0108`, `ADR-0109`), and
   keep code/doc edits and reviews parallel while serializing any local Dell
   heavy test or build suite under
   `flock /srv/data/meanders/locks/dell-heavy-test.lock` (Rule 9).
8. Nothing is hardcoded. Record each significant decision as an ADR in
   `docs/adr/`. Cite canonical settings from Part 27 without restating defaults
   or limits outside their owning part (ADR-0074, R14).
9. Fix failed quality gates and heavy-run blocks (ADR-0032, ADR-0100). Until
   `aegis` ships in Stage B4 (ADR-0089), use the latest gate results,
   `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}`,
   and GitHub Issues. At the start of every session, before every push and in
   the middle of a task when asked, check Aegis (or latest gate results and
   GitHub Issues) for failures and open P0 and P1 issues, and fix them before
   new work. Under ADR-0100 (`GATE_VERSION` `0.9.0`), ADR-0104, and ADR-0107,
   **any failed heavy run, CodeBuild/Dell `BLOCK_BUDGET_EXCEEDED`, hung-test
   stall kill, or any unreviewed fault/finding flagged by a heavy run blocks
   ALL commits, pushes, and releases repo-wide with zero exceptions**
   (`check-heavy-gate.sh`) until fixed locally and re-run green (`status:
   "PASS"`, `open_faults: 0`, `unreviewed_findings: 0`) or explicitly cleared
   by a time-bound owner override (`ADR-0032`, never self-granted by any
   agent). Every failure, bug, defect, stall kill, or SLA breach reports
   atomically to live `aegis` (or
   `${MEANDERS_AEGIS_SPOOL_DIR:-/srv/data/meanders/aegis-spool}/defects.jsonl`
   in Stages `B1`–`B3`), a redacted deduplicated `[P0]` GitHub issue (label
   `codebuild` or `dell-ci`), and `status.json`. Offloaded cloud CI runs
   serverlessly on **AWS CodeBuild in `eu-west-1` (Ireland)**
   (`BUILD_GENERAL1_2XLARGE`: `72 vCPUs`, `144 GiB RAM`, `824 GB NVMe SSD`,
   `€0/hr` idle, plus per-second `BUILD_LAMBDA_10GB` for docs-only pushes;
   `tools/ci/buildspec.yml`, `tools/ci/aws-codebuild-stack.yml`,
   `tools/ci/Dockerfile.codebuild`; 3-layer warm cache: pre-baked `{ECR_REGISTRY}`
   image, CodeBuild native `S3` cache (`caches/cb-native`) + `824 GB` NVMe
   scratch, and `s5cmd` + Gradle S3 remote cache in
   `{CODEBUILD_BUCKET}` + `{ECR_REGISTRY}` Testcontainers pull-through cache +
   S3 incremental mutation + auto-cancel superseded builds + JUnit/JaCoCo
   Report Groups + `codebuild-tests-run` / `batch.build-fanout` dynamic
   splitting at `codebuild.shard.max_modules_per_build`; `ADR-0107`). Global
   test-execution SLA uses `<= 15m` (`900s`) warn/auto-split
   (`gates.block.target_seconds`) and `<= 30m` (`1800s`) hard
   `BLOCK_BUDGET_EXCEEDED` (`gates.block.hard_cap_seconds`, letting the build
   finish cleanly inside `codebuild.kill_timeout_minutes` `45m` so caches and
   reports save before failing the SLA gate; applying **ONLY to test
   execution and NEVER to mandatory core reviews, domain reviews, coding, or
   docs**), guarded by a `5m` no-progress hung-test stall killer
   (`codebuild.stall_kill_minutes`), **immediate post-upload daemon stop**
   (`./gradlew --stop` so a 2-min warm run bills 2 min), and **full
   defect-capture mode** (`batch.fast-fail: false`, Gradle `--continue`,
   full-run mutation listing every surviving mutant, and all parallel stacks
   finishing in one pass). Dual spend stop caps monthly AWS spend at `<= €50/mo`
   (`codebuild.cost.monthly_cap_eur` with AWS Budgets 95% IAM
   `codebuild:StartBuild*` deny; local ledger `€35` soft warn / `€45` hard
   cutoff -> Dell fallback). Dell downloads compact reports/logs only into
   `/srv/data/meanders/ci-artifacts/<build-id>/`, pruned on every
   `run-codebuild-gate.sh` run and daily via `meanders-ci-prune.timer`
   (`codebuild.artifact_retention_days` `7` days and
   `codebuild.dell_artifact_cap_gb` `2` GB). **Automatic `> 3 min` (`180s`)
   Dell-to-CodeBuild test-type promotion:** any test type failing `<= 3m` on
   Dell (`StrykerJS`, multi-module/full-backend `PITest`, full
   `mutate-hooks.sh`, `Infection`, `Testcontainers`, `Playwright`, `Jazzer`,
   `Gatling`) permanently runs on AWS CodeBuild `BUILD_GENERAL1_2XLARGE` with
   dynamic `100%` CPU / `85–90%` RAM sizing (Java JUnit `9 × 8 = 72` threads
   with `chaosTest`/stateful `@Execution(SAME_THREAD)` protection,
   `pitestThreads = 72`, Stryker `--concurrency 48..64`, Vitest/Infection/shell
   `72` workers, Playwright `32..48` workers); Dell keeps ONLY `<= 3 min`
   checks (plus emergency offline fallback under blocking `flock` if
   `codebuild.cost.hard_cutoff_eur` hits). **Dell single-heavy-test lock
   (`/srv/data/meanders/locks/dell-heavy-test.lock`) and `flock -n` CodeBuild
   overflow:** parallel subagents edit docs/code and review simultaneously;
   tiny `< 30s` checks bypass the lock on Dell; medium `30s–180s` suites
   (`./gradlew`, `vitest`, scoped `mutate-hooks.sh`, `run-all.sh`, `infer`,
   `dagger`) check `MEANDERS_DELL_HEAVY_LOCK_HELD=1` / inherited FD **before**
   `flock -n` (Dell-only `B1-19`/`B4-27`/Runbooks/`ADR-0019` tasks and cutoff
   fallback wait on blocking `flock`), running on Dell (`€0`, stopping Gradle
   daemons after runs) if free or overflowing immediately to AWS CodeBuild
   (`tools/ci/run-codebuild-gate.sh`) if busy below
   `codebuild.cost.hard_cutoff_eur`; heavy `> 180s` suites go straight to AWS
   CodeBuild without touching Dell's queue. Never ignore, retry until green, or
   bypass a gate.
10. Everything passes at 100 percent: every unit, integration, E2E, smoke,
    contract, fuzzing, property-based test, code coverage, static-analysis,
    accessibility, and readiness gate, except mutation testing, which must
    pass at **90 percent** (`gates.mutation.min_score`, ADR-0098). If you
    believe the bar is not realistically reachable for the objective, say so
    with evidence. After at most 3 fix attempts you may ask the owner for a
    waiver. Only the owner grants one.
11. Use Aegis (ADR-0030). Read its lessons before work, report every failure
    and review finding to it, record the fix and the lesson, and do not repeat
    a recorded mistake. Aegis data never goes into the repository unredacted.
12. Remind the owner in chat about maintenance and quality assurance when the
    application is running, and whenever a scan, gate run or waiver is overdue
    (part 23).
13. Talk to the owner in basic, plain English, followed by simple plain-English
    examples. Avoid unnecessary jargon, and explain technical terms simply
    whenever you must use them.

## Mandatory reviews, review receipts, readiness, and OpenEvolve

All skills under `.claude/skills/` (the 29 review skills of `0.7.0`–`0.9.0` in
ADR-0037 and ADR-0095, expanded to 30 review skills / 31 skill directories with
the eleventh core review `jit-tests-review` upon `GATE_VERSION` `0.10.0` rollout
under `ADR-0104`, plus the `openevolve` skill in ADR-0111) are run autonomously by
**every agent** (Claude Code, Antigravity, and others); never ask the owner to
run them manually.

### 1. Reviews and diff-bound receipts (ADR-0039, ADR-0085, ADR-0095, ADR-0104, ADR-0109, ADR-0110)

Before every commit to `main`, including documentation commits, run all
mandatory core reviews in `.claude/skills/` (`code-review`,
`performance-review`, `architecture-review`, `security-review`, `tdd-review`,
`observability-review`, `qa-review`, `documentation-review`,
`maintainability-review`, plus `jit-tests-review` once `GATE_VERSION` `0.10.0`
is active under `Owner-Approval: ADR-0104`, and `adversarial-review`; with both
`code-review` and `qa-review` explicitly checking runtime errors and crash
paths per `ADR-0109`, and `tdd-review` explicitly checking hermetic, realistic
and schema-aligned, deterministic, and redacted test fixtures per `ADR-0110`)
plus every path-required domain review reported by:

```bash
bash tools/hooks/review-receipt.sh required --domain-only
```

The adversarial review **must** run in an independent subagent that did not
write the change (distinct session ID), and from `GATE_VERSION` `0.10.0`
onward `tools/hooks/review-receipt.sh` enforces **`>= 2` distinct session IDs**
(`process.min_subagents_per_task`, `ADR-0109`) across `author_session` and all
path-required recorded review verdicts (keeping at most `2` concurrent running
subagents total per `process.max_concurrent_subagents`: `1` active
orchestrator/worker + `<= 1` active reviewer/helper at a time, running
additional reviewers sequentially one at a time with zero skipping). Record
every PASS verdict into the diff-bound receipt on
`/srv/data/meanders/review-receipts/` before committing:

```bash
bash tools/hooks/review-receipt.sh init --author-session "<author-session-id>"
bash tools/hooks/review-receipt.sh record --skill "<name>" --verdict PASS --session "<session-id>"
```

When amending your own unpushed commit, set `MEANDERS_AMEND=1` for both the
receipt commands and `git commit --amend`.

### 2. Specification readiness trailers (ADR-0042, Part 23)

Every commit touching code, tests, hooks, skills, `pipeline/`, or `lefthook*`
must also satisfy readiness rules R7–R11:

* Include `Spec: REQ-<id>[,REQ-<id>...]` naming active, approved requirements.
* Annotate every staged code file with the exact comment marker (`// REQ: ...`
  in `.java`, `.ts`, `.tsx`, `.php`, `.gradle`, `.kts`; `# REQ: ...` in `.sh`,
  `.yml`, `.yaml`, `.rego`, `Dockerfile*`, `GATE_VERSION`; `-- REQ: ...` in
  `.sql`; `/* REQ: ... */` in `.css`).
* Annotate at least one existing test file for every cited requirement (R9).
* Update the `Code` cell (no longer `none yet`) in the staged
  `docs/traceability/*.md` row in the same commit (R10).
* Any commit touching `tools/hooks/*`, `.claude/*`, `.githooks/*`, or
  `lefthook*` requires `Owner-Approval: ADR-<NNNN>` naming an already-accepted
  owner ADR (R11).

### 3. Zero-skip OpenEvolve for every coding task (ADR-0111, Part 24)

`OpenEvolve: skipped (plumbing)` is permanently retired and rejected. Every
code commit (`*.java`, `*.ts`, `*.tsx`, `*.php`, and `tools/hooks/**/*.sh`
excluding `tools/hooks/tests/*`) must run `OpenEvolve`, write
`${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/openevolve}/<run-id>/evidence.json`
matching `git write-tree`, and carry `OpenEvolve: <run-id>`. ADR-0111 records
the host-only Python 3.10+ exception; repository code, `tools/`, containers,
and runtime services stay 100% Python-free.

* **Mode A (`"mode": "standard"`, Standard Evolution):** Required for
  non-algorithmic code (DTOs, config beans, SQL migrations, layout, CRUD,
  hook/tooling scripts). Evaluates at least 2–3 distinct candidate
  implementations and proves F1–F6 and F8 (100 percent tests/coverage green,
  >= 90 percent mutation score per ADR-0098, reviews PASS, lessons checked,
  pre-flight mutants listed, winning candidate recorded).
* **Mode B (`"mode": "ultra"`):** Required automatically whenever the diff
  contains `// EVOLVE-BLOCK-START` or touches algorithmic paths (`ranking`,
  `retrieval`, `embedding`, `nlp`, `knowledge`, `linkgraph`, `searchmodel`,
  `contentmethods`, `linkmethods`, `meta`). Adds clean-room research (F10),
  multi-island evolution (F11), and locked holdout non-regression (F12).

### 4. Commit message format

```text
<type>(<scope>): <subject <= 72 chars>

<why this change exists>

Reviews: code,performance,architecture,security,tdd,observability,qa,docs,maintainability[,jit-tests],adversarial
Domain-Reviews: privacy-redaction,aegis-lessons[,<path-required domain skills>]
Spec: REQ-...                   # required for code/test/hook/skill commits
OpenEvolve: <run-id>           # required for code and hook script commits
Owner-Approval: ADR-<NNNN>      # required for hook/skill/lefthook commits
```

Include `jit-tests` in `Reviews:` from `GATE_VERSION` `0.10.0` onward
(`ADR-0104`). Historical commits stamped `commit@0.6.0` or earlier remain
verified against the 9-skill core set, and commits stamped `commit@0.7.0`
through `commit@0.9.0` remain verified against the 10-skill core set during
`verify-commit` (`ADR-0095`, `ADR-0104`).

The commit-msg hook appends `Gates-Passed: commit@<version>`,
`Review-Receipt: <patch-key>`, and `Review-Skills: ...`.

## Architecture and specification map (Parts 24 to 34)

Before writing code in any area, read its owning specification part:

* **Part 24 (`docs/spec/24-foresight-workflow.md`):** Zero-skip `OpenEvolve`
  Mode A/B and `evidence.json` schema (R13, ADR-0111).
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
  truth for all operational settings, 21-flag lifecycle metadata, and R14
  (cite setting names, never restate values outside owning parts; ADR-0074).
* **Part 28 (`docs/spec/28-failure-analysis.md`):** Unified error reporting
  pipeline (`DomainError -> Problem Details -> OTel -> IncidentKey -> Kafka ->
  Aegis`), Ed25519 signing (no HMAC), and all 20 integration failure contracts.
* **Part 29 (`docs/spec/29-test-strategy.md`):** Full Given/When/Then BDD
  scenarios for all 14 end-to-end journeys, mutation/fuzz targets, zero-skip
  DoD, and weekend stages S1–S6.
* **Part 30 (`docs/spec/30-observability-contract.md`):** Structured log/MDC
  fields, `IncidentKey`/`Redactor` contract, metrics, traces, probes, and JFR.
* **Part 31 (`docs/spec/31-runbooks.md`):** Twelve operational runbooks
  including Ed25519/KEK rotation (Runbook 10), Compose PC move with drive-UUID
  re-bind (Runbooks 4 & 11), and bulk URL migration + annual cold-OS bootstrap
  (Runbook 12).
* **Part 32 (`docs/spec/32-evolution-strategy.md`):** Expand/contract DB
  migrations, OpenSearch blue/green aliases, `modelhub` LoRA/base-model atomic
  pinning, Kafka/Temporal upcasters, `/api/v1` compatibility, and multi-site
  `site_id` / RLS rules for v2–v4 upgradability.
* **Part 33 (`docs/spec/33-build-order-and-maintenance.md`):** Unified build
  stage order `B0 -> B0.5 (Pipeline & Host Hardening: Dell toolchain, spikes,
  Tier 3 Dagger CI, path protection, R13/R14 CI) -> B1 -> B2 -> B3 -> B4 (with
  aegis) -> B5` (ADR-0089) and locked stack versions (ADR-0081).
* **Part 34 (`docs/spec/34-operating-profile-and-resource-budget.md`):** Memory
  budget proof under `resources.cap_gb`, `Heavy-JVM` and `Heavy-Native-AI`
  worker overrides, and Part 34's pure-native RSS cap (ADR-0087).
* **Ownership (`docs/ownership.md`):** Claim a module or area before editing.

## More rules from the brief

* Every module has a specification before it has code. A behavior change
  starts with a change to the specification.
* Methods inspired by patents or papers follow the clean-room rule: use the
  published idea only, never copy claims, code, formulas or wording, and
  record the source and a clean-room note.
* Unfinished features stay hidden behind feature flags (default `off`).
* Hooks are installed with `lefthook install`. The binary lives under
  `/srv/data/meanders/tools/node_modules/.bin/`. Run the install again after
  a fresh clone and confirm `.git/hooks/pre-commit` exists.
* Known limits: hooks cannot stop an agent from editing the hook files, so
  Tier 3 (the check after every push) is the real backstop. Never edit the
  hook files without the owner's approval (`Owner-Approval: ADR-NNNN`).
* Antigravity has no blocking hook. It follows these rules and runs the
  adversarial review with its own independent subagent.
* A finding is blocking when it states something false, contradicts the brief
  or an accepted ADR, or makes a common, plausible action fail.
* Never write the owner's site names or identifying details anywhere in the
  repository, in commits, in issues or in published pages. That covers
  domains, subdomains, other owned sites, hosting providers, audience
  countries, audience languages, the forum's topic list, and real AWS account
  IDs, S3 bucket names, or CodeBuild ARNs. Use placeholders such as
  `{SITE_DOMAIN}`, `{FORUM_ROOT}`, `{DATA_ROOT}`, `{BACKUP_HOST}`,
  `{AWS_ACCOUNT_ID}`, `{CODEBUILD_BUCKET}`, and `{ECR_REGISTRY}`. The real
  values live in encrypted settings outside the repository (ADR-0019).
