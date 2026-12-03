# Build order and maintenance

Status: Approved by the owner on 2026-12-03 (ADR-0081, ADR-0074, ADR-0089)
Part: 33 of the Meanders specification
Related: [part 3](03-architecture.md), [part 4](04-infrastructure.md),
[part 15](15-quality-gates.md), [part 16](16-release.md),
[part 23](23-aegis-and-quality-loop.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 27](27-configuration-registry.md), [part 29](29-test-strategy.md),
[part 31](31-runbooks.md), [part 32](32-evolution-strategy.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0021](../adr/0021-library-licences-and-versions.md),
[ADR-0022](../adr/0022-java-se-25-lts.md),
[ADR-0032](../adr/0032-hundred-percent-pass-bar-and-waivers.md),
[ADR-0035](../adr/0035-java-vendor-signing-and-sibling-links.md),
[ADR-0081](../adr/0081-owner-approval-of-parts-27-to-33-and-stack-versions.md),
[ADR-0069](../adr/0069-ultra-quality-engineering-gates.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0089](../adr/0089-unified-build-stage-sequence.md)

## Purpose

This part owns the build stage order, the exit gates between stages, the
authoritative stack version table, the walking-skeleton measurement plan that
proves the unmeasured numbers of parts 25, 26, and 34, and the ongoing
maintenance calendar. Memory limits live in part 34, quality gate tiers live in
part 15, and release gates live in part 16.

## Build stages and exit gates

A build stage (`B0`, `B0.5`, and `B1` to `B5`; ADR-0089) is a step of the build
order. It is not a product phase: the product phases and releases of ADR-0001
and part 1 stay as they are (ADR-0081). Implementation proceeds strictly in
stage order after specification approval (ADR-0031). No stage begins until the
previous stage's exit gate passes at 100 percent (ADR-0032), and a stage starts
only when every module, method and behavior it builds is specified (part 17).
This stage order supersedes earlier prose in part 23 that placed `aegis` before
product code (ADR-0089): agents read the latest gate results and GitHub Issues
until `aegis` ships in Stage B4.

| Build stage | Scope (layer order of part 25) | Exit gate |
|---|---|---|
| B0: Spec readiness | Parts 1 to 34 and all 45 method families approved by the owner; `check-readiness.sh --all` (R1–R6, R12, R14) green; zero open conflicts (ADR-0090) | No Draft part; zero open questions; zero open P0/P1 issues |
| B0.5: Pipeline & host hardening (ADR-0089, ADR-0071 Steps 1–2) | Provision locked host toolchains on `/srv/data` on the Dell: Amazon Corretto 25 (`JDK 25`), Gradle 9.x wrapper, Node 24 LTS, `pnpm 10.x`, Dagger, plus Tier 1 pending tools (Vale, markdownlint, lychee, gitleaks); verify PHP 8.5+, Composer 2.x, Docker Engine, `lefthook`, and `/srv/data` cache paths; run and record the Corretto 25, Dagger rootless-sandbox (ADR-0033), and `resources.cap_gb` (part 34) build spikes; enable Tier 3 Dagger CI (`pipeline/`) under a scoped service identity and GitHub path protection on `tools/hooks/`, `.claude/`, and `lefthook.yml`; verify R13 and R14 in CI | `java -version` (Corretto 25), `node -v` (24 LTS), `pnpm -v` (10.x), `php -v` (8.5+), `composer -V`, `docker info`, `lefthook version`, `/srv/data` cache paths, Corretto 25 / Dagger rootless-sandbox / `resources.cap_gb` build spikes, Tier 3 Dagger CI with R13/R14, and GitHub path protection on hooks/skills/`lefthook.yml` all pass at 100 percent |
| B1: Walking skeleton | `kernel`, `security`, `observability`, `settings`, `storage`, `jobs`, `operations`, the Compose stack, a script-level weekend stage runner under `tools/` and the measurement harness | Slice 1 BDD scenarios pass (part 29); the measurement report of the services that exist passes; Modulith `verify()` and ArchUnit green; canonical exemplar files committed (ADR-0069) |
| B2: Data and retrieval | `modelhub`, `xenforo`, `google`, `nlp`, `embedding`, `knowledge`, `linkgraph`, `retrieval`, `searchmodel`, `policy` | Slice 2 and Slice 3 BDD scenarios pass (part 29); WireMock and Testcontainers suites green; zero surviving mutants on changed classes; the measurement report is repeated for the services that now exist |
| B3: Engines and decisions | `contentmethods`, `linkmethods`, `ranking`, `meta`, `ledger`, `bridge` | Slice 4, Slice 5, and Slice 6 BDD scenarios pass; golden regression baseline recorded (part 32) |
| B4: Top surfaces and Aegis | `mcp`, `web` dashboard, the `aegis` service, the weekend stage runner as an Aegis-driven service | Slice 7 BDD scenarios pass; axe-core zero violations; `reference/plugin` consumer contracts green; weekend stages S1 to S6 green; the full 24-hour soak of all 14 services passes |
| B5: Hardening and release | Full Tier 3 and Tier 4 suites, Gatling load test, restore drill, SBOM and signing | All seven release gates (part 16) pass; zero open P0/P1 issues |

