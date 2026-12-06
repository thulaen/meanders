# ADR-0107: AWS CodeBuild in Ireland (`eu-west-1`) and full GCP removal

Status: Accepted
Date: 2026-12-06
Decided by: Owner (2026-12-06), who approved permanently removing all Google
Cloud Platform (GCP) Compute and Spot VM infrastructure, scripts, and CLI
tooling, and standardizing offloaded CI/CD and heavy test execution on AWS
CodeBuild in Ireland (`eu-west-1`) with `BUILD_GENERAL1_2XLARGE`, per-second
Lambda docs builds, all eight speed and enterprise accelerators, three-layer
warm caching, two-layer timeout and dual spend guards, and compact artifact
pruning.
Drafted by an agent.
Supersedes: [ADR-0102](0102-gcloud-cli-and-ephemeral-spot-vm-benchmark.md)
(fully); GCP/Spot VM sections and global `3m`/`5m` (`180s`/`300s`)
test-execution SLA (`gates.block.*`) of
[ADR-0104](0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md)
and
[ADR-0105](0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md)
Amends: [ADR-0023](0023-docker-compose-deployment.md),
[ADR-0026](0026-infrastructure-decisions.md),
[ADR-0033](0033-dagger-pipeline.md),
[ADR-0088](0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0100](0100-global-heavy-run-failure-and-fault-blocking.md)

## Context

In plain words: running heavy test suites on rented GCP Spot VMs meant managing
virtual machines, persistent disks, SSH transfers, idle timers, and a host
reaper timer on the Dell just to keep idle charges at zero. Even when stopped,
an 80 GB persistent disk still billed every month, and provisioning extra VM
shards added fragile lifecycle machinery.

Switching to serverless AWS CodeBuild in Ireland (`eu-west-1`) eliminates VM
management completely while doubling available burst compute per container to
`72 vCPUs`, `144 GiB RAM`, and `824 GB NVMe SSD` (`BUILD_GENERAL1_2XLARGE`).
CodeBuild bills strictly per build minute (`€0/hour` idle, zero stopped VM
disks), routes docs-only pushes to per-second Linux Lambda builds
(`BUILD_LAMBDA_10GB`), integrates natively with GitHub commit checks via
`tools/ci/buildspec.yml`, and stays inside the same `<= €50/month` budget cap
with both a local spend ledger and an automated AWS Budgets IAM deny action.

Example: when you push a backend change to GitHub, AWS CodeBuild starts a
pre-baked `72-vCPU` container in `eu-west-1`, runs backend, frontend, shell,
and Meta Infer suites in parallel using warm NVMe and S3 caches, posts green
or red checks directly on the GitHub commit, and shuts down immediately with
zero idle cost. When you push a docs-only edit, CodeBuild runs a fast
per-second Lambda container instead so the monthly budget stretches much
further.

## Decision

### 1. Full GCP removal and narrow Rule 4 host-only AWS CLI v2 exception

* **Permanent GCP teardown:** All GCP Compute Engine and Spot VM cloud
  resources (`meanders-spot-bench`, ephemeral `meanders-spot-shard-2..N`, and
  the `80 GB` persistent disk -> `€0.00/month`) are permanently deleted. The
  Dell host uninstalls the `gcloud` SDK and removes `meanders-spot-reaper.timer`
  and `meanders-spot-reaper.service`. All GCP Spot scripts and tests are
  removed from the repository in Commit 2.
