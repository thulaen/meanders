# Quality gates

Status: Approved by the owner on 2026-12-07 (ADR-0032, ADR-0049, ADR-0069, ADR-0085, ADR-0086, ADR-0095, ADR-0096, ADR-0097, ADR-0098, ADR-0100, ADR-0103, ADR-0104, ADR-0105, ADR-0107, ADR-0109, ADR-0110)
Part: 15 of the Meanders specification
Related: [part 3](03-architecture.md), [part 7](07-methods-framework.md),
[part 17](17-process-and-documentation.md), [part 16](16-release.md),
[ADR-0011](../adr/0011-testcontainers-and-seven-day-pruning.md),
[ADR-0015](../adr/0015-bootstrap-skills-and-hooks-before-spec-approval.md),
[ADR-0016](../adr/0016-part-17-process-decisions.md),
[ADR-0021](../adr/0021-library-licences-and-versions.md),
[ADR-0025](../adr/0025-enterprise-spring-apache-and-java-additions.md),
[ADR-0085](../adr/0085-review-receipts-and-ci-backstop.md),
[ADR-0086](../adr/0086-mandatory-ganitevolve-all-coding-tasks.md),
[ADR-0089](../adr/0089-unified-build-stage-sequence.md),
[ADR-0100](../adr/0100-global-heavy-run-failure-and-fault-blocking.md),
[ADR-0103](../adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[ADR-0109](../adr/0109-runtime-errors-checklist-and-two-subagent-cap.md),
[ADR-0110](../adr/0110-fixture-hygiene-checklist-in-tdd-review.md),
[handoff brief](../handoff-brief.md)

## Context

Every gate hard-blocks. The brief sorts them into four tiers by speed and
scope: commit, push, trunk and release, and each tier also runs everything in
the tiers before it. The brief gives the owner's full list of checks and asks
this part to place each item in the earliest tier that can check it reliably,
to adapt the NASA coding rules to Java and TypeScript, and to propose an
approach to 100 percent MC/DC coverage. It also covers the test databases
choice (ADR-0011).

## Goals and non-goals

### Goals

1. Every item of the owner's list appears in a table with a tier, a tool and a
   pass rule.
2. Tiers meet their time targets: 60 seconds (`Tier 1`), `<= 15m` warn /
   `<= 30m` hard SLA (`gates.block.target_seconds` /
   `gates.block.hard_cap_seconds` on AWS CodeBuild `BUILD_GENERAL1_2XLARGE`
   with `<= 3m` Dell local cutoff; 45 minutes Dell offline fallback `Tier 3`),
   and hours (`Tier 4`).
3. Agents cannot bypass the gates (part 17, ADR-0015).
4. A realistic path to 100 percent coverage everywhere (ADR-0032) and MC/DC
   on core logic.

### Non-goals

* Naming exact tool versions. They are pinned at build time (ADR-0021).
* Gates that need a person, such as manual quality assurance. Releases ship with
  no manual QA (brief).

## Design

### Tiers and enforcement

| Tier | When | Target | Scope |
|---|---|---|---|
| 1 Commit | Every commit | Under 60 seconds | Changed files |
| 2 Push | Every push | `<= 15m` test-execution target (`gates.block.target_seconds`, default `900` seconds warning/auto-split); `<= 30m` hard SLA (`gates.block.hard_cap_seconds`, default `1800` seconds `BLOCK_BUDGET_EXCEEDED`, ADR-0104, ADR-0105, ADR-0107; tests only, never reviews/coding/docs; `<= 3m` Dell local cutoff) | Whole repository (changed module on Dell or AWS CodeBuild `2XLARGE`) |
| 3 Trunk | After every push to `main` | `<= 15m` target (`gates.block.target_seconds`), `<= 30m` hard SLA (`gates.block.hard_cap_seconds`) on AWS CodeBuild `2XLARGE` (`BUILD_LAMBDA_10GB` for docs-only); up to 45 minutes Dell fallback (ADR-0104, ADR-0105, ADR-0107) | Clean-room rerun on AWS CodeBuild (`eu-west-1`) / Dell fallback runner |
| 4 Release | Before tagging and publishing | Hours allowed | Everything, on a scratch copy |

Lefthook runs the commit, commit-message and push hooks. Claude Code hooks block
`--no-verify`, force pushes and history rewrites, and `AGENTS.md` gives
Antigravity the same rules (ADR-0015). The commit hook adds the
`Gates-Passed: commit@<version>` trailer and the push hook checks that every
outgoing commit has it. Tier 3 is the server-side backstop: if a commit reaches
`main` without its trailer or fails Tier 3, the pipeline turns `main` red and
opens an automatic revert commit, and no other work lands until `main` is
green. The revert is a new commit on top of `main`, never a rewrite of pushed
history. It is pushed by the Tier 3 pipeline's own service identity
(ADR-0033), which uses a scoped token held in the encrypted settings, and
no agent pushes it (default: this identity, confirmed by the owner in ADR-0041). Releases run only from the release pipeline on a green `main`.

Tier 3 behavior beyond the revert:

* **Conflicting revert.** If the automatic revert conflicts because later
  commits landed on top of the bad one (the window is up to 45 minutes), the
  pipeline stops and hands the conflict back to the author of the failing
  commit. This is binding (part 17, A red `main`).
* **Review lines and receipts.** Tier 3 runs `tools/hooks/review-receipt.sh
  verify-commit` (ADR-0085) to verify `Review-Receipt:` and `Review-Skills:`
  against the path-to-skill matrix (ADR-0039, ADR-0085) and runs
  `tools/hooks/check-readiness.sh --commit` (including zero-skip `GanitEvolve:`
  and R13 Foresight evidence verification per ADR-0040, ADR-0070, ADR-0086).
  Any code commit carrying `GanitEvolve: skipped (plumbing)`, missing a
  required review skill, or missing a matching `Review-Receipt:` fails Tier 3.
* **Hook script tests.** The hook scripts `check-staged.sh`,
  `check-commit-msg.sh` and `check-push.sh` each need tests, as the blocking
  hook already has (part 20). The tests run in Tier 2 when a hook file changes
  and again in Tier 3.
* **CI image tool completeness.** Every container image that runs gates
  (the Tier 3 Dagger base container, ADR-0033, and the AWS CodeBuild image,
  ADR-0107) must contain every external command that the changed gate scripts
  and their tests call unconditionally. A test that needs a tool the image
  lacks fails the gate and is never skipped or weakened to pass. The receipt
  registrar daemon and its tests need `socat`, so both images install it. An
  image change is tested by asserting the package list (Dagger:
  `pipeline/tests/index.test.ts`; CodeBuild:
  `tools/hooks/tests/test-codebuild-iac.sh`), and the registrar test is also
  run with `socat` hidden from `PATH` to prove that the failure is real.

### Tier 1 tools installed today

Installed and enforced by `tools/hooks/check-staged.sh`: the no-Python check,
the code file and line length limits, the cache and temp path check, and simple
secret patterns. Pending, not installed yet (Stage B0.5, part 33): Vale,
markdownlint, lychee, gitleaks, the function-length rule, and the Gap 193 / #97
encoding-aware privacy scanner. Until they are installed, the
documentation review and the code review check those items by hand (part 20,
REQ-20-025). Every Tier 1 row below that names a pending tool is a target, and
the path to the full gates in part 20 installs them.

### Gate placement for the owner's list

Each row names the earliest tier that checks the item reliably. Later tiers
repeat or deepen it where noted.

**Overlapping items.** The owner's list overlaps itself. Every item keeps its
own row so that each can be traced, and the overlapping rows share one tool run
and one result. A failure is reported under every row it matches. The overlap
groups are: 28 and 29 (duplication); 21 and 31 (backward compatibility); 9, 16,
51 and 54 (architecture and coupling); 8 and 58 (coverage); 46 and 52 (secrets
and sensitive data in logs); 26 and 55 (accessibility); 25 and 41 (caches); 32
and 57 (mutation). A weekly job counts toward a Tier 4 row only through the
result that the row reads (item 38).

| # | Item | Tier | Tool or test | Pass rule |
|---|---|---|---|---|
| 1 | Bugs | 2 | Error Prone, NullAway, Meta Infer `v1.3.0` (`Pulse`), SpotBugs with FindSecBugs, PMD, ESLint, PHPStan | Zero findings |
| 2 | Defects | 2 | Same as bugs, plus unit, Guava contract, AssertJ, and integration tests | Zero findings, tests pass |
| 3 | Bad paths | 2 | Branch coverage, error-path tests, fault injection (3, 4) | Every error path has a test |
| 4 | Long files | 1 | Line count check (`<= 300` lines/class, `<= 400` lines for non-class scripts; ADR-0069) | No class over 300 lines; no non-class script over 400 lines |
| 5 | Messy code | 1 | Spotless, Prettier, PHP-CS-Fixer, Checkstyle | Formatted and clean |
| 6 | Data safety | 2 | RLS tests, transaction tests, backup drill (4) | All pass |
| 7 | Code smells | 2 | PMD, SpotBugs, ESLint rules, PHPMD | Zero findings |
| 8 | Missing tests | 2 | Coverage, TDD review | 100 percent, or an owner waiver (ADR-0032) |
| 9 | Spaghetti code | 2 | ArchUnit, Modulith verification, dependency-cruiser, Deptrac, complexity limits | No cycles, within limits |
| 10 | Long functions | 1 | Function-length rule (40 lines) | None over the limit |
| 11 | Inefficient code | 3 | JMH benchmarks, query checks (2), profiling | No regression beyond limits |
| 12 | Broken contracts | 2 | Contract tests, OpenAPI and schema compatibility | Compatible |
| 13 | Hardcoded things | 1 | Custom rules: no literals that duplicate settings, no URLs, hosts or paths in code | Zero findings |
| 14 | Undefined behavior | 2 | Error Prone, NullAway, Meta Infer (`Pulse`), strict TypeScript, PHPStan max level, fuzzing (3) | Zero findings |
| 15 | Network calls timeout | 1 | Lint rule for clients without a timeout; ArchUnit check deepens it at Tier 2 | Zero findings, plus tests in 3 |
| 16 | Separation of concerns | 2 | ArchUnit, Modulith, dependency-cruiser, Deptrac | Rules pass |
| 17 | Unclear handoff state | 2 | Contract tests for job and workflow states, documentation review | Every state is named and tested |
| 18 | Security vulnerabilities | 2 | FindSecBugs, Psalm taint, OWASP Dependency-Check; CodeQL (3) | No finding above the set severity |
| 19 | Performance regressions | 3 | JMH against baseline, p50 and p95 limits | Within limits (release gate 6) |
| 20 | Memory issues plus OOM risks | 3 | Memory tests under the memory cap (`resources.cap_gb`, part 34, REQ-34-001), leak detectors | Within budget |
| 21 | Backward compatibility breaks | 2 | OpenAPI diff, schema diff, settings migration tests; upgrade suite (4) | Compatible |
| 22 | Schema or data integrity risks | 2 | Flyway on a fresh database, constraint and RLS tests | Pass |
| 23 | Concurrency and race conditions | 3 | Meta Infer `RacerD` (1, 2, 3), concurrency tests, jqwik, thread-safety rules, virtual-thread pinning checks | Pass |
| 24 | Dead code and cruft accumulation | 2 | knip, PMD unused rules, unused dependency check | Zero findings |
| 25 | Caching correctness and stale data risks | 3 | Cache tests with invalidation events | Pass |
| 26 | Localization and accessibility (i18n/a11y) | 2 | axe-core in component tests, i18n lint; full audit (4) | Zero violations |
| 27 | Admin, operator and support workflow gaps | 4 | Journey tests with browser controls only (part 22 item 7) | All journeys pass |
| 28 | Code that lacks DRY and KISS | 2 | Duplication detector, complexity limits | Within limits |
| 29 | Code duplication and maintainability smells | 2 | Duplication detector, complexity limits | Within limits |
| 30 | Modified Condition/Decision Coverage of 100% | 2 | Approach below | 100 percent on core logic |
| 31 | API versioning and backward compatibility breaks | 2 | OpenAPI diff and versioning rules; suite (4) | Compatible |
| 32 | Tests that execute code without proving behavior | 2 | Multi-language mutation testing (`PITest` Java, `StrykerJS` TS/Angular, `Infection` PHP, `tools/hooks/tests/mutate-hooks.sh` shell; ADR-0049, ADR-0095, ADR-0097, ADR-0098, ADR-0103, Gap 207 / #111, Gap 235; changed modules in 2 and 3, full-repo in Weekend S4), assertion rules | `gates.mutation.min_score` (default 90 percent, ADR-0098), or an owner waiver |
| 33 | Generated or vendored code accidentally edited | 1 | Path and checksum rule | No edits to generated paths |
| 34 | Database tables must have Row-Level Security | 2 | Catalog test over all tables | Every table has RLS |
| 35 | Does the system stay consistent when things get messy | 4 | Chaos Monkey for Spring Boot (`@Tag("chaos")` `chaosTest`, 2, 3) and fault injection suite (part 14, 4) | Consistent |
| 36 | Unbounded queues, buffer overflows, task starvation | 3 | Bound rules, fair-scheduler tests, queue tests | Bounded and fair |
| 37 | XSS, CSRF, CORS, SSRF, SQL injection, command injection | 2 | FindSecBugs, Psalm taint, negative tests (part 13); CodeQL (3) | Negative tests pass |
| 38 | Backup, restore, rollback and disaster recovery assumptions | 4 | Latest weekly test restore result (part 14), read by Tier 4, and the drill | Latest weekly result is a pass and fresh, and the drill passes |
| 39 | Transaction safety, partial writes, idempotency failures | 3 | Kill-and-replay tests | Single correct result |
| 40 | Loading, empty, error, retry, offline and unsaved-change states | 3 | Playwright and component tests | All states covered |
| 41 | Cache invalidation, stale data, permission-aware caching | 3 | Tests with permission scopes | No cross-scope hits |
| 42 | Test data that is unrealistic, stale or unable to catch production bugs | 4 | Data freshness and shape checks (part 14) | Within limits |
| 43 | Queue, worker, webhook, retry, timeout, dead-letter problems | 3 | Queue and retry tests, replay tests | Pass |
| 44 | Timezone, DST, date, currency, number format, Unicode, casing, locale | 3 | Locale and time tests with fixed clocks | Pass |
| 45 | Missing indexes, N+1 queries, bad and slow queries, pagination | 2 | datasource-proxy, query plan tests, pg_stat_statements checks | No N+1, plans use indexes |
| 46 | Secrets leakage in source, logs, tests, docs, build output, bundles | 1 | gitleaks on the diff; canary leak tests (3); history scan (3) | Zero findings |
| 47 | Error swallowing | 1 | Error Prone and PMD rules for empty catch, ESLint rules | Zero findings |
| 48 | Deployment dependencies | 4 | Staging copy check of variables, secrets and migrations | Pass |
| 49 | Inconsistent naming, misleading comments, stale docs, unclear ownership | 1 | Naming rules, Vale, lychee, ownership file check; docs freshness (4) | Zero findings |
| 50 | Observability gaps | 3 | Required logs, metrics, traces and audit events checks | Pass |
| 51 | Good architecture principles, patterns and modular monolith principles | 2 | Modulith, ArchUnit, architecture review | Rules pass |
| 52 | Logging of sensitive data, missing audit trails, weak alerts, alert fatigue, SLO coverage | 3 | Log scanners with canaries; alert and SLO coverage checks | Pass |
| 53 | Frontend state bugs, memory leaks, dangling listeners, timers | 2 | ESLint rules, component tests with cleanup checks; memory profile (3) | Zero findings |
| 54 | Hidden coupling through globals, settings, singletons, circular imports | 2 | ArchUnit, dependency-cruiser, Deptrac, rule against mutable statics | Zero findings |
| 55 | Responsive layout, browser compatibility, keyboard, focus, ARIA, contrast, screen reader | 2 | Component tests with axe, keyboard and focus tests; Playwright across browsers (3); automated audit (4) | Zero violations |
| 56 | Platform and environment incompatibilities | 3 | Clean-room CI rerun, path-handling rules | Pass |
| 57 | Flaky tests, weak assertions, missing mutation, contract, integration and end-to-end tests | 4 | Repeat runs, mutation coverage, contract and e2e inventory | No flaky test, inventory complete |
| 58 | Coverage 100%, meaningful assertions, branch, mutation and contract coverage | 2 | JaCoCo, Vitest coverage, PCOV; mutation (2, 3, 4) | 100 percent everywhere except mutation at `gates.mutation.min_score` (default 90 percent, ADR-0098), or an owner waiver (ADR-0032) |

### Further required gates

* **Pass bar.** Every test and gate (unit, integration, E2E, smoke, contract,
  fuzzing, property-based testing, line/branch/MC-DC coverage, static analysis,
  accessibility, and readiness) passes at 100 percent (ADR-0032), while
  mutation testing passes at `gates.mutation.min_score` (default 90 percent,
  ADR-0098). A flaky test is a failure. Waivers come only from the owner and
  expire.
* **Pipeline.** Each gate is a Dagger function in TypeScript that Lefthook and the
  runner both call (ADR-0033).
* **Aegis & heavy-run blocking.** Every failure and every review finding is
  posted to Aegis, open P0 and P1 issues block (part 23, ADR-0030), and every
  failed heavy run or unreviewed heavy-run fault/finding hard-blocks ALL
  commits, pushes, and releases repo-wide with zero commit-type exceptions via
  `tools/hooks/check-heavy-gate.sh` until fixed locally and re-run green or
  explicitly cleared by an unexpired owner override (part 23, ADR-0100).
* **Readiness.** A change to code needs a complete specification first
  (ADR-0031, part 23).
* **Fuzzing** of every parser of outside data: short runs in Tier 3, full in
  Tier 4 (part 13).
* **Commit message** in conventional-commit format with all mandatory core
  reviews in `Reviews:` (ten core skills in `0.7.0`–`0.9.0` per ADR-0095;
  eleven core skills adding `jit-tests` in `GATE_VERSION` `0.10.0` per
  ADR-0104; `code-review` and `qa-review` explicitly checking runtime errors
  and crash paths per ADR-0109; `tdd-review` explicitly checking hermetic,
  realistic and schema-aligned, deterministic, and redacted test fixtures per
  ADR-0110) and verified patch-bound receipt (part 17, ADR-0085).
* **Meta Infer `v1.3.0` (`Pulse` + `RacerD`) hard-blocking gate (`ADR-0104`):**
  Because Gradle 9 + Error Prone (`-Xep:NullAway:ERROR`) cannot be captured
  via `infer -- ./gradlew`, `tools/hooks/check-infer-racerd.sh` extracts
  Gradle's resolved `compileClasspath` via `printInferCompileClasspath` and runs
  `infer run --fail-on-issue -- javac @opts.txt @files.txt` (`--release 25
  --enable-preview --add-modules=jdk.incubator.vector`) as a hard blocker on
  `pre-commit` (when Java or Gradle files are staged), `pre-push`, Tier 3
  Dagger CI, and `--release`.
* **Contract, assertion, and chaos test gates (`ADR-0104`):** Google Guava
  `guava-testlib` (`EqualsTester`/`NullPointerTester`), AssertJ assertions,
  and Chaos Monkey for Spring Boot (`@Tag("chaos")` `chaosTest` under profile
  `chaos-monkey`) run inside `tasks.check` (hard-blocking commit, push, CI,
  and release), while ArchUnit bans `de.codecentric.chaos..` from
  `src/main/java`.
* **AWS CodeBuild `BUILD_GENERAL1_2XLARGE` (`eu-west-1`), `<= 15m` target / `<= 30m` hard wall-clock SLA, hung-test stall killer, full defect capture, and four-sink reporting (`ADR-0104`, `ADR-0105`, `ADR-0107`):**
  Cloud CI runs on AWS CodeBuild in `eu-west-1` (`BUILD_GENERAL1_2XLARGE`, `72`
  vCPUs / `144 GiB` RAM / `824 GB` NVMe SSD for code/hook/pipeline/release
  pushes and Dell overflow; `BUILD_LAMBDA_10GB` per-second Lambda for
  docs-only pushes). Inside `2XLARGE`, a runtime sizing script reads `nproc`
  and `/proc/meminfo` to allocate `100%` CPU and `85–90%` RAM (Java JUnit 5
  `9 × 8 = 72` concurrent threads with `chaosTest`/stateful
  `@Execution(SAME_THREAD)` protection, `pitestThreads = 72`, `StrykerJS`
  `--concurrency 48..64`, Vitest / Infection / `mutate-hooks.sh` at `72`
  workers, and Playwright at `32..48` workers), running Backend,
  Frontend/Pipeline, Shell, Meta Infer, and PHP in parallel while skipping
  untouched stacks. `< 32 GiB` hosts (including the `15 GiB` Dell) remain
  capped at `16` (`stryker --concurrency 2` on offline fallback). Whenever a
  build crosses `gates.block.target_seconds` (default `900` seconds, range `180
  to 1200`, warning and auto-split trigger) or
  `codebuild.shard.max_modules_per_build` (part 4), dynamic test splitting
  (`codebuild-tests-run` + `batch.build-fanout` / `build-list`) shards across
  parallel `2XLARGE` containers with zero sequential waves and
  `batch.fast-fail: false`. Builds run in **full defect-capture mode**
  (`batch.fast-fail: false`, Gradle `--continue`, full-run mutation across all
  mutants without stopping on the first survivor, and all parallel stacks
  finishing to completion) and stop all background daemons (`./gradlew --stop`)
  to exit the instant results and caches upload so AWS billing stops
  immediately. Per-test timeouts plus a container no-output/no-progress stall
  watchdog (`codebuild.stall_kill_minutes`, part 4) kill genuinely hung or
  deadlocked tests early, dump thread/stack diagnostics, report to all four
  sinks, and stop the container immediately without burning
  `codebuild.kill_timeout_minutes` (part 4). Any test run exceeding
  `gates.block.hard_cap_seconds` (default `1800` seconds, range `300 to 2400`,
  `BLOCK_BUDGET_EXCEEDED` failure) lets CodeBuild finish cleanly within
  `codebuild.kill_timeout_minutes` (part 4) so warm S3 caches and JUnit/JaCoCo
  Report Groups persist, then fails the SLA gate and reports atomically to live
  `aegis` (or pre-`B4` redacted spool
  `${MEANDERS_AEGIS_SPOOL_DIR:-/srv/data/meanders/aegis-spool}/defects.jsonl`),
  a redacted deduplicated `[P0]` GitHub issue (`codebuild` or `dell-ci`), and
  `ADR-0100` `status.json`. This SLA applies **strictly to test execution**,
  never mandatory core reviews, domain reviews, coding, or documentation (which
  run under liveness-only watchdogs `process.reviews_watchdog_seconds` and
  `process.subagent_watchdog_seconds`, part 17; core and domain reviews are
  never skipped). Monthly AWS CodeBuild spend stays guarded under
  `codebuild.cost.soft_warn_eur`, `codebuild.cost.hard_cutoff_eur` (automatic
  Dell fallback), and `codebuild.cost.monthly_cap_eur` (part 4, backed by AWS
  Budgets 95% IAM `codebuild:StartBuild*` deny).
* **Automatic `> 3m` (`180s`) Dell-to-CodeBuild test-type promotion (`ADR-0105`, `ADR-0107`):**
  Any gate or test type that fails to finish in `<= 3 minutes` (`180s`) on the
  Dell host (`StrykerJS`, multi-module or full-backend `PITest`, full
  `mutate-hooks.sh`, `Infection` PHP mutation, `Testcontainers`, `Playwright`,
  `Jazzer`, `Gatling`) permanently runs on AWS CodeBuild
  `BUILD_GENERAL1_2XLARGE` (governed by `gates.block.target_seconds` and
  `gates.block.hard_cap_seconds`, monthly budget via
  `codebuild.cost.monthly_cap_eur` in part 4, `€0/hr` idle) rather than on the
  Dell so the Dell host stays fast and OOM-free. Dell executes only `<= 3m`
  checks (plus emergency offline fallback when `codebuild.cost.hard_cutoff_eur`
  in part 4 trips, sharding promoted suites into per-target/per-module blocks
  within `gates.block.hard_cap_seconds` sequentially inside Tier 3's 45-minute
  Dell fallback window).
* **Dell single-heavy-test lock and `flock -n` CodeBuild overflow (`/srv/data/meanders/locks/dell-heavy-test.lock`, `ADR-0105`, `ADR-0107`):**
  Parallel subagents run code/doc edits and reviews simultaneously with zero
  completion timeout. Tiny `< 30s` checks (`bash -n`, `markdownlint`,
  small script tests) stay on Dell and bypass the lock. Medium `30s–180s`
  local gates (`./gradlew`, `vitest`, scoped `mutate-hooks.sh`, `run-all.sh`,
  `infer`, `dagger`) check the inherited lock FD /
  `MEANDERS_DELL_HEAVY_LOCK_HELD=1` re-entrancy guard **before** `flock -n`:
  Dell-only tasks (`B1-19`, `B4-27`, Runbooks, `ADR-0019` secrets) and
  `codebuild.cost.hard_cutoff_eur` (part 4) offline-fallback suites (`stryker
  --concurrency 2`, `Testcontainers`, full `mutate-hooks.sh`, multi-module
  `PITest`) wait on blocking `flock`, while non-exempt medium suites run on
  Dell if free or overflow immediately onto AWS CodeBuild
  (`tools/ci/run-codebuild-gate.sh`) when busy below
  `codebuild.cost.hard_cutoff_eur` (part 4), stopping Gradle daemons after Dell
  runs. Heavy `> 180s` gates go straight to AWS CodeBuild without touching
  Dell's queue.
* **Extended verification gates (ADR-0096, Gaps 208–219 / #112–#123):**
  * **PHP version parity:** Composer `config.platform.php` targets live
    `{FORUM_ROOT}` minimum PHP alongside local PHP 8.5+ gates; shared
    cross-language golden vectors (`contracts/xenforo/vectors.json`) pass in
    both Gradle and PHPUnit.
  * **N-1 Flyway rollback CI check:** applies expand migrations and runs the
    previous release's contract suite against the migrated schema (part 32).
  * **Property-based math invariants:** `jqwik` (Java) and `fast-check`
    (TypeScript) verify `[0, 1]` bounds, zero `NaN`s, weight sums, and
    `CanonicalUrl` idempotence across 10,000+ generated edge inputs.
  * **Realistic 60k-thread `EXPLAIN` scan detector:** weekend Stage S1/S6 fails
    unexpected large `Seq Scan` or external disk sorts exceeding `work_mem`.
  * **Playwright 200%–400% zoom reflow & grey-failure socket tests:** verify
    WCAG 1.4.10 zero overflow and clean virtual-thread/StructuredTaskScope
    cancellation on hung/slow-drip sockets.
  * **Java 25 AOT & Virtual Thread JFR gates (Gap 215, Gap 237 / ADR-0097):**
    Build-time AOT training runs under a dedicated `aot-training` profile
    (bypassing DB/SOPS network init) and emits role/heap-matched AOT caches
    (`app.aot`, `worker-day.aot`, `worker-heavy-jvm.aot`,
    `worker-heavy-native.aot`); smoke tests run with `-XX:AOTMode=on` (failing
    loudly if AOT cache misses) and assert zero `jdk.VirtualThreadPinned`
    events `> 20 ms` in integration JFR recordings.
  * **Unbounded query & model-weight license gates:** ArchUnit bans unbounded
    jOOQ `fetch()` / `SELECT` without `LIMIT` on growing tables; Tier 4
    verifies Hugging Face model-card and container OS licenses against
    GPL-3.0-or-later and executes Runbooks 1–12 against a scratch Compose stack.
* **Documentation:** Vale with the Google style package, markdownlint and lychee
  in Tier 1.
* **Build paths:** a check that no cache, output or temp path resolves to the OS
  drive (Tier 1).
* **Supply chain:** SBOM, provenance and licence checks (Tier 4, part 16).
* **Flaky-test detection:** repeated runs of the suite in Tier 4.

### Core logic

The "core logic" that must reach 100 percent line, branch, and MC/DC coverage
(with mutation at `gates.mutation.min_score`, default 90 percent per ADR-0098)
is: ranking and scoring, the methods engines and every method, the
ledger and its state machine, the settings module and its limits, the policy
rules, data safety (RLS binding, deletion mirroring, idempotency and fencing),
and the XenForo bridge's signing and placement checks. A file `core-logic.yml`
lists the packages. It marks where MC/DC applies. ADR-0032 and ADR-0098 replace
the older lower thresholds: every non-mutation test and gate passes at 100
percent everywhere and mutation passes at 90 percent everywhere, and the only
exception is a waiver that the owner grants after at most three fix attempts.

### MC/DC approach

As far as known, no mature MC/DC coverage tool exists for Java. The approach:

1. **Make decisions testable.** In core logic a compound decision lives in a
   small pure method of a rule class, with at most four conditions. An ArchUnit
   and PMD rule rejects a decision with more than four conditions, and rejects
   side effects inside a decision.
2. **Truth-table tests.** Each such decision has a test that uses a small helper
   to evaluate the decision on a set of input vectors and to prove, for each
   condition, a pair of vectors in which only that condition changes and the
   outcome changes. The helper fails the test if any condition lacks a pair.
   This is MC/DC by construction for the decision.
3. **Inventory.** A build step lists all decisions in core logic using
   bytecode analysis and fails if a decision has no truth-table test. JaCoCo
   proves line and branch coverage, and the helper proves independence.
4. **Mutation as a cross-check.** PIT with conditional-boundary, negate and
   remove-conditional mutators on core logic must reach at least
   `gates.mutation.min_score` (default 90 percent, ADR-0098). Surviving mutants
   below the bar mean the independence test is weak.
5. **Elsewhere.** Outside core logic, MC/DC is not claimed. Line and branch
   coverage still must reach 100 percent (ADR-0032) and mutation score must
   reach `gates.mutation.min_score` (default 90 percent, ADR-0098), or carry an
   owner waiver. For TypeScript and PHP, the same truth-table helper pattern
   applies to core logic of the add-on (placement checks).
6. **Review.** The build re-checks the market for a mature tool at each major
   upgrade, and an ADR records any change.

### Adapted NASA coding rules (Power of Ten)

The NASA rules were written for C. The adapted set for Java and TypeScript, each
enforced by a tool:

| # | Rule | Enforcement |
|---|---|---|
| 1 | Simple control flow. No recursion, except bounded recursion with a documented depth, and no hidden jumps | PMD and ESLint rules, a recursion check in ArchUnit |
| 2 | Every loop has a bound that is clear from the code. No unbounded `while(true)` except in a named, supervised loop with a stop condition | PMD and ESLint rules |
| 3 | No unbounded growth. Collections, queues, caches, buffers and thread pools have limits from settings | Custom rule, queue tests, memory tests |
| 4 | Functions of at most 40 lines, classes of at most 300 lines (400 lines for non-class scripts; ADR-0069), lines of at most 80 characters (code only). This rule is gate items 4 and 10 and the line-length check, not a separate check | Tier 1 checks of those items |
| 5 | Preconditions and invariants are checked at module boundaries and in core logic, with at least one assertion or validation per public method that takes input | Error Prone rule, review |
| 6 | Data has the smallest scope. No mutable statics or globals, final by default, records for data | ArchUnit, Error Prone |
| 7 | Return values and errors are always checked. No swallowed exceptions, no ignored results | Error Prone, PMD, ESLint |
| 8 | No reflection or runtime code generation tricks in core logic, no dynamic evaluation in TypeScript | ArchUnit, ESLint |
| 9 | Restricted indirection. Nullness is explicit (JSpecify, NullAway, strict TypeScript), and no `any` | NullAway, TypeScript strict |
| 10 | Everything compiles with all warnings on and zero warnings, and static analysis runs on every push | Compiler flags, Tier 2 |

An exception needs a written reason in the code and a listing in a register that
the documentation review checks.

### Test databases (ADR-0011)

Testcontainers integration suites run permanently on AWS CodeBuild
`BUILD_GENERAL1_2XLARGE` in `eu-west-1` pulling base images through
`{ECR_REGISTRY}` (and on a Docker Engine on the Dell strictly as an offline
fallback if `codebuild.cost.hard_cutoff_eur` in part 4 triggers, serialized
under `flock /srv/data/meanders/locks/dell-heavy-test.lock`) using real
PostgreSQL, OpenSearch, and Kafka in Tier 2 through Spring Boot's service
connections. Containers carry labels that seven-day pruning uses. Embedded
Postgres is not used, because it does not match RLS, AGE and extensions.

### Test strategy

Test-driven development: a behavior change starts with a failing test and a
specification change (part 17). The test pyramid is unit, integration (with
real services), contract, end-to-end and visual. Property tests (jqwik) cover
invariants. Contract tests (Spring Cloud Contract or Pact) cover APIs and
events. WireMock stands in for outside services in tests only.

### Mutation testing gate (ADR-0049, ADR-0095, ADR-0097, ADR-0098)

* **Toolchain (ADR-0021, ADR-0095, Gap 207 / #111):** PITest (Apache-2.0) for
  Java 25 modules, StrykerJS (Apache-2.0) for TypeScript dashboard and pipeline
  code, Infection (BSD-3-Clause) for PHP add-on code, and
  `tools/hooks/tests/mutate-hooks.sh` (GPL-3.0-or-later) for shell hook scripts
  (all test-time only).
* **Enforcement (Gap 235, ADR-0098, ADR-0105, ADR-0107):** Runs incrementally
  on changed files in **Tier 2** (with S3-cached `.pitest-history` and
  StrykerJS `--incremental` state in `{CODEBUILD_BUCKET}`), on changed/affected
  modules in **Tier 3**, and in full zero-cache mode across all 700 methods on
  releases and **Weekend Stage S4** (part 29). Mutation engines run in **full
  defect-capture mode** (evaluating every mutant to completion and listing
  every surviving mutant rather than exiting on the first survivor). Any
  mutation suite exceeding `3 minutes` (`180s`) on Dell (`StrykerJS`,
  multi-module or full-backend `PITest`, full `mutate-hooks.sh`, `Infection`)
  permanently runs on AWS CodeBuild `BUILD_GENERAL1_2XLARGE` (`€0/hr` idle),
  using Dell only as offline fallback (`stryker --concurrency 2` under
  `flock /srv/data/meanders/locks/dell-heavy-test.lock`) if
  `codebuild.cost.hard_cutoff_eur` (part 4) trips. The enforced mutation score
  floor is `gates.mutation.min_score` (default `90` percent, limits `80 to
  100`, computed over non-equivalent mutants: `mutants_killed * 100 >= 90 *
  (mutants_total - equivalent_count)`) per ADR-0098, while all other tests and
  coverage gates stay at 100 percent.
* **Waivers:** Scores below `gates.mutation.min_score` require an explicit,
  time-bounded owner waiver under ADR-0032.

### Ultra-quality engineering gates (ADR-0069)

* **Method-level `@SpecTrace` & deletion guard:** Every `@Test` /
  `@ParameterizedTest` declares `@SpecTrace` (no class-level fallback; unit = 1
  ID; multi-ID only on integration/E2E; internal opt-out with `reason`); CI
  blocks silent deletion or weakening of `@SpecTrace` tests.
* **Anti-cheating & real-behavior testing:** `lefthook.yml` and CI fail on
  `@Disabled`, `@Ignore`, empty `catch` blocks, `Thread.sleep` in tests,
  `// CHECKSTYLE:OFF`, or unapproved `@SuppressWarnings`. Mocking PostgreSQL,
  Flyway, or OpenSearch is banned (Testcontainers + WireMock required); PITest,
  `jqwik`, and ApprovalTests golden snapshots are mandatory.
* **Compile-time semantic, static, and null safety:** `@NullMarked` (JSpecify) +
  Error Prone + NullAway fail compilation on nullability bugs, paired with
  Meta Infer `v1.3.0` (`Pulse` interprocedural null/resource/taint checks and
  `RacerD` data-race checks via `tools/hooks/check-infer-racerd.sh`,
  `ADR-0104`); validated Java 25 value records (verified with Guava
  `EqualsTester`/`NullPointerTester` and AssertJ) prevent primitive obsession;
  sealed interfaces + exhaustive `switch` (no `default`) model lifecycles;
  schema-first jOOQ/DTO codegen replaces hand-typed SQL column strings;
  `chaosTest` (`@Tag("chaos")`, `chaos-monkey` profile) executes in
  `tasks.check` while ArchUnit bans `de.codecentric.chaos..` from
  `src/main/java`.
* **Anti-bloat & supply chain controls:** Spotless, Checkstyle/PMD (`<= 300`
  lines/class, cyclomatic complexity `<= 10`, `<= 5` params), PMD CPD, unused
  dependency/dead-code checks, locked dependencies (no unapproved bumps), plus
  SpotBugs/FindSecBugs (or Semgrep), Gitleaks, and Trivy/OWASP scans.
* **Cross-model adversarial review & blast-radius limits:** Agent changes are
  capped to one focused vertical task (`> 400` non-test changed lines flagged
  for splitting), require an isolated second-model adversarial review against
  referenced spec clauses, and follow canonical exemplar files established in
  `AGENTS.md` during the first vertical slice.

### Defect reduction and airtight reviews (Gaps 273-275)

Numeric limits live in part 27 and are not restated here.

* Changed-line mutation and flaky quarantine (Gap 273): Tier 2 runs a
  changed-line mutation gate over the push diff, and Tier 3 quarantines
  repeat-failing tests with an automatic P0 plus a repro bundle for
  bisection; uses `gates.mutation.changed_line_min` (owned by part 15;
  see part 27) and uses `gates.flaky.max_retries` (owned by part 15;
  see part 27).
* Deterministic simulation and per-family floors (Gap 274): Tier 3 runs a
  seeded single-thread simulation of Temporal workflows, Kafka outbox
  relay, and lease heartbeats, and enforces a per-family mutation floor so
  a weak family cannot hide behind a strong global average; uses
  `gates.simulation.seed` (owned by part 15; see part 27) and uses
  `gates.per_family.mutation_min` (owned by part 15; see part 27).
* Airtight review enforcement (Gap 275): the isolated registrar daemon
  signs every review receipt, the GitHub ruleset blocks merges with no
  receipt, and a daily scan auto-reverts orphan commits that slipped
  through; uses `reviews.registrar.required` (owned by part 17; see
  part 27) and uses `reviews.github_block_missing_receipt` (owned by
  part 17; see part 27).

#### Test cases

1. Given a push whose diff touches a covered line, when Tier 2 runs the
   changed-line mutation gate, then a surviving mutant on that line fails
   the push.
2. Given a seeded simulation run of the outbox relay, when the same seed
   runs again, then the event order and lease outcomes are identical.
3. Given a commit with no signed review receipt, when the push reaches the
   GitHub ruleset, then the merge is blocked and the daily orphan scan
   flags the commit for auto-revert.

#### Edge cases

* A changed-line gate sees an empty diff: the gate passes and records that
  no line needed mutation.
* A quarantined test passes on retry inside its retry budget: it stays
  quarantined until a full green Tier 3 run clears it.
* A simulation seed is rotated: recorded golden outcomes are regenerated
  under the new seed before the gate compares them.
* The registrar daemon is unreachable: pushes fail closed until the daemon
  is healthy again.

## Alternatives considered

* **SonarQube self-hosted.** Rejected: memory (brief). SpotBugs with FindSecBugs,
  PMD and CodeQL replace it (ADR-0034).
* **Embedded Postgres for tests.** Rejected: fidelity.
* **MC/DC claimed for all code.** Not realistic, and it would slow every change.
* **A commercial MC/DC tool.** Not known to exist for Java at the needed
  quality, and its licence would conflict with the project's open licence.

## Cross-cutting concerns

* **Security.** Gates include secret scanning and taint analysis.
* **Privacy.** The blocklist check for private details (part 13).
* **Observability.** Gate results and durations are metrics, and a dashboard shows
  tier times against targets.
* **Rollout.** The gates are built first (part 20, ADR-0015) and tightened as
  code arrives.

## Open questions

Open questions: none. Resolved by ADR-0029 and ADR-0032.

* **Function length.** The limit is 40 lines, and exceptions are recorded in
  the register of the Power of Ten section (ADR-0029).
* **Thresholds.** 100 percent everywhere for all non-mutation tests, coverage,
  fuzzing, PBT, static analysis, and readiness gates, with owner waivers
  (ADR-0032).
* **Mutation score.** `gates.mutation.min_score` (default 90 percent everywhere,
  with owner waivers below 90 percent; ADR-0098).
