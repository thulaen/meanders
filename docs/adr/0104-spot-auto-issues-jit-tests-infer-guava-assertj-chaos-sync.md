# ADR-0104: 32-vCPU Spot standard, 5-min test blocks, auto-P0/Aegis, jit-tests, Meta Infer, test libraries, and auto-sync

Status: Accepted
Superseded in part by: [ADR-0107](0107-aws-codebuild-ireland-and-full-gcp-removal.md) (GCP/Spot VM sections and global 5-minute test SLA superseded), [ADR-0108](0108-three-subagent-floor-and-concurrency-cap.md), and [ADR-0109](0109-runtime-errors-checklist-and-two-subagent-cap.md) (5-subagent floor replaced by `>= 2` distinct subagents and `<= 2` concurrent running subagents; non-GCP engineering, `jit-tests`, Meta Infer, test libraries, four-sink reporting, and `auto-sync-github.sh` decisions remain active)
Date: 2026-12-06
Decided by: Owner (thulaen), who explicitly instructed all engineering,
quality-gate, and Spot VM automation decisions plus the 32-vCPU horizontal
parallel Spot VM fleet (`<= 5m` zero-wave wall-clock), 5-minute 4-layer
auto-shutdown timers, mandatory Aegis reporting, and minimum 5 subagents per
task on 2026-12-06.
Drafted by an agent.
Amends: [ADR-0021](0021-library-licences-and-versions.md),
[ADR-0033](0033-dagger-pipeline.md),
[ADR-0039](0039-path-aware-review-hook-enforcement.md),
[ADR-0069](0069-ultra-quality-engineering-gates.md),
[ADR-0081](0081-owner-approval-of-parts-27-to-33-and-stack-versions.md),
[ADR-0085](0085-review-receipts-and-ci-backstop.md),
[ADR-0086](0086-mandatory-ganitevolve-all-coding-tasks.md),
[ADR-0095](0095-maintainability-core-review-and-multi-language-mutation-gates.md),
[ADR-0099](0099-atomic-400k-context-build-task-decomposition.md),
[ADR-0100](0100-global-heavy-run-failure-and-fault-blocking.md),
[ADR-0102](0102-gcloud-cli-and-ephemeral-spot-vm-benchmark.md)

## Context

With `ADR-0102` establishing the London (`europe-west2`) GCP Spot VM for heavy
offloaded verification and `backend/` walking-skeleton builds active in Stage
`B1`, six tightly coupled engineering, test-speed, static-analysis, and
workflow-safety gaps emerged:

1. **Daily Spot VM sizing and 32-vCPU scaling:** `backend/build.gradle.kts`
   capped unconstrained `pitestThreads` and `testForks` at `16`, leaving half
   of a 32-vCPU (`e2-custom-32-65536`) / 64 GB Spot VM idle while the Dell's
   15 GiB host still needs a 16-thread ceiling and constrained containers need
   `1`–`2`.
2. **Hard 5-minute (`300s`) per-block ceiling and daily Aegis reporting:**
   Long unsharded test stages risk opaque timeouts, stale Spot VM state, or
   unreported defects if failures are not written atomically to Aegis, the
   pre-`B4` Aegis spool, a deduplicated `[P0]` GitHub issue, and the global
   `ADR-0100` `status.json` block.
3. **Just-in-time test auditing (`jit-tests`):** Existing core reviews check
   TDD and QA broadly, without a dedicated hard-blocking review verifying
   that just-in-time tests target newly introduced invariants, edge cases, and
   mutation gaps before commit.
4. **Interprocedural null/resource/concurrency analysis:** Error Prone + NullAway
   and SpotBugs miss cross-method resource leaks, subtle taint/null-deref
   paths (such as `ConcurrentHashMap.get` in `M110KillSwitchRegistry`), and
   `@ThreadSafe` / lock-order data races caught by Meta Infer (`Pulse` and
   `RacerD`).
5. **Contract, assertion, and fault-injection libraries:** Java test quality
   and Stage `S6` chaos validation require locked, license-compatible versions
   of Google Guava (`guava-testlib`), AssertJ, and Chaos Monkey for Spring
   Boot wired directly into `tasks.check` without leaking chaos code into
   `src/main/java`.
6. **Automatic trunk fast-forward sync:** Local commits and release tags can
   drift unpushed if operators or agents omit post-commit sync, while blind
   pushes risk overwriting diverged trunk history.

## Decision