Mapping to the product phases of ADR-0001. The order of build stages follows
the module dependencies of part 25, so modules of later product phases (for
example `ranking`) exist before the release that enables them. Their unfinished
features stay hidden behind feature flags (part 32), and a release enables only
the features of its product phase. Release 1 (product Phase 1) is released when
B1 to B5 pass with the Phase 1 flags on. Releases 2 and 3 enable the Phase 2
and Phase 3 flags after their own gates (part 16).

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
| Build and frontend | Gradle 9.x, Node 24 LTS, pnpm 10.x, TypeScript 5.x | Caches on `/srv/data` |
| XenForo add-on tooling | PHP 8.5 or newer for the gates and the test forum, Composer 2.x, PHPStan max level | ADR-0081 (owner choice and its risk), `reference/plugin` contract verified (part 32) |
| Observability stack | Grafana, Prometheus, OpenTelemetry Collector (pinned digests) | ADR-0034, part 30 |

## Walking-skeleton measurement plan

Build stage B1 builds a minimal end-to-end walking skeleton across the Compose
stack to replace initial estimates in parts 25, 26, and 34 with measured numbers
before feature work scales up. A service that does not exist yet is measured at
the gate of the build stage that builds it, and the soak of B4 covers all 14
services:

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
| On schedule or on demand | Credential and Ed25519 key rotation (Runbook 10, part 31, ADR-0088) | Owner | `audit_log` rotation entries |

## Test cases

1. Attempt to start a B2 task while the B1 exit gate check is failing;
   expect the build stage gate check to block (REQ-33-001).
2. Verify build files against the authoritative stack version table (ADR-0081:
   Java 25 Corretto, Spring Boot 4.2.0, Spring Modulith 2, PostgreSQL 19, Gradle
   9.x, Node 24 LTS, pnpm 10.x, Kafka 4.x, OpenSearch 3.x); expect a
   Tier 2 version-lock check to fail on an unapproved bump (REQ-33-002).
3. Run the B1 walking-skeleton measurement suite across all 5 targets;
   expect a structured measurement report proving part 25, part 26, and part 34
   bounds (REQ-33-003).
4. Simulate an overdue quarterly restore drill (> 90 days since last report)
   and an overdue Aegis waiver; expect the maintenance reminder check to flag
   both to the owner in chat (REQ-33-004).

## Edge cases

* A dependency security patch is required for a Critical CVE between monthly
  reviews: an out-of-band patch is prepared immediately, presented to the owner
  for lockfile approval, and shipped through the normal Tier 1–3 gates.
* Walking-skeleton measurement reveals a service exceeds its part 34 limit:
  build stage B2 does not start until part 34 is amended (lowering another limit or
  optimizing the service) and the arithmetic proof holds again.

## Module contract

No runtime module owns build order; build and version-lock checks live in
Gradle and CI, and maintenance reminder tracking lives in `operations` and
`aegis` (part 23).

## Open questions

None. The locked versions are recorded in ADR-0081, ADR-0022 and ADR-0035, and
memory bounds cite part 34.
