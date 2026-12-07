# Module and directory ownership

Status: Active (Part 17, Part 25, ADR-0088)
Related: [part 17](spec/17-process-and-documentation.md),
[part 25](spec/25-module-topology-and-drift-control.md),
[part 33](spec/33-build-order-and-maintenance.md),
[ADR-0088](adr/0088-modular-monolith-topology-outbox-and-repo-layout.md)

Each top-level directory and modular monolith module has one owning agent at a
time (part 17). Changing ownership is a commit to this file. Ownership expires
after `process.ownership_expiry_days` (part 17, indexed in part 27) of
inactivity with no commit or GitHub Issue update.

## Canonical top-level directories (ADR-0088)

| Directory | Owner | Since | Last activity | Status |
|---|---|---|---|---|
| `backend/` | unclaimed | 2026-12-06 | 2026-12-06 | active (B1-01 scaffold complete) |
| `frontend/` | unclaimed | 2026-12-03 | 2026-12-03 | ready (B4) |
| `xenforo/` | unclaimed | 2026-12-03 | 2026-12-03 | ready (B2) |
| `pipeline/` | unclaimed | 2026-12-06 | 2026-12-06 | ready (B0.5 complete) |
| `compose/` | unclaimed | 2026-12-03 | 2026-12-07 | active (B1-17 in progress: app, worker, and AI runtime Compose definitions) |
| `contracts/` | unclaimed | 2026-12-06 | 2026-12-06 | active (B1-02 synthetic corpus) |
| `tools/` | unclaimed | 2026-12-06 | 2026-12-06 | ready (B0.5 complete) |
| `docs/` | unclaimed | 2026-12-06 | 2026-12-06 | active (B0.5 complete) |

> **Frozen reference material:** `reference/` holds the owner's read-only
> reference plugin snapshots (`owner (read-only)`, status `frozen`) outside the
> 8 canonical build/spec directories of part 25 (ADR-0088). Agents never edit
> or execute files under `reference/`.

## Modular monolith modules (Part 25, layers 0 to 6)

| Module | Layer | Build stage | Owner | Since | Last activity | Status |
|---|---|---|---|---|---|---|
| `kernel` | 0 Kernel | B1 | unclaimed | 2026-12-03 | 2026-12-06 | active (B1-03 core + B1-04 error/result + B1-05 snapshots complete) |
| `security` | 1 Foundation | B1 | unclaimed | 2026-12-03 | 2026-12-06 | active (B1-06 complete: secrets, envelope, Ed25519, auth/TOTP, recovery, first-boot, WebAuthn) |
| `observability` | 1 Foundation | B1 | unclaimed | 2026-12-03 | 2026-12-06 | active (B1-07 complete: IncidentKey, Redactor, fuzz, ProblemDetail, JSON/MDC, OTLP, Push SPI, JFR, audit_log) |
| `settings` | 1 Foundation | B1 | unclaimed | 2026-12-06 | 2026-12-06 | active (B1-08 complete: Part 27 registry, validator, CAS store, ETag/If-Match, authority/restart/audit, 21 OpenFeature flags + M1.10 switches) |
| `storage` | 1 Foundation | B1 | unclaimed | 2026-12-03 | 2026-12-07 | active (B1-11 complete: Parquet/CSV/JSON cold-tier export, tombstone replay, V3 tombstones) |
| `jobs` | 1 Foundation | B1 | unclaimed | 2026-12-03 | 2026-12-07 | active (B1-13 complete: L0-L4 ladder, Window transition, PSI/headroom monitor) |
| `modelhub` | 1 Foundation | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `xenforo` | 2 Data | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `google` | 2 Data | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `nlp` | 2 Data | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `embedding` | 2 Data | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `knowledge` | 3 Knowledge | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `linkgraph` | 3 Knowledge | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `retrieval` | 3 Knowledge | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `searchmodel` | 3 Knowledge | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `policy` | 3 Knowledge | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `contentmethods` | 4 Engines | B3 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `linkmethods` | 4 Engines | B3 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `ranking` | 5 Decision | B3 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `meta` | 5 Decision | B3 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `ledger` | 5 Decision | B3 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `bridge` | 5 Decision | B3 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `mcp` | 6 Top | B4 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `web` | 6 Top | B4 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `operations` | 6 Top | B1 | unclaimed | 2026-12-03 | 2026-12-07 | active (B1-14 complete: weekend stage runner, BackupRun lifecycle, in-process alerts, health monitors) |

## Separate services

| Service | Location | Build stage | Owner | Since | Last activity | Status |
|---|---|---|---|---|---|---|
| `aegis` | `backend/aegis/` | B4 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `worker` | `backend/` (profile) | B1 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| `crawl` | `backend/crawl/` | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| XenForo add-on | `xenforo/` | B2 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| Dashboard SPA | `frontend/` | B4 | unclaimed | 2026-12-03 | 2026-12-03 | ready |
| Dagger CI pipeline | `pipeline/` | B0.5/B4 | unclaimed | 2026-12-06 | 2026-12-06 | ready (B0.5 complete) |