* **Scope of supersession:** `ADR-0102` is fully superseded. Both the GCP/Spot
  VM sections **and** the global `3m`/`5m` (`180s`/`300s`) test-execution SLA
  (`gates.block.*`) of `ADR-0104` and `ADR-0105` are superseded (replaced by
  Section 6's `15m`/`30m` = `900s`/`1800s` global test-execution SLA). All
  other non-GCP decisions in `ADR-0104` and `ADR-0105` (such as `jit-tests`,
  Meta Infer `v1.3.0`, locked Guava/AssertJ/Chaos Monkey versions,
  `auto-sync-github.sh`, Dell's `<= 3m` (`180s`) local-vs-cloud test-type
  promotion rule, `<= 5m` non-destructive Reviews and Subagent Watchdogs,
  `>= 5` distinct subagent sessions per task, Dell single-heavy-test lock, and
  `searchmodel -> linkmethods` `LinkAdaptationProfile`) remain fully active.
  Google Search Console and GA4 OAuth settings in Part 5 and Part 18 are
  unrelated to GCP CI compute and remain unchanged.
* **Narrow Rule 4 (`ADR-0023`) update:** The host-only `gcloud` exception is
  removed and replaced with the official standalone **AWS CLI v2** binary
  installed strictly as a host-side operator tool under
  `/srv/data/meanders/tools/aws-cli` (with AWS configuration and caches kept
  under `/srv/data` outside the repository per `ADR-0013` and `ADR-0019`), plus
  the standalone Go binary `s5cmd` inside CodeBuild containers. Repository code,
  scripts (`tools/`), Dockerfiles, `compose/`, `pipeline/`, `backend/`,
  `frontend/`, `xenforo/`, and all runtime services remain **100% Python-free**.

### 2. AWS CodeBuild in `eu-west-1` (Ireland) and workload placement

* **Primary cloud compute (`BUILD_GENERAL1_2XLARGE`):** Every GitHub push
  touching code, hooks, `pipeline/`, or `compose/`, every release build, every
  promoted heavy test type (`> 3m` on Dell), and every Dell-busy overflow
  (`flock -n` on `/srv/data/meanders/locks/dell-heavy-test.lock` when busy and
  below `codebuild.cost.hard_cutoff_eur`) executes in AWS CodeBuild in
  `eu-west-1` (Ireland) on `BUILD_GENERAL1_2XLARGE` (`72 vCPUs`, `144 GiB RAM`,
  `824 GB NVMe SSD`).
* **Per-second Lambda compute for docs-only pushes (`BUILD_LAMBDA_10GB`):**
  Commits touching documentation only (such as `docs/**`, `AGENTS.md`,
  `CLAUDE.md`, `CODEX.md`, `README.md`) route to AWS CodeBuild Linux Lambda
  compute (`BUILD_LAMBDA_10GB`, per-second billing) to run documentation lint,
  link, prose, readiness, and secret checks at minimal cost while preserving
  `BUILD_GENERAL1_2XLARGE` for code, hook, pipeline, and release pushes.
* **Auto-stop and zero idle cost:** CodeBuild is serverless and bills strictly
  per build duration (`€0/hour` idle, zero stopped VMs or persistent disks).
  The Dell CLI wrapper (`tools/ci/run-codebuild-gate.sh`) installs an
  `INT`/`TERM`/`EXIT` trap that calls `aws codebuild stop-build` for any active
  build triggered by that invocation so aborted local triggers never run on
  unattended.
* **Dell host role and overflow rule:**
  * Tiny checks (`< 30s`, such as `bash -n`, `markdownlint`, `vale`, `lychee`,
    small script tests) stay on the Dell host and bypass `dell-heavy-test.lock`.
  * Medium local suites (`30s–180s`) check `MEANDERS_DELL_HEAVY_LOCK_HELD=1` or
    an inherited lock file descriptor **before** attempting `flock -n` on
    `/srv/data/meanders/locks/dell-heavy-test.lock`. When free, they run on
    Dell (`€0`). When busy and monthly spend is below
    `codebuild.cost.hard_cutoff_eur`, they overflow immediately to AWS
    CodeBuild (`tools/ci/run-codebuild-gate.sh`). Dell-only tasks (`B1-19`,
    `B4-27`, Runbooks, `ADR-0019` real-site secret tasks) and runs at or above
    `codebuild.cost.hard_cutoff_eur` wait on blocking `flock` on the Dell host.
  * Heavy suites (`> 180s` on Dell: `StrykerJS`, multi-module or full-backend
    `PITest`, full `mutate-hooks.sh`, `Infection`, `Testcontainers`,
    `Playwright`, `Jazzer`, `Gatling`) route permanently to AWS CodeBuild
    without touching the Dell lock queue, falling back to Dell only when
    `codebuild.cost.hard_cutoff_eur` triggers (sharded into per-target /
    per-module blocks within `gates.block.hard_cap_seconds` under blocking
    `flock` inside Tier 3's 45-minute Dell fallback window).

### 3. Native enterprise CI/CD and CloudFormation IaC

* **Canonical root layout preserved (`ADR-0088`):** The CodeBuild build
  specification lives at `tools/ci/buildspec.yml` and the infrastructure stack
  lives at `tools/ci/aws-codebuild-stack.yml` (CloudFormation YAML), preserving
  Part 25's exact 8-directory root layout (`backend/`, `frontend/`, `xenforo/`,
  `pipeline/`, `compose/`, `contracts/`, `tools/`, `docs/`).
* **Native GitHub integration:** AWS CodeBuild connects to GitHub via a GitHub
  App / webhook, triggers `eu-west-1` projects directly on push and release
  events, and posts commit check statuses back to GitHub. The Dell self-hosted
  runner acts only as the `codebuild.cost.hard_cutoff_eur` (`€45/month`)
  fallback.
* **Zero real identifiers (`ADR-0019`):** All docs, buildspecs, and
  CloudFormation templates use parameterized values and placeholders
  (`{AWS_ACCOUNT_ID}`, `{CODEBUILD_BUCKET}`, `{ECR_REGISTRY}`). Real AWS
  account IDs, real S3 bucket names, real CodeBuild ARNs, real GCP project IDs,
  and owner site names are prohibited in the repository.

### 4. All eight speed and enterprise accelerators

1. **True multi-suite parallelism plus dynamic `100%` CPU / `85–90%` RAM
   sizing:** Inside `BUILD_GENERAL1_2XLARGE`, a runtime sizing script reads
   `nproc` (`72`) and `/proc/meminfo` (`144 GiB`) and allocates `100%` of CPU
   and `85–90%` of RAM (preserving `10–15%` OS and Docker headroom): Java
   JUnit 5 `9 × 8 = 72` concurrent threads (protecting stateful/`chaosTest`
   suites with `@Execution(SAME_THREAD)`), `pitestThreads = 72`, StrykerJS
   `--concurrency 48..64`, Vitest / Infection / `mutate-hooks.sh` at `72`
   workers, and Playwright at `32..48` workers. Backend, Frontend/Pipeline,
   Shell, and Meta Infer suites execute concurrently within the container while
   untouched stacks are skipped via diff detection.
2. **Incremental mutation testing cached in S3:** `.pitest-history` and
   StrykerJS `--incremental` state are stored in the `eu-west-1` S3 bucket
   (`{CODEBUILD_BUCKET}`) for routine commits, while release tags and weekend
   sweeps run full zero-cache mutation passes.
3. **Shared `eu-west-1` S3 Gradle remote build cache:** CodeBuild and the Dell
   host share a read/write remote Gradle build cache in `{CODEBUILD_BUCKET}` so
   warm task outputs transfer cleanly in both directions.
4. **Amazon ECR pull-through cache for Testcontainers:** Testcontainers base
   images (`PostgreSQL 19`, `OpenSearch`, `Kafka`, `Valkey`) pull through
   `{ECR_REGISTRY}` in `eu-west-1` for high-speed, rate-limit-free pulls.
5. **Auto-cancel superseded builds:** When rapid commits arrive on the same
   branch or ref, older in-flight builds are cancelled automatically via
   `aws codebuild stop-build` so stale runs never waste budget or block fresher
   commits.
6. **CodeBuild native Report Groups:** JUnit XML and JaCoCo XML reports publish
   to AWS CodeBuild Report Groups for trend history, slowest-test visibility,
   and flake tracking.
7. **Dynamic test splitting (`codebuild-tests-run` + `batch.build-fanout` /
   `build-list`):** Whenever a build crosses `gates.block.target_seconds`
   (`900s` = `15m`) or exceeds `codebuild.shard.max_modules_per_build` (`3`
   modules), CodeBuild automatically shards tests across parallel `2XLARGE`
   containers via `codebuild-tests-run` and `batch.build-fanout` / `build-list`
   with `batch.fast-fail: false`.
8. **Per-second Lambda compute (`BUILD_LAMBDA_10GB`) for docs-only pushes:**
   Documentation-only commits execute on `BUILD_LAMBDA_10GB` billed per second.

### 5. Three-layer always-warm caching (`eu-west-1`)

* **Layer 1 (Pre-baked Amazon ECR toolchain image):**
  `tools/ci/Dockerfile.codebuild` builds a pre-baked image hosted in
  `{ECR_REGISTRY}` containing Amazon Corretto 25, Node 24, `pnpm`, PHP /
  Composer / Infection, Meta Infer `v1.3.0`, Playwright Chromium, `lefthook`,
  `vale`, `markdownlint`, `lychee`, `gitleaks`, `jq`, and `s5cmd` (zero Python
  installed for repository tooling).
* **Layer 2 (CodeBuild native `LOCAL` NVMe cache):** Enables
  `LOCAL_SOURCE_CACHE`, `LOCAL_DOCKER_LAYER_CACHE`, and `LOCAL_CUSTOM_CACHE`
  backed by the `824 GB` local NVMe SSD.
* **Layer 3 (Parallel `s5cmd` + Gradle S3 fallback cache):** Uses `s5cmd` for
  high-throughput parallel sync of Gradle, PITest history, Stryker incremental,
  `pnpm`, Composer, and Infer caches to `{CODEBUILD_BUCKET}` in `eu-west-1`,
  with S3 lifecycle expiry set to `codebuild.artifact_retention_days` (`7`
  days).

### 6. Two-layer timeout, 5-minute stall killer, immediate stop, full defect capture, and dual spend stop

* **Layer 1 (Global test-execution SLA: `15m` target / `30m` hard cap):**
  `gates.block.target_seconds` (`900s` = `15` minutes, range `180 to 1200`)
  triggers a warning and auto-split recommendation.
  `gates.block.hard_cap_seconds` (`1800s` = `30` minutes, range `300 to 2400`)
  records a `BLOCK_BUDGET_EXCEEDED` SLA gate failure: instead of hard-killing
  the container mid-upload, the build finishes cleanly so warm caches and
  Report Group artifacts persist, then marks the SLA gate failed and emits all
  four reporting sinks. This SLA applies **strictly to test execution** and
  **never** to mandatory core reviews, domain reviews, coding, thinking, or
  documentation, which use the non-destructive `5-minute` Reviews and Subagent
  Watchdogs (`process.reviews_watchdog_seconds` and
  `process.subagent_watchdog_seconds`). Mandatory core reviews and domain
  reviews are **never skipped** (not even on a model quota stop; agents wait
  or switch models instead). Note that Dell's `<= 3m` (`180s`) local-vs-cloud
  placement rule remains unchanged: test types exceeding `3m` on Dell still
  promote permanently to AWS CodeBuild so the Dell host stays fast and
  OOM-free.
* **Layer 2 (AWS CodeBuild hard safety kill-switch: `45m`):**
  `codebuild.kill_timeout_minutes` (`45` minutes, range `15 to 60`, mapped to
  CodeBuild `timeoutInMinutes`) acts as a hard cloud safety ceiling distinct
  from the `15m`/`30m` test SLA.
* **Hung-build stall killer (`codebuild.stall_kill_minutes`, default `5` min,
  range `2 to 15`):** Per-test timeouts plus a build-container
  no-output/no-progress stall watchdog kill genuinely hung or deadlocked test
  processes after `5` minutes of silence, dump thread/stack diagnostics, report
  to all four sinks, and stop the CodeBuild container immediately so a hung
  build never burns `45` minutes of `BUILD_GENERAL1_2XLARGE` compute.
* **Immediate stop when results are in:** Succeeded and finished builds stop
  all background daemons (such as `./gradlew --stop`) and exit the instant
  results and caches finish uploading, so AWS CodeBuild stops billing
  immediately (for example, a 2-minute warm run bills 2 minutes, never 15, 30,
  or 45 minutes).
* **Full defect-capture mode (never abort on first failure or surviving
  mutant):** CodeBuild runs with `batch.fast-fail: false`, Gradle `--continue`,
  full-run mutation testing (PITest, StrykerJS, Infection, `mutate-hooks.sh`,
  and `mutate-codebuild-gate.sh` run every mutant to completion and list every
  surviving mutant rather than stopping on the first survivor), and all
  parallel stacks (Java, Angular/TS, Shell, Meta Infer, PHP) running to
  completion so every build surfaces every bug, defect, and surviving mutant in
  one pass before exiting non-zero and reporting to all four sinks.
* **Dual spend stop (`<= €50/month`):**
  1. **Local flock-guarded ledger:** `/srv/data/meanders/logs/aws-spend-YYYY-MM.json`
     tracks estimated monthly CodeBuild spend in EUR under `flock`. Reaching
     `codebuild.cost.soft_warn_eur` (`€35`) emits a warning; reaching
     `codebuild.cost.hard_cutoff_eur` (`€45`, strictly below
     `codebuild.cost.monthly_cap_eur`) stops new CodeBuild triggers locally and
     routes builds automatically to the Dell fallback queue.
  2. **AWS Budgets hard IAM deny:** CloudFormation provisions an AWS Budget at
     `codebuild.cost.monthly_cap_eur` (`€50/month`) with an automatic **95%
     threshold IAM action** that attaches a policy denying
     `codebuild:StartBuild*` until the next billing month or owner override.

### 7. Compact downloads, dual 7-day pruning, and preserved 4-sink reporting

* **Compact downloads on Dell:** The Dell host never pulls full cache tarballs
  or raw container blobs from CodeBuild; it downloads only compact JUnit/JaCoCo
  summaries, failure logs, and redacted `status.json` verdicts into
  `/srv/data/meanders/ci-artifacts/<build-id>/`.
* **Dual 7-day and 2 GB pruning:** `tools/ci/codebuild-prune.sh` runs on every
  `tools/ci/run-codebuild-gate.sh` invocation **and** via a daily Dell
  `systemd` timer (`meanders-ci-prune.timer`, replacing
  `meanders-spot-reaper.timer`). It deletes artifacts older than
  `codebuild.artifact_retention_days` (`7` days) and enforces an oldest-first
  directory cap of `codebuild.dell_artifact_cap_gb` (`2` GB). S3 object
  lifecycle rules and CloudWatch Logs retention in CloudFormation also expire
  at `codebuild.artifact_retention_days` (`7` days).
* **Preserved 4-sink failure reporting (`ADR-0100`):** Every failed CodeBuild
  or Dell heavy run, fault, defect, hung-build stall kill, or `> 1800s`
  `BLOCK_BUDGET_EXCEEDED` breach reports atomically to:
  1. Live `aegis` (from Stage `B4`),
  2. Pre-`B4` spool `${MEANDERS_AEGIS_SPOOL_DIR:-/srv/data/meanders/aegis-spool}/defects.jsonl`,
  3. Redacted, deduplicated `[P0]` GitHub issue (labeled `priority:p0`,
     `mandatory-fix`, and `codebuild` or `dell-ci`), and
  4. Global `ADR-0100` `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}`
     blocking all commits, pushes, and releases repo-wide until fixed and
     re-run green (`status: "PASS"`, `open_faults: 0`,
     `unreviewed_findings: 0`).

### 8. Owner-Approval R11 authorization

This accepted ADR explicitly grants `Owner-Approval: ADR-0107` under readiness
rule R11 for modifying and replacing `tools/ci/*`, `tools/hooks/*`,
`tools/hooks/tests/*`, `lefthook.yml`, and `.github/workflows/*` in the
follow-up implementation commit (`Commit 2`) once the specification,
traceability rows, and documentation pass all gates in this spec-first commit
(`Commit 1`).

## Alternatives considered

* **Keep GCP Spot VMs with smaller persistent disks:** Rejected by the owner;
  still requires VM lifecycle scripts, SSH archiving, idle/reaper timers,
  regional Spot preemption retries, and monthly disk charges even when idle.
* **Use GitHub-hosted larger runners instead of AWS CodeBuild:** Rejected;
  GitHub larger runners do not provide native `eu-west-1` S3 + ECR pull-through
  co-location, `824 GB` local NVMe `LOCAL_CUSTOM_CACHE`, `BUILD_LAMBDA_10GB`
  per-second docs builds, or AWS Budgets 95% IAM `StartBuild*` hard stops
  inside a single CloudFormation stack.
* **Run `BUILD_GENERAL1_2XLARGE` for docs-only commits too:** Rejected; routing
  docs-only pushes to `BUILD_LAMBDA_10GB` (per-second billing) preserves the
  `€50/month` budget for heavy backend, frontend, mutation, and Testcontainers
  runs.
* **Hard-kill CodeBuild at `30m` via `timeoutInMinutes=30` or stop on first
  failure:** Rejected; a hard kill at the SLA boundary destroys S3 cache and
  Report Group uploads, while fail-fast hides downstream bugs and surviving
  mutants. Letting builds finish cleanly within `codebuild.kill_timeout_minutes`
  (`45` min) under a `5`-minute no-progress stall killer
  (`codebuild.stall_kill_minutes`) with full defect capture
  (`batch.fast-fail: false`, `--continue`, full-run mutation) and immediate
  post-upload daemon shutdown preserves diagnostics, warm caches, and fast
  per-minute billing.

## Consequences

* **Easier:** Zero VM management, zero idle cloud cost (`€0/hour`), `72 vCPUs`
  and `144 GiB RAM` per build container, native GitHub commit status checks,
  three-layer warm caching, dual spend stops (`€45` local / `95%` of `€50` AWS
  Budgets IAM deny), and automatic 7-day / `2 GB` artifact pruning on Dell and
  AWS.
* **Harder:** Operator setup must maintain the standalone host-only AWS CLI v2
  under `/srv/data/meanders/tools/aws-cli`, deploy
  `tools/ci/aws-codebuild-stack.yml` in `eu-west-1`, and keep all real AWS
  account IDs, S3 bucket names, and ARNs strictly outside the repository
  (`ADR-0019`).
* **To revisit:** Re-evaluate `codebuild.shard.max_modules_per_build`,
  `codebuild.cost.monthly_cap_eur`, and `BUILD_GENERAL1_2XLARGE` vs. ARM
  Graviton images if Stage `B4`/`B5` or `v2`–`v4` workload profiles change.
