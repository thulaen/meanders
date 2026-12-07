# Build order and maintenance

Status: Approved by the owner on 2026-12-07 (ADR-0081, ADR-0074, ADR-0089, ADR-0091, ADR-0092, ADR-0093, ADR-0095, ADR-0096, ADR-0097, ADR-0098, ADR-0099, ADR-0103, ADR-0104, ADR-0105, ADR-0107, ADR-0108, ADR-0109)
Part: 33 of the Meanders specification
Related: [part 3](03-architecture.md), [part 4](04-infrastructure.md),
[part 15](15-quality-gates.md), [part 16](16-release.md),
[part 23](23-aegis-and-quality-loop.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 27](27-configuration-registry.md), [part 29](29-test-strategy.md),
[part 31](31-runbooks.md), [part 32](32-evolution-strategy.md),
[part 34](34-operating-profile-and-resource-budget.md),
[build plan](../build-plan/README.md),
[ADR-0021](../adr/0021-library-licences-and-versions.md),
[ADR-0022](../adr/0022-java-se-25-lts.md),
[ADR-0032](../adr/0032-hundred-percent-pass-bar-and-waivers.md),
[ADR-0035](../adr/0035-java-vendor-signing-and-sibling-links.md),
[ADR-0081](../adr/0081-owner-approval-of-parts-27-to-33-and-stack-versions.md),
[ADR-0069](../adr/0069-ultra-quality-engineering-gates.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0089](../adr/0089-unified-build-stage-sequence.md),
[ADR-0097](../adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md),
[ADR-0098](../adr/0098-ninety-percent-mutation-bar-hundred-percent-all-other-gates.md),
[ADR-0099](../adr/0099-atomic-400k-context-build-task-decomposition.md),
[ADR-0103](../adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[ADR-0108](../adr/0108-three-subagent-floor-and-concurrency-cap.md),
[ADR-0109](../adr/0109-runtime-errors-checklist-and-two-subagent-cap.md)

## Purpose

This part owns the build stage order, the exit gates between stages, the
authoritative stack version table, the walking-skeleton measurement plan that
proves the unmeasured numbers of parts 25, 26, and 34, and the ongoing
maintenance calendar. Memory limits live in part 34, quality gate tiers live in
part 15, and release gates live in part 16.

## Build stages and exit gates

A build stage (`B0`, `B0.5`, and `B1` to `B5`; ADR-0089) is a step of the build
order. Under ADR-0091 (amending ADR-0001 and ADR-0081 item 5), all three former
product phases consolidate into one full Release 1 delivered across `B0`–`B5`.
Implementation proceeds strictly in stage order after specification approval
(ADR-0031). No stage begins until the
previous stage's exit gate passes at 100 percent (ADR-0032), and a stage starts
only when every module, method and behavior it builds is specified (part 17).
This stage order supersedes earlier prose in part 23 that placed `aegis` before
product code (ADR-0089): agents read the latest gate results and GitHub Issues
until `aegis` ships in Stage B4.

| Build stage | Scope (layer order of part 25) | Exit gate |
|---|---|---|
| B0: Spec readiness | Parts 1 to 34 and all 70 method families (700 methods, ADR-0091) approved by the owner; `check-readiness.sh --all` (R1–R6, R12, R14) green; zero open conflicts (ADR-0090, ADR-0096) | No Draft part; zero open questions; zero open P0/P1 issues |
| B0.5: Pipeline & host hardening (ADR-0089, ADR-0071 Steps 1–2, ADR-0095, ADR-0096) | Provision locked host toolchains on `/srv/data` on the Dell: Amazon Corretto 25 (`JDK 25`), Gradle 9.x wrapper, Node 24 LTS, `pnpm 10.x`, Dagger, plus Tier 1 pending tools (Vale, markdownlint, lychee, gitleaks, function-length rule, and the Gap 193 / #97 encoding-aware privacy scanner); verify PHP 8.5+, Composer 2.x (`config.platform.php` set to live `{FORUM_ROOT}` PHP version, Gap 208 / #112), Docker Engine (`RequiresMountsFor={DATA_ROOT}`, `chattr +i` empty mountpoint, `time-sync.target`, `daemon.json` log rotation, `swapoff`, `vm.max_map_count >= 262144`, `nofile`, `pids_limit`, cgroup v2 `Delegate=memory cpu pids`, rootless CI cgroup slice binding, `NUT`/`apcupsd` UPS listener, disabled surprise `02:00` `unattended-upgrades` reboots, isolated Linux-user receipt-registrar daemon; Gaps 140, 161–167, 170, 183), `lefthook`, and `/srv/data` cache paths; run and record the Corretto 25, Dagger rootless-sandbox (ADR-0033), and `resources.cap_gb` (part 34) build spikes; enable Tier 3 Dagger CI (`pipeline/`) under a scoped service identity and GitHub path protection on `tools/hooks/`, `.claude/`, and `lefthook.yml`; verify R13, R14, and `StrykerJS`/`Infection`/`mutate-hooks.sh` in CI | `java -version` (Corretto 25), `node -v` (24 LTS), `pnpm -v` (10.x), `php -v` (8.5+), `composer -V`, `docker info`, host kernel/mount/swap/cgroup checks, `lefthook version`, `/srv/data` cache paths, Corretto 25 / Dagger rootless-sandbox / `resources.cap_gb` build spikes, Tier 3 Dagger CI with R13/R14, and GitHub path protection on hooks/skills/`lefthook.yml` all pass at 100 percent |
| B1: Walking skeleton | `kernel`, `security`, `observability`, `settings`, `storage`, `jobs`, `operations`, the 16-service Compose stack (including 24/7 `loki` and `tempo`, ADR-0093), a script-level weekend stage runner under `tools/` and the measurement harness | Slice 1 BDD scenarios pass (part 29); the measurement report of the services that exist passes (including staged CoreNLP Pass 1/Pass 2 heap proof in `Heavy-JVM`, ADR-0092); Modulith `verify()` and ArchUnit green; canonical exemplar files committed (ADR-0069) |
| B2: Data and retrieval | `modelhub`, `xenforo`, `google`, `nlp` (including Stanford CoreNLP & Qwen BPE tokenizer, ADR-0092), `embedding`, `knowledge`, `linkgraph`, `retrieval`, `searchmodel` (including Search Status `LinkAdaptationProfile` emission per ADR-0105), `policy` | Slice 2 and Slice 3 BDD scenarios pass (part 29); WireMock and Testcontainers suites green at 100 percent; mutation score `>= gates.mutation.min_score` (part 15, ADR-0098); the measurement report is repeated for the services that now exist |
| B3: Engines and decisions | `contentmethods` (`C1`–`C20`), `linkmethods` (`L1`–`L30`, consuming `B2` `searchmodel` `LinkAdaptationProfile` cleanly in layer order per ADR-0105), `ranking`, `meta` (`M1`–`M20`), `ledger`, `bridge`, and `xenforo/` add-on (all 700 methods, ADR-0091) | Slice 4, Slice 5, and Slice 6 BDD scenarios pass; golden regression baseline and `contracts/xenforo/vectors.json` green (part 32) |
| B4: Top surfaces and Aegis | `mcp` (including Agent Diagnostic MCP Toolkit, ADR-0093, and clean-session taint barrier + Async Approval Inbox, ADR-0094), `web` dashboard, the `aegis` service, the weekend stage runner as an Aegis-driven service | Slice 7 BDD scenarios pass; axe-core + 200%–400% zoom reflow zero violations; `reference/plugin` consumer contracts green; weekend stages S1 to S6 green; the full 24-hour soak of all 16 services passes |
| B5: Hardening and release | Full Tier 3 and Tier 4 suites, Gatling load test, executable Runbooks 1–12 verification (Gap 219 / #123), restore drill, model/OS license gate, SBOM and signing | All seven release gates (part 16) pass; all 700 methods active (ADR-0091); zero open P0/P1 issues |

Mapping to Release 1 (ADR-0091, amending ADR-0001 and ADR-0081 item 5). Build
stages `B0` through `B5` follow the module dependencies of part 25 so all 700
methods, the XenForo add-on, internal linking, the learned ranker, the
autotuner, Stanford CoreNLP, 24/7 Grafana LGTM observability, and all 275 gaps
ship active in Release 1 once `B1`–`B5` pass. Individual features stay behind
OpenFeature flags (part 32) strictly while unbuilt during `B1`–`B4` development
and graduate before Release 1 launch. Post-Release-1 evolution (`v2`, `v3`,
`v4`) adds multi-site onboarding, remote GPU workers, and expanded-host
`pyroscope` under part 32.

## Atomic 400k-token task decomposition (ADR-0099)

Every build stage after `B0` (`B0.5` through `B5`) is decomposed into small,
self-contained atomic tasks in [docs/build-plan/README.md](../build-plan/README.md)
so no single task spans multiple days or exceeds a **400,000-token context
window** (targeting `80k to 280k` tokens per fresh session, leaving at least 30
percent headroom for reading, coding, `GanitEvolve`, and all mandatory reviews).

| Stage | Atomic task plan | Task count | Notes |
|---|---|---|---|
| `B0.5` | [B0.5-pipeline-and-host.md](../build-plan/B0.5-pipeline-and-host.md) | 16 (`B0.5-01`..`B0.5-15` + `B0.5-EXIT`) | Host toolchains, cgroups, egress proxy, `meanders-ctl`, 3 spikes, Dagger CI, path protection |
| `B1` | [B1-walking-skeleton.md](../build-plan/B1-walking-skeleton.md) | 20 (`B1-01`..`B1-19` + `B1-EXIT`) | Gradle skeleton, synthetic corpus, core modules, 16-service Compose stack, Slice 1 BDD, measurement harness |
| `B2` | [B2-data-and-retrieval.md](../build-plan/B2-data-and-retrieval.md) | 27 (`B2-01`..`B2-26` + `B2-EXIT`) | `modelhub`, `xenforo`, `google`, `nlp` (CoreNLP + Qwen BPE + late chunking), `embedding`, `knowledge`, `linkgraph`, `retrieval`, `policy` (OPA/Z3/ADR-0056/ADR-0063), `searchmodel` |
| `B3` | [B3-engines-and-decisions.md](../build-plan/B3-engines-and-decisions.md) | 104 (`B3-01`..`B3-103` + `B3-EXIT`) | `settings.yaml` extractor/codegen, engine SPIs, 70 single-family modules (`C1`–`C20`, `L1`–`L30`, `M1`–`M20`), `ranking`, `meta` (autotuner + ADR-0059 synthesis), `ledger`, `bridge`, `xenforo/` add-on |
| `B4` | [B4-surfaces-and-aegis.md](../build-plan/B4-surfaces-and-aegis.md) | 28 (`B4-01`..`B4-27` + `B4-EXIT`) | `mcp`, `web` backend REST/SSE/OpenAPI + all 14 `frontend/` dashboard pages, isolated `backend/aegis/` service & weekend runner, 24-hour 16-service soak, Slice 7 BDD |
| `B5` | [B5-hardening-and-release.md](../build-plan/B5-hardening-and-release.md) | 26 (`B5-01`..`B5-25` + `B5-EXIT`) | 4-language mutation audit (`>= gates.mutation.min_score`), fuzzing, load, chaos, Runbooks 1–12 drills, SBOM/signing, flag graduation & gain-rule eval, enterprise linking SLO spikes, enterprise judgement upgrades, defect-reduction and airtight-review spikes (Gaps 273–275), all 7 release gates |
| **Total** | **6 stage plans** | **221 atomic tasks** | One focused commit on `main` per task (`<= 400` non-test lines, zero hidden context) |

Every atomic task card declares `Task ID`, `Stage`, `Depends On`, `Owning
Module / Paths`, `Required Reading`, `REQ IDs`, `Deliverable`, `Verification
Commands`, and `Est. Context Budget`, orchestrates at least
`process.min_subagents_per_task` (part 17) distinct non-overlapping subagents
(verified via distinct session IDs in `0.10.0+` receipts under `ADR-0109`)
while staying within the concurrent running subagent cap
(`process.max_concurrent_subagents`, part 17, running additional reviewers
sequentially one at a time so zero reviews are skipped), with liveness-only
subagent watchdogs (`process.subagent_watchdog_seconds`,
part 17; re-arming if healthy with zero timeout on thinking, coding, docs, or
reviewing) and zero concurrent edits to the same file (`ADR-0104`, `ADR-0105`,
`ADR-0108`, `ADR-0109`),
and passes `100` percent on every non-mutation gate plus
`>= gates.mutation.min_score` on mutation testing (ADR-0098) within the test/CI
execution placement warn/auto-split target and hard wall-clock budget
(`gates.block.target_seconds` and `gates.block.hard_cap_seconds`, part 15)
across Dell and AWS CodeBuild `BUILD_GENERAL1_2XLARGE` in `eu-west-1`
(`codebuild.shard.max_modules_per_build` and `codebuild.cost.*` spend guard in
part 4) before commit. Stage `N+1` starts only
after Stage `N`'s `*-EXIT` task passes.

## Authoritative stack version table

The owner chose the versions in ADR-0081 (Gradle 9.x, Node 24 LTS, pnpm 10.x,
Kafka 4.x, OpenSearch 3.x, PHP 8.5 or newer, Spring Boot 4.2.0, Spring
Modulith 2, PostgreSQL 19) and ADR-0022 and ADR-0035 chose Java 25. Rows with
"latest pinned digest" are pinned to the current stable release at the time of
the first build, and the pin is then locked. All versions are locked in build files (`gradle/libs.versions.toml`,
`package.json`, `composer.json`, Compose image digests). Version bumps require
owner approval (ADR-0021, ADR-0069).

| Component | Locked version / distribution | Notes |
|---|---|---|
| Java runtime and JDK | Java 25 LTS (Amazon Corretto 25) | ADR-0022, ADR-0035 |
| Application framework | Spring Boot 4.2.0 | Virtual threads, `@NullMarked`, ADR-0081 |
| Modular monolith | Spring Modulith 2.x (aligned with Spring Boot 4.2.0) | Outbox registry and module verification (part 25) |
| Primary database | PostgreSQL 19 (with Apache AGE extension) | ADR-0010, pinned container digest |
| Search and vector store | OpenSearch 3.x (latest pinned LTS digest) | ADR-0009, blue/green aliases (part 32) |
| Event broker | Apache Kafka 4.x (KRaft mode, pinned digest) | Outbox relay and Aegis intake (ADR-0075) |
| Workflow engine | Temporal Server (latest pinned stable digest) | Multi-step durable workflows (ADR-0075) |
| Policy engine | Open Policy Agent (OPA, latest pinned digest) | Fail-closed policy evaluation (part 28) |
| Build and frontend | Gradle 9.x, Node 24 LTS, pnpm 10.x, TypeScript 5.x (`pipeline/`) and TypeScript `6.0.x` (`frontend/`), Angular `22.3.2` (`@angular/core@22.3.2`, `@angular/material@22.3.2`, `@angular/cdk@22.3.2`, `@angular/build` `^22.3.0`, `vitest@^4.0.8` in `frontend/`) | Caches on `/srv/data`; ADR-0081, ADR-0103 |
| XenForo add-on tooling | PHP 8.5 or newer for local gates (`config.platform.php` set to live `{FORUM_ROOT}` PHP version, Gap 208 / #112), Composer 2.x, PHPStan max level, Infection | ADR-0081, ADR-0095, `contracts/xenforo/vectors.json` verified (part 32) |
| Deep NLP & tokenization | Stanford CoreNLP (latest pinned GPLv3 release, isolated subprocess in `Heavy-JVM` staged passes), Apache OpenNLP (Apache-2.0, lightweight sentence/token fallback), Java Qwen BPE / ONNX WordPiece tokenizer (Apache-2.0/MIT) | ADR-0021, ADR-0092, ADR-0097 (Gaps 137, 237, 241) |
| Java math, statistics, graph & SMT | Apache Commons Statistics & Numbers (Apache-2.0, distributions/tests), Hipparchus (Apache-2.0, matrices/linear algebra/optimization), JGraphT (EPL-2.0/LGPL-2.1, graph algorithms), Z3 Java bindings (MIT, SMT constraint verification) | ADR-0036, ADR-0054, ADR-0097 (Gap 237) |
| Java ML, ranking & ONNX runtime | XGBoost4J / LightGBM (Apache-2.0/MIT, LambdaMART & GBDT surrogates in Release 1), Tribuo (Apache-2.0, calibration/classification), Smile (GPLv3 core modules only; never `serve`/`studio` per ADR-0021) & Tablesaw (Apache-2.0, analytics), ONNX Runtime Java (MIT, strictly in `onnx`/`worker` containers) | ADR-0021, ADR-0075, ADR-0097 (Gap 237) |
| Local AI runtimes & pinned weights | `llama.cpp` server (MIT, pinned container digest), `Qwen3-Embedding-0.6B` / `Qwen3-Reranker-0.6B` / `Qwen3-4B` GGUF weights (Apache-2.0, SHA-256 pinned), ONNX Learned Sparse (`neural_sparse` v3-gte / SPLADE-v3 doc-only, SHA-256 pinned), Stanford CoreNLP English model JARs (`{DATA_ROOT}/models/corenlp/`, SHA-256 pinned) | ADR-0052, ADR-0087, ADR-0092, ADR-0097 (Gaps 180, 237, 241) |
| Windows MCP stdio bridge | `mcp-remote` (MIT, pinned npm version) | ADR-0008, ADR-0097 (Gap 237) |
| Mutation & property testing | `PITest` (Java), `StrykerJS` (`@stryker-mutator/core`, TS/Angular), `Infection` (PHP), `tools/hooks/tests/mutate-hooks.sh` (shell), `jqwik` (Java), `fast-check` (TS) | ADR-0049, ADR-0095, ADR-0098 (`gates.mutation.min_score`), ADR-0103, Gaps 207, 211 / #111, #115 |
| Static analysis, contract, assertion & chaos testing | Meta Infer `v1.3.0` (`infer-linux-x86_64-v1.3.0.tar.xz`, `sha256: 02be62ba931cb43e2d42bbf7abf4bd9a410cf8464cce5453934e25c90a825850`, `Pulse` + `RacerD`), Google Guava (`33.8.0-jre` + `guava-testlib`), AssertJ (`3.27.7`), Chaos Monkey for Spring Boot (`4.0.0`, `chaos-monkey` profile) | Locked in `backend/gradle/libs.versions.toml` and `/srv/data/meanders/tools/`; ArchUnit bans `de.codecentric.chaos..` from `src/main/java`; ADR-0021, ADR-0069, ADR-0104 |
| Observability stack (Grafana LGTM) | Grafana, Prometheus, custom `ocb`-built OpenTelemetry Collector, Grafana Loki (24/7), Grafana Tempo (24/7), optional Pyroscope (`resources.cap_gb >= 20.0`) (all pinned digests; Prometheus and OpenTelemetry Collector Apache-2.0, Grafana/Loki/Tempo/Pyroscope AGPL-3.0 standalone containers) | ADR-0034, ADR-0093, ADR-0097 (Gap 249), part 30, part 34 |
| Host power safety | Linux UPS daemon (`nut` or `apcupsd`) wired to Runbook 2 | ADR-0096, Gap 162 / #66 |

## Walking-skeleton measurement plan

Build stage B1 builds a minimal end-to-end walking skeleton across the Compose
stack to replace initial estimates in parts 25, 26, and 34 with measured numbers
before feature work scales up, driven by the committed clean-room synthetic
bootstrap corpus (`contracts/fixtures/synthetic-forum/`, part 29, Gap 260 /
ADR-0097) so Stages `B1`–`B4` and Tier 3 CI run full load, cold-start, and soak
proofs without live forum credentials. A service that does not exist yet is
measured at the gate of the build stage that builds it, and the soak of B4
covers all 16 day-state services (including 24/7 `loki` and `tempo`, ADR-0093)
plus B1/B2 JFR heap measurement proving Stanford CoreNLP Pass 1 and Pass 2 stay
inside `Heavy-JVM`'s isolated subprocess caps (`REQ-34-020`, ADR-0092, ADR-0097):

| Measurement target | Source part | How it is measured | Pass criterion |
|---|---|---|---|
| Per-service non-reclaimable memory in day state | Part 34 | 24-hour soak under synthetic load sampling `meanders.cgroup.memory.non_reclaimable_bytes` (part 30) | Every service stays within its part 34 limit and total stays below the admission ceiling |
| Heavy-window transition and worker ceiling | Part 34, Part 26 | Execute full enter/leave transition sampling parent cgroup memory at every step | Parent total never exceeds `resources.cap_gb`; drain completes within `lifecycle.shutdown_timeout_seconds` |
| Lease heartbeat and fencing latency | Part 26 | Run 100 concurrent lease claims and forced expiry in Testcontainers | Zero double-claims; stale fencing token rejected 100 percent of the time |
| Outbox resubmission and startup order | Part 25 | Kill `app` after commit before Kafka relay; restart and measure recovery time | Zero lost events; resubmission triggers after `events.resubmit_after_seconds` |
| Weekend stage S1 memory footprint | Part 29, Part 34 | Run Stage S1 with the script-level runner inside its stage cgroup | Peak memory stays within `resources.test_stage_ceiling_gb` |

If any measured value exceeds its initial budget in part 34, part 34 and its
arithmetic proof are updated and approved by the owner before build stage B2 begins
(ADR-0076).

## Maintenance calendar

Part 23 owns the cadence table of scans, drills and reports (daily, weekly,
quarterly), and this calendar lists the items it adds. Part 31 owns the key
rotation steps. Agents remind the owner in chat whenever the application is running and any
scheduled scan, gate run, restore drill, or waiver is overdue (part 23).

| Cadence | Activity | Owner / Runner | Evidence |
|---|---|---|---|
| Weekly (weekend) | Staged weekend test suites S1 to S6 (part 29, ADR-0079, ADR-0080) | Automated runner on Dell | Weekend report written when the run ends or at `weekend.window_end`, kept in Aegis, and shown by `operations` while Aegis is stopped (part 30) |
| Weekly | Docker image prune (images older than 7 days, ADR-0011) and disk check | `operations` / cron | Free space above `storage.free_warn_pct` (part 4) on `{DATA_ROOT}` |
| Monthly | Dependency vulnerability scan (OWASP Dependency-Check, Trivy, CodeQL) and lockfile review | Agent + Owner approval for bumps | Zero unwaived High/Critical findings |
| Monthly | Feature flag expiry audit (part 32) and Aegis waiver review (ADR-0032) | Agent + Owner | Zero expired flags or overdue waivers |
| Quarterly | Tier 4 backup restore drill on scratch target (Runbook 5, part 31) | Operator / Agent | RTO/RPO drill report saved in Aegis |
| Quarterly | Synthetic test-data refresh and anonymization blocklist check (part 14) | Automated job | Blocklist scan passes with zero leaks |
| Annual | Clean-OS Cold Bootstrap rehearsal (Runbook 12, Gap 232 / #136) | Operator / Agent | Blank Ubuntu VM/scratch rebuild passes Stage B0.5 + Runbook 11 with zero undocumented tweaks |
| On schedule or on demand | Credential, KEK/DEK envelope, and Ed25519 key rotation (Runbook 10, part 31, ADR-0088, Gap 184 / #88) | Owner | `audit_log` rotation entries |

## Test cases

1. Attempt to start a B2 task while the B1 exit gate check is failing;
   expect the build stage gate check to block (REQ-33-001).
2. Verify build files against the authoritative stack version table (ADR-0081,
   ADR-0103: Java 25 Corretto, Spring Boot 4.2.0, Spring Modulith 2, PostgreSQL
   19, Gradle 9.x, Node 24 LTS, pnpm 10.x, Angular 22.3.2, Angular Material
   22.3.2, Kafka 4.x, OpenSearch 3.x); expect a Tier 2 version-lock check to
   fail on an unapproved bump (REQ-33-002).
3. Run the B1 walking-skeleton measurement suite across all 5 targets;
   expect a structured measurement report proving part 25, part 26, and part 34
   bounds (REQ-33-003).
4. Simulate an overdue quarterly restore drill (> 90 days since last report)
   and an overdue Aegis waiver; expect the maintenance reminder check to flag
   both to the owner in chat (REQ-33-004).
5. Audit `docs/build-plan/` (`README.md` plus `B0.5` through `B5`) against
   ADR-0099: verify all 221 atomic tasks (`16 + 20 + 27 + 104 + 28 + 26`),
   verify every `Required Reading` path and `REQ-*` citation exists, verify
   every method family `C1`–`C20`, `L1`–`L30`, and `M1`–`M20` has its own
   dedicated atomic task in `B3`, and verify every task declares a context
   budget `<= 400k` tokens and depends strictly on topologically prior
   (acyclic) task or stage-exit IDs (REQ-33-006).
6. Verify `ADR-0104` locked pins in `backend/gradle/libs.versions.toml` and
   `/srv/data/meanders/tools/`: Google Guava `33.8.0-jre` + `guava-testlib`,
   AssertJ `3.27.7`, Chaos Monkey for Spring Boot `4.0.0`, and Meta Infer
   `v1.3.0` (`sha256: 02be62ba931cb43e2d42bbf7abf4bd9a410cf8464cce5453934e25c90a825850`);
   expect `verifyVersionLocks` and Infer checksum verification to fail on any
   unapproved bump or tampered archive (REQ-33-007).
7. Verify `ADR-0105`, `ADR-0107`, `ADR-0108`, and `ADR-0109` build-stage
   ordering and operational guardrails: `searchmodel` in `B2` emits
   `LinkAdaptationProfile`
   before `linkmethods` in `B3` consumes it (acyclic layer order), while
   build-plan execution enforces the global test SLA
   (`gates.block.target_seconds` and `gates.block.hard_cap_seconds` in part 15),
   hung-test stall killer and AWS kill-switch (`codebuild.stall_kill_minutes`
   and `codebuild.kill_timeout_minutes` in part 4), full defect capture, AWS
   CodeBuild dual spend guard (`codebuild.cost.*` in part 4), liveness-only
   subagent/review watchdogs (`process.subagent_watchdog_seconds` and
   `process.reviews_watchdog_seconds` in part 17), the concurrent running
   subagent cap (`process.max_concurrent_subagents` in part 17), and the
   distinct subagent session floor (`process.min_subagents_per_task` in
   part 17) in review receipts (REQ-33-008).

## Edge cases

* A dependency security patch is required for a Critical CVE between monthly
  reviews: an out-of-band patch is prepared immediately, presented to the owner
  for lockfile approval, and shipped through the normal Tier 1–3 gates.
* Walking-skeleton measurement reveals a service exceeds its part 34 limit:
  build stage B2 does not start until part 34 is amended (lowering another limit or
  optimizing the service) and the arithmetic proof holds again.
* An atomic task in `docs/build-plan/` discovers unexpected scope pushing it
  above 400 non-test changed lines or `280k` estimated tokens: the agent stops
  before implementation, splits the card into two sequential atomic tasks in
  the stage plan file with explicit dependencies, and updates the stage task
  count in `docs/build-plan/README.md` and part 33.
* A Meta Infer archive fails SHA-256 verification or an unapproved Guava,
  AssertJ, or Chaos Monkey version enters `libs.versions.toml`: host setup and
  `verifyVersionLocks` fail closed before builds run.

## Module contract

No runtime module owns build order; build and version-lock checks live in
Gradle and CI, and maintenance reminder tracking lives in `operations` and
`aegis` (part 23).

## Open questions

None. The locked versions are recorded in ADR-0081, ADR-0022 and ADR-0035, and
memory bounds cite part 34.