1. **Daily Auto-Off 32-vCPU Horizontal Parallel Spot VM Fleet (`<= 5m` Total Wall-Clock) and Concurrency Scaling.**
   * Standardize daily heavy CI, benchmarking, and parallel sprint execution on
     a horizontal parallel fleet of `N` simultaneous `32-vCPU / 64 GB` Spot VMs
     (`N2` / `C2D` / `E2`, `80 GB` `pd-balanced` disk, in `europe-west2`),
     always powered off (`TERMINATED`, \$0/hour compute) between runs via all
     four lowered auto-shutdown layers (amending `ADR-0102`):
     * **Layer 1:** Immediate `EXIT`-trap `gcloud compute instances stop` on
       every Spot VM as soon as its shard finishes or errors.
     * **Layer 2:** In-VM `meanders-idle-shutdown.timer` checks every `1`
       minute and powers off after **`5 minutes`** idle (lowered from `15m`).
     * **Layer 3:** Dell host reaper `meanders-spot-reaper.timer` sweeps every
       **`2 minutes`** (lowered from `10m`) and stops any `meanders-*` Spot VM
       idle **`>= 5 minutes`** (lowered from `20m`) or running
       **`>= 10 minutes`** total uptime (lowered from `90m`).
     * **Layer 4:** GCP `--max-run-duration=15m --instance-termination-action=STOP`
       (lowered from `2h`).
   * Launch `N` simultaneous `32-vCPU / 64 GB` Spot VMs concurrently (`N = 1`
     today for 4 modules, scaling automatically up to `6` simultaneous 32-vCPU
     Spot VMs = `192 vCPUs` inside current regional quotas: `200 N2_CPUS`,
     `100 C2D_CPUS`, `200 CPUS`, `8 IN_USE_ADDRESSES`, `500 GB SSD_TOTAL_GB`;
     request a GCP quota increase if `v3`–`v4` requires `N > 6`). Every shard
     runs concurrently in parallel so the **entire suite finishes in
     `<= 5 minutes` (`300s`) total wall-clock with zero sequential waves**,
     regardless of project size.
   * In `backend/build.gradle.kts`, detect physical RAM via `/proc/meminfo`
     `MemTotal`. On unconstrained hosts with `>= 32 GiB` RAM, Gradle/PITest
     unconstrained concurrency scales up to `32` (`pitestThreads` defaults up
     to `32`; `testForks` defaults to `16` and is overridable up to `32`).
     Hosts below `32 GiB` (including the `15 GiB` Dell) remain capped at `16`,
     and constrained CI/container cgroups remain capped at `1`–`2`.

2. **Zero-Wave Strict `<= 5 Minute` (`300s`) Wall-Clock Budget on Dell and Spot VM Fleet.**
   * Every test and CI execution shard/block on **both** the Dell and the
     parallel 32-vCPU Spot VM fleet enforces a hard `300`-second ceiling
     (`240s` warning threshold, hard fail with `BLOCK_BUDGET_EXCEEDED` at
     `300s`).
   * **Dell (`<= 5m` per block):** Tier 1 pre-commit/docs/readiness (`~3`–`10s`),
     cached `clean check` (`~0.6s`), Meta Infer `Pulse` + `RacerD` (`~25s`),
     and single changed-module `check + chaosTest + scoped PITest`
     (`~40`–`120s`). Multi-module builds, container-heavy suites, full
     4-language mutation, Playwright, fuzz/load suites, any block projecting
     `> 5` minutes, and post-v1 heavy runs while live Meanders occupies
     `resources.cap_gb` run on the horizontal 32-vCPU Spot VM fleet.
   * **Horizontal 32-vCPU Spot VM Fleet (`<= 5m` total wall-clock, zero sequential waves):**
     * **Shard Group S1 (`<= 5m`):** Full static analysis, fast unit/property
       tests, Guava/AssertJ contract tests, `chaosTest`, Meta Infer `Pulse` +
       `RacerD`, Angular unit tests, PHPUnit/PHPStan, and shell hook tests.
     * **Shard Group S2 (`<= 5m` concurrent shards `S2-1..S2-N`, zero sequential waves):**
       Parallel Java `PITest` shards running concurrently across simultaneous
       32-vCPU Spot VMs (`4`–`6` modules per VM).
     * **Shard Group S3 (`<= 5m`):** Non-Java mutation in parallel (`StrykerJS`
       Angular 22 + `Infection` PHP + `mutate-hooks.sh` shell).
     * **Shard Group S4 (`<= 5m` concurrent shards):** Parallel Testcontainers
       integration shards (`PostgreSQL/pgvector/AGE`, `OpenSearch`, `Kafka`,
       `Temporal`, `WireMock`).
     * **Shard Group S5 (`<= 5m` concurrent shards):** Parallel Playwright
       (`--workers=8..16`) plus `axe-core` WCAG 2.2 AA browser journeys and
       chaos/fault checks.
     * **Shard Group S6 (`<= 5m` concurrent shards):** Time-boxed Jazzer
       fuzzing (`<= 4m` active + `1m` teardown) and Gatling load bursts across
       parallel 32-vCPU VMs.
   * Any shard crossing `300s` fails immediately with `BLOCK_BUDGET_EXCEEDED`,
     triggers mandatory daily reporting (below), and forces optimization or
     adding another parallel shard VM before re-running green.

