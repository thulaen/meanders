# Meanders specification

This directory holds the Meanders specification, one design document per
part. The [handoff brief](../handoff-brief.md) is the input. Accepted
[ADRs](../adr/README.md) override it where they differ.

## Outline

The owner approved this outline in the build conversation on 2026-12-01, with
four changes from the first proposal, plus part 21 added later (ADR-0018):
DataForSEO is removed (ADR-0005),
publishing and the second project are dropped (ADR-0006, ADR-0007), a
bootstrap part is added (part 20) and a patent research appendix is added
(appendix A, ADR-0014). Part numbers stay fixed so other documents can link
to them.

| Part | Title | Purpose | Status |
|---|---|---|---|
| 0 | Index and reading guide | Map of the specification and the status of each part. | This file |
| 1 | [Context, goals, non-goals](01-context-goals-non-goals.md) | Design-doc framing, first release scope, success measure (`ADR-0103`, `ADR-0104`, `ADR-0107`). | Approved 2026-12-06 |
| 2 | [Domain model and glossary](02-domain-model-and-glossary.md) | Core entities, site identifier, multi-site readiness. | Approved 2026-12-04 |
| 3 | [Architecture](03-architecture.md) | Modules, boundaries, schemas, plug-in format, process isolation, compute backend, workers. | Approved 2026-12-03 |
| 4 | [Infrastructure](04-infrastructure.md) | Topology, storage and drives, caches, serverless AWS CodeBuild in `eu-west-1` (`BUILD_GENERAL1_2XLARGE` + `BUILD_LAMBDA_10GB`, 8 accelerators, 3-layer cache, `45m` kill-switch + `5m` stall killer + immediate post-upload exit, full defect capture, dual `€50/mo` spend cap with `€45` Dell fallback and 95% IAM deny, 7-day / `2 GB` compact artifact pruning; `ADR-0107`), updates (operating profile and memory budget live in part 34). | Approved 2026-12-06 |
| 5 | [Data and integrations](05-data-and-integrations.md) | Google OAuth, quotas, XenForo sync, ledger migration, retention. | Approved 2026-12-04 |
| 6 | [Language and retrieval](06-language-and-retrieval.md) | The 28 NLP techniques, Stanford CoreNLP, retrieval, knowledge graph, link graph. | Approved 2026-12-04 |
| 7 | [Methods framework](07-methods-framework.md) | Plug-in interface for all 700 methods and meta-algorithms, including bounded `LinkAdaptationProfile` integration inside `M1`/`M5` (`ADR-0105`). | Approved 2026-12-06 |
| 8 | [Ranking, learning, evaluation](08-ranking-learning-evaluation.md) | Pipeline, autotuner, labeled set, shadow mode (`nDCG@10`/`Precision@6` link-adaptation validation per `ADR-0105`), model registry. | Approved 2026-12-06 |
| 9 | [Ledger and planning](09-ledger-and-planning.md) | Port of the plugin rules as settings and policy. | Approved 2026-12-04 |
| 10 | [XenForo add-on](10-xenforo-add-on.md) | Flow, signing, health panel, GA4 tagging, test forum. | Approved 2026-12-04 |
| 11 | [MCP toolkit and policy](11-mcp-toolkit-and-policy.md) | Tool tiers, dry-run, versioning, audit, reservations, Agent Diagnostic MCP Toolkit, Async Approval Inbox. | Approved 2026-12-04 |
| 12 | [Dashboard and design system](12-dashboard-and-design-system.md) | Frontend architecture, tokens, accessibility, 14 pages. | Approved 2026-12-04 |
| 13 | [Security and privacy](13-security-and-privacy.md) | Threat models, secrets, supply chain, prompt-injection barrier, record of processing. | Approved 2026-12-04 |
| 14 | [Reliability and operations](14-reliability-and-operations.md) | Backups, RPO and RTO, SLOs, 24/7 Grafana LGTM observability, fault injection. | Approved 2026-12-04 |
| 15 | [Quality gates](15-quality-gates.md) | Tier table placing every item of the owner's list, adapted NASA rules, MC/DC, Meta Infer `v1.3.0` (`Pulse` + `RacerD`), 4-language mutation testing (`gates.mutation.min_score`, ADR-0098), AWS CodeBuild `72-vCPU` scaling + `<= 15m` target / `<= 30m` hard SLA + full defect capture (`ADR-0104`, `ADR-0105`, `ADR-0107`), explicit runtime errors and crash paths checks in `code-review` and `qa-review` (`ADR-0109`), explicit test fixtures check in `tdd-review` (`ADR-0110`), and global heavy-run blocking (ADR-0100). | Approved 2026-12-07 |
| 16 | [Release](16-release.md) | The seven gates (all seven active in Release 1, ADR-0091), global heavy-run release gate (ADR-0100), signing, SBOM, provenance. | Approved 2026-12-04 |
| 17 | [Process and documentation](17-process-and-documentation.md) | Trunk rules, automatic fast-forward sync (`ADR-0104`), mandatory core reviews (`0.7.0`–`0.9.0` ten core, `0.10.0` eleven core adding `jit-tests`, ADR-0095, ADR-0104; explicit runtime errors and crash paths checklist in `code-review` and `qa-review`, ADR-0109; explicit test fixtures checklist in `tdd-review`, ADR-0110), `>= 2` subagent parity + `<= 2` concurrency cap (sequential additional reviewers) + `<= 5m` liveness watchdogs + never-skip core/domain reviews (`ADR-0105`, `ADR-0107`, `ADR-0108`, `ADR-0109`), agent coordination, documentation standard. | Approved 2026-12-07 |
| 18 | [Open questions](18-open-questions.md) | Each decision and action with zero open questions (ADR-0029, ADR-0090, ADR-0091–ADR-0099). | Approved 2026-12-04 |
| 19 | [Gap traceability](19-gap-traceability.md) | Table mapping all 261 gaps (96 initial + 136 from ADR-0096 + 29 pre-coding blockers and real-world gaps from ADR-0097) to the parts that cover them. | Approved 2026-12-04 |
| 20 | [Bootstrap](20-bootstrap.md) | The review skills and hooks built under ADR-0015, ADR-0085, ADR-0086, ADR-0095, ADR-0097, ADR-0098, ADR-0100 (`0.9.0`), ADR-0104 (`0.10.0` rollout: `jit-tests`, `check-infer-racerd.sh`, `auto-sync-github.sh`), ADR-0105 / ADR-0108 / ADR-0109 / ADR-0110 (`>= 2` distinct session IDs in receipts, explicit runtime errors and crash paths checklist in `code-review` and `qa-review`, and explicit test fixtures checklist in `tdd-review`), and ADR-0107 (AWS CodeBuild CI stack, runner, and 7-day / `2 GB` pruner). | Approved 2026-12-07 |
| 21 | [Search model](21-search-model.md) | Learns how Google ranks the forum from recorded history, publishes signal weights (ADR-0018), and drives bounded `LinkAdaptationProfile` multipliers (`ADR-0105`). | Approved 2026-12-06 |
| 22 | [Operations and reliability additions](22-operations-and-reliability.md) | Twelve selected ideas from the owner's retired design pack, specified for Java (ADR-0024, ADR-0091, ADR-0097, ADR-0103, ADR-0107). | Approved 2026-12-06 |
| 23 | [Aegis and the quality loop](23-aegis-and-quality-loop.md) | Defect and lessons system, readiness rules R1–R14, review receipts (`0.7.0`–`0.9.0` 10-core, `0.10.0` 11-core with `jit-tests`, `>= 2` distinct session IDs, max-2 concurrency cap, runtime errors and crash paths checklist in `code-review`/`qa-review` per `ADR-0109`, and test fixtures checklist in `tdd-review` per `ADR-0110`), global heavy-run failure/fault blocking (`check-heavy-gate.sh`, ADR-0100), daily Aegis/spool + CodeBuild auto-`[P0]` + `<= 15m`/`<= 30m` block SLA (`ADR-0104`, `ADR-0105`, `ADR-0107`), 100 percent bar (90 percent mutation per ADR-0098), weekend run, maintenance program (ADR-0030 to ADR-0034, ADR-0085 to ADR-0110). | Approved 2026-12-07 |
| 24 | [Foresight workflow](24-foresight-workflow.md) | Zero-skip evidence-bound GanitEvolve runs (Mode A Standard and Mode B Ultra): 100 percent tests/coverage, `>= 90` percent mutation score (`gates.mutation.min_score`, ADR-0098), and reviews proven before commit (`0.7.0`–`0.9.0` 10-core, `0.10.0+` 11-core adding `jit-tests`; ADR-0070, ADR-0086, ADR-0095, ADR-0097, ADR-0098, ADR-0104). | Approved 2026-12-06 |
| 25 | [Module topology and drift control](25-module-topology-and-drift-control.md) | Base package, canonical 8-directory layout (with AWS CodeBuild CI files under `tools/ci/` per `ADR-0107`), acyclic 24-module + `kernel` DAG (25 modules total, expanded `operations` dependencies, `searchmodel -> linkmethods` adaptation contract per `ADR-0105`), dedicated `outbox` schema, and architecture drift checks (ADR-0074, ADR-0075, ADR-0088, ADR-0097, ADR-0105, ADR-0107). | Approved 2026-12-06 |
| 26 | [Idempotency, locking and state machines](26-idempotency-locking-and-state-machines.md) | Path matrix of 25 keys and constraints, queue scope rules, locking forms, all 10 mutable sealed lifecycles, window drain and pagination (ADR-0075, ADR-0088, ADR-0096, ADR-0097). | Approved 2026-12-04 |
| 27 | [Configuration registry](27-configuration-registry.md) | Single registry of all operational settings, 21-flag lifecycle metadata, SSOT owner table, and readiness rule R14 specification (ADR-0074, ADR-0090, ADR-0091–ADR-0098, ADR-0105, ADR-0107, ADR-0108, ADR-0109). | Approved 2026-12-07 |
| 28 | [Failure analysis](28-failure-analysis.md) | Unified error reporting pipeline, Ed25519 signing, failure modes, detection, recovery, timeout/circuit-breaker defaults, and tests for all 20 integrations plus pathological edge cases (ADR-0044, ADR-0088, ADR-0093, ADR-0094, ADR-0096). | Approved 2026-12-03 |
| 29 | [Test strategy](29-test-strategy.md) | Test pyramid, `<= 15m` target / `<= 30m` hard SLA + `5m` stall killer + full defect capture on Dell and AWS CodeBuild `BUILD_GENERAL1_2XLARGE` (`S1`–`S6` sharded blocks), full Given/When/Then BDD scenarios for all 14 end-to-end journeys (including `LinkAdaptationProfile` per `ADR-0105`), Testcontainers/WireMock/Guava/AssertJ/Chaos Monkey rules, 4-language mutation/fuzz targets (`gates.mutation.min_score`, ADR-0098), zero-skip DoD, and global heavy-run + daily Aegis/spool/`[P0]` failure reporting (ADR-0079, ADR-0080, ADR-0086, ADR-0095, ADR-0097, ADR-0098, ADR-0100, ADR-0104, ADR-0105, ADR-0107). | Approved 2026-12-06 |
| 30 | [Observability contract](30-observability-contract.md) | Structured log fields and MDC keys, `IncidentKey`/`Redactor` contract, 24/7 Grafana LGTM metrics/logs/traces, Agent Diagnostic MCP, probes, JFR ring buffer, audit schema, and alerts (ADR-0034, ADR-0088, ADR-0093, ADR-0096, ADR-0097). | Approved 2026-12-04 |
| 31 | [Runbooks](31-runbooks.md) | Twelve operational runbooks: start, stop, update/rollback, restore, drill, disk full, OOM, window stuck, dead letters, Ed25519/KEK key rotation, Compose PC move with drive-UUID re-bind, and bulk URL migration + annual cold-OS bootstrap (ADR-0075, ADR-0088, ADR-0096, ADR-0097). | Approved 2026-12-04 |
| 32 | [Evolution strategy](32-evolution-strategy.md) | Expand/contract migrations, search index blue/green aliases, `modelhub` registry, event upcasters, `/api/v1` policy, flag lifecycle, golden suite, and v2–v4 upgradability contracts (ADR-0077, ADR-0088, ADR-0096, ADR-0097). | Approved 2026-12-04 |
| 33 | [Build order and maintenance](33-build-order-and-maintenance.md) | Build stages B0, B0.5, and B1–B5 with exit gates, 207 atomic `<= 400k`-token build tasks (`docs/build-plan/`), authoritative stack version table (including Meta Infer `v1.3.0`, Guava `33.8.0-jre`, AssertJ `3.27.7`, Chaos Monkey `4.0.0`), walking-skeleton measurement plan, and maintenance calendar (ADR-0021, ADR-0022, ADR-0081, ADR-0089, ADR-0091–ADR-0109). | Approved 2026-12-07 |
| 34 | [Operating profile and resource budget](34-operating-profile-and-resource-budget.md) | One balanced profile, per-service limits, `Heavy-JVM` and `Heavy-Native-AI` worker overrides, the arithmetic proof under `resources.cap_gb`, and the heavy-window transition (ADR-0076, ADR-0078, ADR-0087, ADR-0092, ADR-0093, ADR-0096, ADR-0097). | Approved 2026-12-04 |
| A | [Patent research](appendix-a-patent-research.md) | Family list and verified primary sources (all 70 method families / 700 methods installed and approved per ADR-0017, ADR-0029, ADR-0091, ADR-0095). | Approved 2026-12-03 (ADR-0017, ADR-0029, ADR-0091, ADR-0095) |

Each part is added in its own reviewed commit.

## How to read a part

Each part has context, goals and non-goals, design, alternatives considered
and cross-cutting concerns, and an open questions section when needed. Open
points end with a proposed answer and a question for the owner.
