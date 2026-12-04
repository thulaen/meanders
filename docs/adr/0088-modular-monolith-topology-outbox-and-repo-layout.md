# ADR-0088: Modular monolith topology fixes, single ownership, outbox schema, and canonical repository layout

Status: Accepted (amended in part by ADR-0097: acyclic dependency fixes, pure kernel snapshots, and isolated outbox_app/outbox_worker)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the specification completion and
pipeline hardening plan on 2026-12-03. Drafted by an agent.

## Context

Auditing the modular monolith boundaries (Part 3 and Part 25) against Parts 6,
7, 8, 9, 10, 21, 22, 28, 30, and 32 revealed five structural issues that would
break `ApplicationModules.verify()`, ArchUnit, or coding-agent handoff:

1. A latent dependency cycle (`ranking -> bridge -> ledger -> ranking`) because
   `ranking` consumed owner link feedback from `bridge` while `ledger` depended
   on `ranking` and `bridge` depended on `ledger`.
2. Missing `allowedDependencies` edges in Part 25 required by approved parts
   (`searchmodel -> knowledge, linkgraph, retrieval, policy`; `retrieval ->
   modelhub, jobs`; `ledger -> contentmethods, retrieval, knowledge`; `mcp ->
   modelhub, meta, linkgraph`; and `web -> modelhub, meta, linkgraph,
   knowledge`).
3. Split ownership of the model registry (Part 8 `ranking` with
   `candidate/shadow/champion/retired` vs Part 32 `modelhub` with
   `STAGED/SHADOW/ACTIVE/RETIRED`) and two phantom module names (`incident` in
   Part 22; `methods` in Part 7).
4. Part 25 placed Spring Modulith's `event_publication` table inside all 22
   module schemas, conflicting with Spring Modulith's native single-table
   outbox architecture.
5. Top-level repository directories conflicted across docs (`src/` vs `backend/`,
   `pipeline/` vs `dagger/`, `.gradle` vs `.gradle.kts`).

## Decision

1. **Acyclic Layer Graph (Part 25 SSOT):**
   * Break the `ranking/bridge/ledger` cycle by keeping `ledger -> ranking` and
     adding `bridge -> ranking` so `bridge` delivers owner decisions to
     `ranking.api`. `ranking` has zero dependency on `bridge`.
   * Add all required edges to Part 25's authoritative table:
     * `searchmodel`: add `knowledge`, `linkgraph`, `retrieval`, `policy`.
     * `retrieval`: add `modelhub`, `jobs`.
     * `ledger`: add `contentmethods`, `retrieval`, `knowledge`.
     * `bridge`: add `ranking`.
     * `mcp`: add `modelhub`, `meta`, `linkgraph`.
     * `web`: add `modelhub`, `meta`, `linkgraph`, `knowledge`.
2. **Single Ownership & Unified Error Reporting:**
   * **`modelhub`** is the sole owner of the PostgreSQL model registry and its
     sealed lifecycle (`STAGED`, `SHADOW`, `ACTIVE`, `RETIRED`). `ranking` owns
     training and evaluation and calls `modelhub.api`.
   * **`observability`** is the sole owner of `audit_log` and `IncidentKey`
     incident grouping (removing the phantom `incident` module from Part 22).
   * **`contentmethods`**, **`linkmethods`**, and **`meta`** replace the
     phantom `methods` module name in Part 7.
   * **Ed25519 asymmetric signing** (Part 10, ADR-0029) is the sole signing
     mechanism for the XenForo add-on channel; all `HMAC` references in Parts
     28–31 and 33 are corrected to Ed25519.
3. **Dedicated `outbox` Schema for Spring Modulith:**
   * Spring Modulith's `event_publication` table lives in one dedicated
     `outbox` PostgreSQL schema, written inside the publishing transaction and
     polled by the single resubmission job in `app`. All 22 module domain
     schemas retain strict per-module roles with `SET LOCAL ROLE` isolation.
4. **Canonical Top-Level Repository Layout:**
   * `backend/` — Java 25 modular monolith using Gradle Kotlin DSL
     (`build.gradle.kts`, `settings.gradle.kts`) and packages
     `org.meanders.<module>.{api,events,internal}`.
   * `frontend/` — React + TypeScript + pnpm 10.x dashboard.
   * `xenforo/` — PHP 8.5+ XenForo add-on.
   * `pipeline/` — TypeScript Dagger CI and quality-gate functions (ADR-0033).
   * `compose/` — Single Docker Compose project and `heavy-jvm` /
     `heavy-native` overrides (ADR-0075, ADR-0087).
   * `contracts/` — OpenAPI specs (`api/`), Kafka/domain event schemas and
     historical replay fixtures (`events/`, `events/fixtures/`), and XenForo
     protocol contract fixtures (`xenforo/`).
   * `tools/` — Git hooks, readiness checker, review-receipt CLI, and weekend
     runner scripts.
   * `docs/` — Specification parts 01–34, ADRs, method catalog, traceability,
     `ownership.md`, and `architecture/generated/`.

## Alternatives considered

* **Break the cycle by removing `ledger -> ranking`:** Rejected; Phase 3
  ledger planning legitimately scores topic opportunities via `ranking.api`,
  while `bridge` sits downstream of both `ledger` and `ranking` in Layer 5.
* **Keep 22 separate `event_publication` tables:** Rejected; requires fragile
  custom Spring Modulith JDBC overrides across 22 roles with no isolation
  benefit over a dedicated `outbox` schema.

## Consequences

* The 24-module + `kernel` dependency graph is strictly acyclic and matches
  every cross-module interaction specified in Parts 1–34.
* Coding agents have one unambiguous repository layout and one owner for every
  registry, incident, and schema.
