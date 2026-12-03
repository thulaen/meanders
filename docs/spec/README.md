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
| 1 | [Context, goals, non-goals](01-context-goals-non-goals.md) | Design-doc framing, first release scope, success measure. | Approved 2026-12-02 |
| 2 | [Domain model and glossary](02-domain-model-and-glossary.md) | Core entities, site identifier, multi-site readiness. | Approved 2026-12-02 |
| 3 | [Architecture](03-architecture.md) | Modules, boundaries, schemas, plug-in format, process isolation, compute backend, workers. | Approved 2026-12-02 |
| 4 | [Infrastructure](04-infrastructure.md) | Topology, storage and drives, caches, updates (operating profile and memory budget live in part 34). | Approved 2026-12-02 |
| 5 | [Data and integrations](05-data-and-integrations.md) | Google OAuth, quotas, XenForo sync, ledger migration, retention. | Approved 2026-12-02 |
| 6 | [Language and retrieval](06-language-and-retrieval.md) | The 28 NLP techniques, retrieval, knowledge graph, link graph. | Approved 2026-12-02 |
| 7 | [Methods framework](07-methods-framework.md) | Plug-in interface for the methods and meta-algorithms. | Approved 2026-12-02 |
| 8 | [Ranking, learning, evaluation](08-ranking-learning-evaluation.md) | Pipeline, autotuner, labeled set, shadow mode, model registry. | Approved 2026-12-02 |
| 9 | [Ledger and planning](09-ledger-and-planning.md) | Port of the plugin rules as settings and policy. | Approved 2026-12-02 |
| 10 | [XenForo add-on](10-xenforo-add-on.md) | Flow, signing, health panel, GA4 tagging, test forum. | Approved 2026-12-02 |
| 11 | [MCP toolkit and policy](11-mcp-toolkit-and-policy.md) | Tool tiers, dry-run, versioning, audit, reservations. | Approved 2026-12-02 |
| 12 | [Dashboard and design system](12-dashboard-and-design-system.md) | Frontend architecture, tokens, accessibility, pages. | Approved 2026-12-02 |
| 13 | [Security and privacy](13-security-and-privacy.md) | Threat models, secrets, supply chain, record of processing. | Approved 2026-12-02 |
| 14 | [Reliability and operations](14-reliability-and-operations.md) | Backups, RPO and RTO, SLOs, observability, fault injection. | Approved 2026-12-02 |
| 15 | [Quality gates](15-quality-gates.md) | Tier table placing every item of the owner's list, adapted NASA rules, MC/DC. | Approved 2026-12-02 |
| 16 | [Release](16-release.md) | The seven gates, signing, SBOM, provenance. | Approved 2026-12-02 |
| 17 | [Process and documentation](17-process-and-documentation.md) | Trunk rules, reviews, agent coordination, documentation standard. | Approved 2026-12-02 |
| 18 | [Open questions](18-open-questions.md) | Each open item with a proposed answer. | Approved 2026-12-02 |
| 19 | [Gap traceability](19-gap-traceability.md) | Table mapping all 96 gaps to the part that covers them. | Approved 2026-12-02 |
| 20 | [Bootstrap](20-bootstrap.md) | The review skills and hooks built under ADR-0015. | Approved 2026-12-02 |
| 21 | [Search model](21-search-model.md) | Learns how Google ranks the forum from recorded history, and publishes signal weights (ADR-0018). | Approved 2026-12-02 |
| 22 | [Operations and reliability additions](22-operations-and-reliability.md) | Twelve selected ideas from the owner's retired design pack, specified for Java (ADR-0024). | Approved 2026-12-02 |
| 23 | [Aegis and the quality loop](23-aegis-and-quality-loop.md) | Defect and lessons system, readiness rules R1–R14, review receipts, 100 percent bar, weekend run, maintenance program (ADR-0030 to ADR-0034, ADR-0085 to ADR-0090). | Approved 2026-12-03 |
| 24 | [Foresight workflow](24-foresight-workflow.md) | Zero-skip evidence-bound GanitEvolve runs (Mode A Standard and Mode B Ultra): tests, zero surviving mutants and reviews proven before commit (ADR-0070, ADR-0086). | Approved 2026-12-03 |
| 25 | [Module topology and drift control](25-module-topology-and-drift-control.md) | Base package, canonical 8-directory layout, acyclic 24-module + `kernel` DAG, dedicated `outbox` schema, and architecture drift checks (ADR-0074, ADR-0075, ADR-0088). | Approved 2026-12-03 |
| 26 | [Idempotency, locking and state machines](26-idempotency-locking-and-state-machines.md) | Path matrix of 25 keys and constraints, queue scope rules, locking forms, all 10 sealed lifecycles, window drain and pagination (ADR-0075, ADR-0088). | Approved 2026-12-03 |
| 27 | [Configuration registry](27-configuration-registry.md) | Single registry of all operational settings, 21-flag lifecycle metadata, SSOT owner table, and readiness rule R14 specification (ADR-0074, ADR-0090). | Approved 2026-12-03 |
| 28 | [Failure analysis](28-failure-analysis.md) | Unified error reporting pipeline, Ed25519 signing, failure modes, detection, recovery, timeout/circuit-breaker defaults, and tests for all 20 integrations plus pathological edge cases (ADR-0044, ADR-0088). | Approved 2026-12-03 |
| 29 | [Test strategy](29-test-strategy.md) | Test pyramid, full Given/When/Then BDD scenarios for all 14 end-to-end journeys, Testcontainers/WireMock rules, mutation/fuzz targets, zero-skip DoD, and weekend stage mapping (ADR-0079, ADR-0080, ADR-0086). | Approved 2026-12-03 |
| 30 | [Observability contract](30-observability-contract.md) | Structured log fields and MDC keys, `IncidentKey`/`Redactor` contract, metric names and units, trace spans, service probes, JFR ring buffer, audit log schema, and alert thresholds (ADR-0034, ADR-0088). | Approved 2026-12-03 |
| 31 | [Runbooks](31-runbooks.md) | Eleven operational runbooks: start, stop, update/rollback, restore, drill, disk full, OOM, window stuck, dead letters, Ed25519 key rotation, and Compose PC move with drive-UUID re-bind (ADR-0075, ADR-0088). | Approved 2026-12-03 |
| 32 | [Evolution strategy](32-evolution-strategy.md) | Expand/contract migrations, search index blue/green aliases, `modelhub` registry, event upcasters, `/api/v1` policy, flag lifecycle, golden suite, and v2–v4 upgradability contracts (ADR-0077, ADR-0088). | Approved 2026-12-03 |
| 33 | [Build order and maintenance](33-build-order-and-maintenance.md) | Build stages B0, B0.5, and B1–B5 with exit gates, authoritative stack version table, walking-skeleton measurement plan, and maintenance calendar (ADR-0021, ADR-0022, ADR-0081, ADR-0089). | Approved 2026-12-03 |
| 34 | [Operating profile and resource budget](34-operating-profile-and-resource-budget.md) | One balanced profile, per-service limits, `Heavy-JVM` and `Heavy-Native-AI` worker overrides, the arithmetic proof under `resources.cap_gb`, and the heavy-window transition (ADR-0076, ADR-0078, ADR-0087). | Approved 2026-12-03 |
| A | [Patent research](appendix-a-patent-research.md) | Family list and verified primary sources for all 45 method families (ADR-0014, ADR-0017). | Approved 2026-12-02 (ADR-0029) |

Each part is added in its own reviewed commit.

## How to read a part

Each part has context, goals and non-goals, design, alternatives considered
and cross-cutting concerns, and an open questions section when needed. Open
points end with a proposed answer and a question for the owner.