3. **Spot VM Auto-`[P0]` Mandatory Issues, Daily Aegis Reporting, and `ADR-0100` Global Block (`tools/ci/run-spot-gate.sh`).**
   * `tools/ci/run-spot-gate.sh` enforces the 80% disk guard
     (`meanders-disk-guard`), guarantees all launched `meanders-spot-bench*`
     Spot VMs stop (`TERMINATED`) via an `EXIT` trap on every normal or error
     exit path, and redacts all logs and issue bodies via the `ADR-0019`
     blocklist.
   * Every failure, bug, defect, or `> 5 min` (`300s`) `BLOCK_BUDGET_EXCEEDED`
     breach on **Dell OR Spot VM** reports atomically to **all four** sinks:
     1. **Live `aegis` service** (from Stage `B4` onward and daily post-v1,
        deduplicated by Part 28/30 `IncidentKey`, recording defect and lesson so
        agents fix every finding daily per `AGENTS.md` Rules 9 and 11).
     2. **Redacted Aegis defect spool**
        (`${MEANDERS_AEGIS_SPOOL_DIR:-/srv/data/meanders/aegis-spool}/defects.jsonl`
        using the Part 28/30 `IncidentKey` JSONL schema during Stages `B1`–`B3`
        before `aegis` ships, automatically imported when `aegis` boots in
        `B4`).
     3. **Redacted deduplicated `[P0]` GitHub issue** (via REST
        `gh api repos/{owner}/{repo}/issues`, labels `priority:p0`, `spot-vm`
        or `dell-ci`, and `mandatory-fix`).
     4. **Global `ADR-0100` `status.json` block**
        (`${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}`
        written atomically with `status: "FAIL"`, `open_faults >= 1`,
        `fault_ids`, and `owner_override: null`), causing
        `tools/hooks/check-heavy-gate.sh` to hard-block all commits, pushes,
        and releases repo-wide until fixed locally and re-run green.

4. **Just-in-Time Tests (`jit-tests`) Eleventh Mandatory Core Review & `GATE_VERSION` `0.10.0` (`Owner-Approval: ADR-0104`).**
   * Adds `.claude/skills/jit-tests-review/SKILL.md` (`jit-tests`) as the
     **eleventh mandatory core review** on every commit, push, and release
     (`Reviews: code,performance,architecture,security,tdd,observability,qa,docs,maintainability,jit-tests,adversarial`),
     bringing total skills under `.claude/skills/` to **31** (`11` core + `19`
     domain + `ganitevolve`).
   * Preserves strict historical compatibility in `review-receipt.sh
     verify-commit` and `rules-r13.sh`: commits stamped `commit@0.6.0` or
     earlier keep 9-skill compatibility; commits stamped `commit@0.7.0` through
     `commit@0.9.0` keep 10-skill compatibility; commits from `commit@0.10.0`
     onward require all 11 core skills (including `jit-tests`).
   * The active rollout of `GATE_VERSION` `0.10.0`,
     `.claude/skills/jit-tests-review/SKILL.md`, `tools/hooks/*`, and
     `lefthook.yml` lands atomically in the immediate `Owner-Approval:
     ADR-0104` implementation commits after this `ADR-0104` specification commit
     lands on `main` (per readiness rule R11).

5. **Meta Infer `v1.3.0` (`Pulse` + `RacerD`) Hard-Blocking Gate.**
   * Pins `infer-linux-x86_64-v1.3.0.tar.xz`
     (`sha256: 02be62ba931cb43e2d42bbf7abf4bd9a410cf8464cce5453934e25c90a825850`,
     MIT-licensed binary distribution per `ADR-0021`, installed under
     `/srv/data/meanders/tools/`).
   * Gradle 9 + Error Prone (`-Xep:NullAway:ERROR`) cannot be captured cleanly
     via `infer -- ./gradlew` because Gradle worker isolation and Error Prone
     `javac` plugin flags conflict with Infer's build tracer. Therefore,
     `tools/hooks/check-infer-racerd.sh` extracts Gradle's resolved
     `compileClasspath` via `printInferCompileClasspath` and executes
     `infer run --fail-on-issue -- javac @opts.txt @files.txt` (`--release 25
     --enable-preview --add-modules=jdk.incubator.vector`, running `Pulse` and
     `RacerD`) as a hard blocker on `pre-commit` (when Java or Gradle files are
     staged), `pre-push`, Tier 3 Dagger CI, and `--release`, and fixes the
     existing `M110KillSwitchRegistry` null-dereference finding flagged by
     `Pulse`.

6. **Locked Quality Test/Contract Libraries: Google Guava, AssertJ, and Chaos Monkey for Spring Boot.**
   * Locks all three in `backend/gradle/libs.versions.toml` and Part 33:
     * **Google Guava (`33.8.0-jre` + `guava-testlib`, Apache-2.0)** for
       `EqualsTester`, `NullPointerTester`, and contract verification.
     * **AssertJ (`3.27.7`, Apache-2.0)** for fluent, diagnostic assertions.
     * **Chaos Monkey for Spring Boot (`4.0.0`, MIT)** for `@Tag("chaos")`
       fault/latency injection (`chaosTest` Gradle task under profile
       `chaos-monkey`).
   * Wires Guava contract tests, AssertJ assertion checks, and `chaosTest`
     (`@Tag("chaos")`, profile `chaos-monkey`) into `tasks.check` (hard-blocking
     commit, push, Tier 3 CI, and release), enforced alongside an ArchUnit rule
     banning `de.codecentric.chaos..` from `src/main/java`.

7. **Automatic GitHub Commit, Push, and Release Sync (`tools/hooks/auto-sync-github.sh`).**
   * Wired into `lefthook.yml` `post-commit` and `--release <tag>`.
   * Stops idle Gradle daemons and fast-forward syncs `main` plus
     `--follow-tags` (never `--force`, never `--no-verify`).
   * Safely skips when `MEANDERS_AUTO_SYNC=0`, in CI (`MEANDERS_CI=1` or
     `GITHUB_ACTIONS=true`), during active `rebase`, `merge`, or `cherry-pick`,
     or on non-`main` / subagent worktree branches; fails loudly if remote
     `origin/main` has diverged.

8. **Mandatory Minimum `5` Subagents Per Task.**
   * Every agent MUST orchestrate at least **`5` distinct subagents per task**
     with non-overlapping roles (for example: `1. Spec & Architecture Scout`,
     `2. Implementation / Candidate Worker`, `3. Test / Mutation / JIT-Tests
     Specialist`, `4. Core & Domain Review Panel`, `5. Independent Adversarial
     Reviewer` with a distinct session ID, plus extra parallel workers on
     multi-module sprints).
   * Two subagents must never edit the same file concurrently.

## Alternatives considered

* **Leave `pitestThreads`/`testForks` capped at 16 and skip 5-minute sharding:**
  Rejected; wastes half of the 32-vCPU Spot VM and risks opaque multi-minute
  hangs instead of fast, predictable `<= 5m` blocks.
* **Run `infer -- ./gradlew` directly:** Rejected; fails to capture Java 25 +
  Error Prone + NullAway compilation units reliably under Gradle 9 worker
  daemons. Extracting `printInferCompileClasspath` into direct `javac` args
  gives deterministic `Pulse` + `RacerD` coverage.
* **Keep `jit-tests` as an informal `tdd-review` bullet or skip pre-`B4` Aegis
  spooling:** Rejected; leaves just-in-time test coverage unauditable in review
  receipts and drops `B1`–`B3` failure history before `aegis` ships in `B4`.

## Consequences

* **Easier:** Daily 32-vCPU Spot VM runs stay fast (`<= 5m` per block), always
  power off to \$0/hour compute, and automatically mirror every failure into
  Aegis/spool, `[P0]` GitHub issues, and `status.json`. Post-commit fast-forward
  sync keeps local and remote `main` aligned without manual push lag.
* **Harder:** Every commit from `GATE_VERSION` `0.10.0` onward requires 11 core
  reviews (`jit-tests` added), Java/Gradle changes must pass `Pulse` + `RacerD`
  in `check-infer-racerd.sh`, and any test block exceeding `300s` fails as
  `BLOCK_BUDGET_EXCEEDED` until optimized or sharded.
* **To revisit:** Request a regional GCP quota increase if post-v1 (`v3`–`v4`)
  sharding requires `N > 6` simultaneous 32-vCPU Spot VMs (`> 192 vCPUs`),
  and monitor `BLOCK_BUDGET_EXCEEDED` margins as Stage `B3` adds all 700
  methods.
