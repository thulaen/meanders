# Stage B4 Build Plan: Top Surfaces (MCP, Backend Web, Dashboard) and Aegis

Status: Approved by the owner on 2026-12-06 (ADR-0088, ADR-0089, ADR-0093, ADR-0094, ADR-0097, ADR-0098, ADR-0099, ADR-0103)
Parent: [Build Plan Index](README.md), [Part 33](../spec/33-build-order-and-maintenance.md)
Entry gate: `B3-EXIT` passed at 100 percent.
Exit gate: `B4-EXIT` (Slice 7 BDD green, `axe-core` + 200%–400% zoom reflow zero violations across all 14 Part 12 pages, `reference/plugin` consumer contracts green, weekend stages `S1`–`S6` green, full 24-hour 16-service soak green, `100%` tests/coverage/PBT and `>= 90%` Java + TS mutation score).

## Parallelism Map

* `B4-01`..`B4-08` (`mcp`) and `B4-22`..`B4-26` (isolated `backend/aegis/` service & weekend runner) start immediately once `B3-EXIT` passes.
* `B4-09`..`B4-10` (`org.meanders.web` Java REST/SSE/OpenAPI module per Part 25 Layer 6) start after `B4-03` (`B4-10` also consumes `B4-07` diagnostic APIs).
* `B4-11`..`B4-21` (`frontend/` Angular `22.3.2` + M3 Expressive dashboard covering all 14 Part 12 pages) follow `B4-09`..`B4-10` (`B4-11` scaffolding starts immediately after `B4-09` publishes `contracts/api/openapi.yaml` and the prerequisite `Owner-Approval: ADR-0103` commit updates `.claude/skills/frontend-state-review/SKILL.md` and `.claude/skills/accessibility-i18n-review/SKILL.md` to Angular `22.3.2`).
* `B4-27` (24-hour 16-service soak + `S1`–`S6` weekend run) and `B4-EXIT` close the stage.

---

## MCP Toolkit Track (`B4-01` to `B4-08`: 8 Atomic Tasks)

### B4-01 Implement `mcp` Streamable HTTP transport, split Read/Tune keys, and session revocation

* **Stage:** `B4`
* **Depends On:** `B3-EXIT`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/mcp/transport/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/mcp/transport/`
* **Required Reading:** `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/13-security-and-privacy.md`, `docs/adr/0008-mcp-remote-bridge.md`
* **REQ IDs:** `REQ-11-001`, `REQ-11-002`, `REQ-11-003`, `REQ-11-004`, `REQ-11-006`, `REQ-11-067`
* **Deliverable:** Streamable HTTP MCP server issuing server-bound opaque `Mcp-Session-Id`s, per-client (`claude-code`, `claude-desktop`, `gemini`, `antigravity`) split Read vs clean-only Tune hashed keys (Owner/Admin actions stay dashboard-session only per Part 11, never exposed as MCP agent keys), `POST /api/v1/mcp/sessions/revoke` immediate revocation, rate/concurrency limits, and `mcp-remote` compatibility tests (Gaps 248, 258).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.mcp.transport.*' -PtargetPackage='org.meanders.mcp.transport' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-02 Implement `mcp` persistent PostgreSQL clean-session taint barrier and non-body `Redactor` quarantine

* **Stage:** `B4`
* **Depends On:** `B4-01`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/mcp/taint/`, `backend/src/test/java/org/meanders/mcp/taint/`
* **Required Reading:** `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/13-security-and-privacy.md`, `docs/adr/0094-maximum-autonomy-prompt-injection-barrier-and-approval-inbox.md`
* **REQ IDs:** `REQ-11-057`, `REQ-11-058`, `REQ-11-077`, `REQ-13-071`
* **Deliverable:** Persistent `untrusted_text_read` taint table keyed strictly on server-issued `Mcp-Session-Id` (surviving `app` restarts, unbypassable via `session_label`), `TAINTED_SESSION_MUTATION_BLOCKED` guard on all Tune/remediation calls while allowing Read/dry-run previews, and `Redactor` quarantine on non-body forum metadata (Gaps 182, 248).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.mcp.taint.*' -PtargetPackage='org.meanders.mcp.taint' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-03 Implement `mcp` Async Approval Inbox 8-state lifecycle, `approvals.get`, and `Dangerous` tool handlers

* **Stage:** `B4`
* **Depends On:** `B4-02`, `B2-21`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/mcp/approvals/`, `backend/src/test/java/org/meanders/mcp/approvals/`
* **Required Reading:** `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`, `docs/adr/0094-maximum-autonomy-prompt-injection-barrier-and-approval-inbox.md`
* **REQ IDs:** `REQ-11-013`, `REQ-11-020`, `REQ-11-022`, `REQ-11-024`, `REQ-11-025`, `REQ-11-068`, `REQ-26-009`
* **Deliverable:** Durable Async Approval Inbox (`mcp.approval.inbox_expiry_hours`) with all 8 canonical sealed states (`PENDING`, `APPROVED`, `EXECUTED`, `REJECTED`, `EXPIRED`, `STALE`, `SUPERSEDED`, `FAILED`), single-use `(request_hash, client_key_id)` token binding, staleness checks, `approvals.get` polling tool, and `Dangerous`-tier handlers (`data.purge`, destructive `restore.start`, and owner-only security/key/site `settings.set` routed to the inbox and gated behind the pre-UI feature flag until the dashboard inbox ships; Gaps 196, 248).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.mcp.approvals.*' -PtargetPackage='org.meanders.mcp.approvals' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `220k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-04 Implement `mcp` dual-agent advisory locks, `mcp.response.max_bytes` cursoring, `exports.read_chunk`, and `audit_log` columns

* **Stage:** `B4`
* **Depends On:** `B4-01`, `B1-07`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/mcp/guard/`, `backend/src/test/java/org/meanders/mcp/guard/`
* **Required Reading:** `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/27-configuration-registry.md`, `docs/spec/30-observability-contract.md`
* **REQ IDs:** `REQ-11-046`, `REQ-11-047`, `REQ-11-055`, `REQ-11-056`, `REQ-30-009`
* **Deliverable:** Dual-agent (`Claude + Gemini`) advisory setting locks, strict `mcp.response.max_bytes` payload enforcement with `family`/`top_k`/`changed_only` filters and remote `exports.read_chunk` cursoring (works over Windows `mcp-remote`), and indexed `client_program`/`server_session_id`/`session_label`/`taint_state`/`approval_request_id` on all audited calls while keeping plain reads metrics-only (Gap 258).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.mcp.guard.*' -PtargetPackage='org.meanders.mcp.guard' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-05 Implement `mcp` Inspect, Ledger, and Reservation tools (`settings.get`, `search.hybrid`, `ledger.*`, `reservation.*`)

* **Stage:** `B4`
* **Depends On:** `B4-02`, `B4-04`, `B3-85`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/mcp/tools/planning/`, `backend/src/test/java/org/meanders/mcp/tools/planning/`
* **Required Reading:** `docs/spec/09-ledger-and-planning.md`, `docs/spec/11-mcp-toolkit-and-policy.md`
* **REQ IDs:** `REQ-11-011`, `REQ-11-012`, `REQ-11-018`, `REQ-11-043`, `REQ-11-060`
* **Deliverable:** Canonical Part 11 Inspect (`settings.get`, `metrics.query`, `runs.list`, `health.status`, `graph.neighbors`, `search.hybrid`), Ledger (`ledger.start_run`, `ledger.get_candidates`, `ledger.check_duplicate`, `ledger.approve_plan`, `ledger.record_article`), and Reservation (`reservation.acquire`, `reservation.release`, `reservation.list`) MCP tools enforcing backfill-completeness gates, taint recording on raw text reads, and bounded summary responses.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.mcp.tools.planning.*' -PtargetPackage='org.meanders.mcp.tools.planning' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-06 Implement `mcp` Tune and Model Management tools (`settings.*`, `profile.apply`, `models.*`, `reembed.start`)

* **Stage:** `B4`
* **Depends On:** `B4-03`, `B4-04`, `B3-78`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/mcp/tools/tuning/`, `backend/src/test/java/org/meanders/mcp/tools/tuning/`
* **Required Reading:** `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/08-ranking-learning-evaluation.md`
* **REQ IDs:** `REQ-11-019`, `REQ-11-036`, `REQ-11-038`, `REQ-11-040`, `REQ-11-050`, `REQ-11-066`
* **Deliverable:** Canonical Part 11 Tune (`settings.preview`, `settings.set`, `settings.rollback`, `profile.apply`) and Models (`models.list`, `models.set_active`, `models.download`, `models.delete`, `reembed.start`) tools enforcing M1 hard bounds, M5.2 cooldowns, optimistic `VersionConflict` diffs, plain-English Z3/M2 rejection reasons, and clean-session taint barriers.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.mcp.tools.tuning.*' -PtargetPackage='org.meanders.mcp.tools.tuning' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-07 Implement Agent Diagnostic MCP Toolkit (`observability.*` LGTM query & bounded remediation tools)

* **Stage:** `B4`
* **Depends On:** `B4-03`, `B4-04`, `B1-16`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/mcp/tools/observability/`, `backend/src/test/java/org/meanders/mcp/tools/observability/`
* **Required Reading:** `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/30-observability-contract.md`, `docs/adr/0093-grafana-lgtm-observability-and-agent-diagnostic-mcp.md`
* **REQ IDs:** `REQ-11-076`, `REQ-30-008`, `REQ-30-009`
* **Deliverable:** All 7 canonical Part 11 Observability Read tools (`observability.logs.search`, `observability.traces.get`, `observability.metrics.query`, `observability.incidents.diagnose`, `observability.profile.jfr_summary`, `observability.slo.status`, `observability.methods.telemetry`, all `Redactor`-scrubbed and non-tainting) plus `observability.remediate.run` (bounded non-destructive playbooks gated by clean-session + SMT + M1; destructive actions routed to Approval Inbox).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.mcp.tools.observability.*' -PtargetPackage='org.meanders.mcp.tools.observability' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `245k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-08 Implement `reference/plugin` consumer contract suite and Journey 9 BDD tests

* **Stage:** `B4`
* **Depends On:** `B4-05`, `B4-06`, `B4-07`
* **Owning Module / Paths:** `backend/src/test/java/org/meanders/bdd/Slice7McpBddTest.java`, `backend/src/test/java/org/meanders/mcp/PluginConsumerContractTest.java`
* **Required Reading:** `docs/spec/29-test-strategy.md`, `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/32-evolution-strategy.md`
* **REQ IDs:** `REQ-29-015`, `REQ-32-005`
* **Deliverable:** Consumer contract tests proving `reference/plugin` workflows succeed end-to-end against `mcp` without Google Sheets or browser search (ADR-0029 row C), plus executable Journey 9 BDD (tiers, `VersionConflict`, taint barrier, Approval Inbox expiry/hash binding, OPA fail-closed).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.mcp.*' --tests 'org.meanders.bdd.Slice7Mcp*' -PtargetPackage='org.meanders.mcp' -PtargetTests='org.meanders.mcp,org.meanders.bdd' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `200k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

---

## Backend Web Module Track (`B4-09` to `B4-10`: 2 Atomic Tasks)

### B4-09 Implement `web` backend core: `package-info.java`, owner auth/MFA/CSRF/CSP, Settings/Methods/Approvals REST API, and OpenAPI contract

* **Stage:** `B4`
* **Depends On:** `B3-EXIT`, `B4-03`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/web/package-info.java`, `backend/src/main/java/org/meanders/web/internal/auth/`, `backend/src/main/java/org/meanders/web/internal/core/`, `contracts/api/openapi.yaml`, `backend/src/test/java/org/meanders/web/internal/auth/`, `backend/src/test/java/org/meanders/web/internal/core/`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/13-security-and-privacy.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/32-evolution-strategy.md`
* **REQ IDs:** `REQ-12-005`, `REQ-12-068`, `REQ-12-069`, `REQ-13-020`, `REQ-13-040`, `REQ-25-004`, `REQ-32-005`
* **Deliverable:** Spring Modulith Layer 6 `org.meanders.web` module (`allowedDependencies` verified against Part 25), Spring Security owner session/TOTP/WebAuthn/enrollment/CSRF/same-site cookie/strict-CSP config, `/api/v1` REST controllers for auth, settings (`If-Match`/`ETag` + `VersionConflict` diff + What-If Preview + Pre-Rollback Preview), 700-method inspector & owner-only `M1.10` kill switches, and Async Approval Inbox, plus `contracts/api/openapi.yaml` contract tests.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.web.internal.auth.*' --tests 'org.meanders.web.internal.core.*' --tests 'org.meanders.ArchitectureTest' -PtargetPackage='org.meanders.web.internal.auth,org.meanders.web.internal.core' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `250k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-10 Implement `web` backend domain REST controllers (all 14 pages) and `/api/v1/events` SSE `Last-Event-ID` server

* **Stage:** `B4`
* **Depends On:** `B4-09`, `B4-07`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/web/internal/domain/`, `backend/src/main/java/org/meanders/web/internal/sse/`, `contracts/api/openapi.yaml`, `backend/src/test/java/org/meanders/web/`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/30-observability-contract.md`, `docs/spec/32-evolution-strategy.md`
* **REQ IDs:** `REQ-12-032`, `REQ-12-033`, `REQ-12-034`, `REQ-12-045`, `REQ-12-048`, `REQ-32-005`
* **Deliverable:** `/api/v1` REST controllers backing Overview ("Since your last visit," Vacation Mode), Pages (including Pre-Publish Draft Check), Topic Groups, Opportunities/Ledger/Writer Brief, Link Suggestions (`/api/v1/suggestions/{id}` admin deep-link, veto log, Repro Bundle), Tuning & Experiments, Search Model, Model Hub, bounded Link Graph sampler, Runs & Logs (Temporal/jobs + Loki/Tempo links), Health (all 16 services, Gap 226 per-directory SSD growth forecaster, XenForo panel, Aegis P0/P1 banner, maintenance calendar), Error Center/Diagnostics/Redacted Copy Diagnostics/Typed Repairs, Setup Wizard, and `SseEmitter` `/api/v1/events` inside `org.meanders.web.internal.sse` (leaving `events` reserved for Part 25 `@NamedInterface("events")`) with monotonic event IDs, heartbeats, and replay-buffer expiry signals.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.web.*' -PtargetPackage='org.meanders.web' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `260k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

---

## Frontend Dashboard Track (`B4-11` to `B4-21`: 11 Atomic Tasks Covering All 14 Part 12 Pages)

### B4-11 Scaffold `frontend/` Angular 22.3.2 / Material 3 Expressive / TS 6.0 app, 4-layer tokens, Source Sans 3, strict CSP, and auth/MFA/enrollment login

* **Stage:** `B4`
* **Depends On:** `B4-09`
* **Owning Module / Paths:** `frontend/package.json`, `frontend/angular.json`, `frontend/tsconfig.json`, `frontend/src/theme/`, `frontend/src/app/auth/`, `frontend/src/app/auth/auth.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/13-security-and-privacy.md`, `docs/adr/0012-source-sans-3-font.md`, `docs/adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md`
* **REQ IDs:** `REQ-12-001`, `REQ-12-002`, `REQ-12-003`, `REQ-12-009`, `REQ-12-011`, `REQ-12-012`, `REQ-12-015`, `REQ-12-068`, `REQ-13-071`
* **Deliverable:** Pinned `pnpm` + Angular `22.3.2` (zoneless standalone components, Signals, `@angular/build@^22.3.0`) + `@angular/material@22.3.2` + TypeScript `6.0.x` (`>=6.0 <6.1`) app with M3 Expressive `--mat-sys-*` pure-CSS tokens blended with BBC GEL 12-column grid/`Canon`–`Brevier` type scale, GOV.UK `>= 3px` focus rings and Error Summary component, Kraken.com light default + dark obsidian color palette (`>= 4.5:1` / `>= 3:1` verified), local Source Sans 3 subset, strict CSP (zero inline scripts), first-boot enrollment-token screen, and password + TOTP/WebAuthn + offline recovery-code login flows (`Vitest@^4.0.8` + CDK harnesses + `StrykerJS` configured at `>= 90%`).
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-12 Implement `frontend/` OpenAPI `HttpClient` client, SSE `Last-Event-ID` Signal store, `If-Match`/`ETag` conflict handler, and `BroadcastChannel` multi-tab sync

* **Stage:** `B4`
* **Depends On:** `B4-10`, `B4-11`
* **Owning Module / Paths:** `frontend/src/app/realtime/`, `frontend/src/app/api/`, `frontend/src/app/realtime/realtime.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`, `docs/adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md`
* **REQ IDs:** `REQ-12-005`, `REQ-12-006`, `REQ-12-033`, `REQ-12-034`, `REQ-12-035`, `REQ-12-043`
* **Deliverable:** OpenAPI-generated typed Angular `HttpClient` `/api/v1` services sending `If-Match`/`ETag` headers with structured 409 conflict diff resolution, `BroadcastChannel` cross-tab sync banner, and `EventSource` Signal store replaying `Last-Event-ID` (prompting fresh snapshot refresh on expired replay buffer; Gap 257).
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `200k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-13 Build `Overview`, `Error center` (Diagnostics/Incidents), and `Approvals` (Async Approval Inbox) standalone pages

* **Stage:** `B4`
* **Depends On:** `B4-12`
* **Owning Module / Paths:** `frontend/src/app/pages/overview/`, `frontend/src/app/pages/error-center/`, `frontend/src/app/pages/approvals/`, `frontend/src/app/pages/pages-ops.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/30-observability-contract.md`
* **REQ IDs:** `REQ-12-032`, `REQ-12-044`, `REQ-12-045`, `REQ-12-046`, `REQ-12-078`
* **Deliverable:** `Overview` with "Since your last visit" plain-English card (Gap 202) and Vacation Mode toggle (Gap 195); `Error center` (Diagnostics/Incidents) with alert snooze, dead-letter replay, typed repairs, and allowlist-redacted "Copy diagnostics" bundle; and `Approvals` (Async Approval Inbox) displaying all 8 states with single-click Approve/Reject and stale warnings.
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-14 Build `Health` (16 services, SSD growth forecaster, XenForo panel) and `Runs and logs` (Loki/Tempo) standalone pages

* **Stage:** `B4`
* **Depends On:** `B4-12`
* **Owning Module / Paths:** `frontend/src/app/pages/health/`, `frontend/src/app/pages/runs-logs/`, `frontend/src/app/pages/health-runs.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/30-observability-contract.md`, `docs/adr/0093-grafana-lgtm-observability-and-agent-diagnostic-mcp.md`
* **REQ IDs:** `REQ-12-032`, `REQ-12-039`, `REQ-12-040`, `REQ-12-060`, `REQ-12-061`, `REQ-12-062`
* **Deliverable:** `Health` page displaying all 16 day-state services, degradation ladder banner (`L0`–`L4`), per-directory SSD growth forecaster ("months until 80%," Gap 226), XenForo bridge health panel, Aegis P0/P1 banner, and maintenance calendar; plus `Runs and logs` page showing live job progress/drain estimates, pause/cancel controls, and deep links to 24/7 Grafana Loki logs and Tempo traces.
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-15 Build `Pages` (with Pre-Publish Draft Check), `Topic groups`, and `Link suggestions` (`/suggestions/<uuid>` deep-link & veto lookup) standalone pages

* **Stage:** `B4`
* **Depends On:** `B4-12`, `B3-85`
* **Owning Module / Paths:** `frontend/src/app/pages/pages-list/`, `frontend/src/app/pages/topic-groups/`, `frontend/src/app/pages/suggestions/`, `frontend/src/app/pages/pages-suggestions.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/08-ranking-learning-evaluation.md`, `docs/spec/10-xenforo-add-on.md`
* **REQ IDs:** `REQ-08-079`, `REQ-12-032`, `REQ-12-058`, `REQ-12-059`, `REQ-12-067`, `REQ-12-078`
* **Deliverable:** Virtualized (`@angular/cdk/scrolling`) `Pages` explorer with multi-page canonical lineage and read-only "Pre-Publish Draft Check" paste box (Part 12, Gap 205), `Topic groups` cluster view, and `Link suggestions` page supporting `/suggestions/<uuid>` admin deep links from XenForo ACP (`B3-98`, Gap 200), "Why Wasn't Page X Suggested?" 30-day veto lookup (Gap 227), and one-click anonymized Minimal Numerical Repro Bundle download (Gap 231).
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-16 Build `Settings` standalone page (grouped by family, GOV.UK Error Summary, What-If Preview, Pre-Rollback Impact Preview modal)

* **Stage:** `B4`
* **Depends On:** `B4-12`, `B3-01`
* **Owning Module / Paths:** `frontend/src/app/pages/settings/`, `frontend/src/app/pages/settings/settings.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`, `docs/adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md`
* **REQ IDs:** `REQ-07-049`, `REQ-12-024`, `REQ-12-029`, `REQ-12-030`, `REQ-12-031`, `REQ-12-078`
* **Deliverable:** Collapsible `Settings` reactive-forms UI grouped by family generated from `contracts/methods/settings.yaml` (no 1,400-control flat page, Gap 245), GOV.UK Error Summary banner linking to invalid fields, accessible Material/CDK setting tooltips, interactive visual "What-If Preview" diff table (Gap 203), and Pre-Rollback Impact Preview modal showing exact settings/methods changed before rollback (Gap 257).
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-17 Build `Tuning and experiments` (700-Method Inspector, M1.10 Kill Switches) and `Model hub` standalone pages

* **Stage:** `B4`
* **Depends On:** `B4-12`, `B3-78`
* **Owning Module / Paths:** `frontend/src/app/pages/methods/`, `frontend/src/app/pages/experiments/`, `frontend/src/app/pages/models/`, `frontend/src/app/pages/methods-experiments.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/08-ranking-learning-evaluation.md`
* **REQ IDs:** `REQ-08-044`, `REQ-12-032`, `REQ-12-063`, `REQ-12-065`
* **Deliverable:** `Tuning and experiments` featuring the 70-family/700-method weight & status explorer with owner-only M1.10 safety switches, tuned-versions timeline ("why this changed" + one-click rollback), Pareto frontier history, and `Model hub` LoRA/base-model manager with size/memory/license metadata.
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-18 Build `Opportunities` (Ledger, Writer Brief, Cannibalization) and `Search model` standalone pages

* **Stage:** `B4`
* **Depends On:** `B4-12`, `B3-85`
* **Owning Module / Paths:** `frontend/src/app/pages/opportunities/`, `frontend/src/app/pages/search-model/`, `frontend/src/app/pages/opportunities-searchmodel.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/09-ledger-and-planning.md`, `docs/spec/21-search-model.md`
* **REQ IDs:** `REQ-09-045`, `REQ-12-032`, `REQ-12-058`, `REQ-12-059`, `REQ-12-078`
* **Deliverable:** `Opportunities` ledger & topic-reservation view with mandatory "Where does this come from?" lineage controls (query, range, provisional flag, settings/model version), "Copy Writer Brief" button (Part 12, Gap 204), and `CO_RANKING_PACK` vs flip-flop cannibalization inspector; plus `Search model` update-window timeline and signal-weight history.
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-19 Build `Link graph` (Sigma.js + WCAG table), ECharts Analytics, and Virtualized Triage Table (`LiveAnnouncer` focus recovery)

* **Stage:** `B4`
* **Depends On:** `B4-12`, `B2-19`
* **Owning Module / Paths:** `frontend/src/app/pages/link-graph/`, `frontend/src/app/pages/analytics/`, `frontend/src/app/shared/triage-table.component.ts`, `frontend/src/app/pages/visualizations.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`, `docs/adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md`
* **REQ IDs:** `REQ-12-016`, `REQ-12-032`, `REQ-12-067`, `REQ-12-077`
* **Deliverable:** Bounded-sample Sigma.js `Link graph` page paired with synchronized keyboard-accessible `MatTable` (Gap 197), ECharts analytics with non-color icon/stroke patterns (Gap 206), and `@angular/cdk/scrolling` virtualized triage table preserving keyboard focus + `LiveAnnouncer` (`aria-live="polite"`) announcements when rows move or resolve (Gap 257).
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run` (`100%` tests/cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-20 Build First-Run Setup Wizard and full WCAG 2.2 AA accessibility & 200%–400% zoom reflow verification across all 14 pages

* **Stage:** `B4`
* **Depends On:** `B4-13`..`B4-19`
* **Owning Module / Paths:** `frontend/src/app/pages/wizard/`, `frontend/src/app/pages/wizard/wizard.spec.ts`, `frontend/e2e/a11y.spec.ts`
* **Required Reading:** `docs/spec/12-dashboard-and-design-system.md`, `docs/spec/15-quality-gates.md`, `docs/adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md`
* **REQ IDs:** `REQ-12-014`, `REQ-12-025`, `REQ-12-026`, `REQ-12-027`, `REQ-12-055`, `REQ-15-035`, `REQ-15-064`
* **Deliverable:** Guided first-run setup wizard (site settings, OAuth, XenForo canary, backup check, Kraken light/dark palette contrast preview) with `Vitest` + CDK harness tests plus Playwright + `@axe-core/playwright` suite verifying zero WCAG 2.2 AA violations and clean 200%–400% zoom reflow across all 14 Part 12 dashboard pages.
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend exec stryker run && pnpm --dir frontend test:e2e -- a11y.spec.ts` (`100%` pass/cov, `>= 90%` mut, 0 a11y violations).
* **Est. Context Budget:** `205k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-21 Implement Frontend `fast-check` property tests and Journey 10 Playwright BDD suite

* **Stage:** `B4`
* **Depends On:** `B4-20`
* **Owning Module / Paths:** `frontend/src/app/shared/properties.spec.ts`, `frontend/e2e/journey10.spec.ts`
* **Required Reading:** `docs/spec/29-test-strategy.md`, `docs/spec/12-dashboard-and-design-system.md`
* **REQ IDs:** `REQ-29-016`, `REQ-33-005`
* **Deliverable:** `fast-check` property tests (URL normalization, conflict diff invariants, score formatting) plus full Playwright Journey 10 BDD (auth, MFA, single-use recovery codes, wizard, 30-second SSE disconnect + `Last-Event-ID` replay, snooze, redacted diagnostics, zero `axe-core` violations).
* **Verification Commands:** `pnpm --dir frontend test && pnpm --dir frontend test:e2e && pnpm --dir frontend exec stryker run` (`100%` pass, `>= 90%` mut).
* **Est. Context Budget:** `200k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

---

## Isolated Aegis Service & Weekend Runner Track (`B4-22` to `B4-26`: 5 Atomic Tasks)

Per Part 23 and Part 25, `aegis` is a standalone Spring Boot service container in its own Gradle subproject (`backend/aegis/`, outside the product monolith's 25-module `org.meanders` Spring Modulith scan).

### B4-22 Implement isolated `backend/aegis/` core: Kafka defect intake, deduplication, P0/P1 gate blocker, and expiring owner waivers

* **Stage:** `B4`
* **Depends On:** `B3-EXIT`
* **Owning Module / Paths:** `backend/settings.gradle.kts` (`:aegis` include), `backend/aegis/build.gradle.kts`, `backend/aegis/src/main/java/org/meanders/aegis/defects/`, `backend/aegis/src/main/resources/db/migration/`, `backend/aegis/src/test/java/org/meanders/aegis/defects/`
* **Required Reading:** `docs/spec/23-aegis-and-quality-loop.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/28-failure-analysis.md`, `docs/adr/0030-aegis-defect-and-lessons-system.md`, `docs/adr/0032-hundred-percent-pass-bar-and-waivers.md`
* **REQ IDs:** `REQ-23-007`, `REQ-23-009`, `REQ-23-013`, `REQ-23-019`, `REQ-23-028`, `REQ-23-030`, `REQ-23-031`, `REQ-29-019`
* **Deliverable:** Standalone `backend/aegis/` Spring Boot service subproject (`AegisApplication`, never scanned as a product monolith module, with `-PtargetPackage=<pkg>` support for scoped JaCoCo 100% + PITest `>= 90%`) consuming buffered Kafka defect events once on restart after heavy/weekend sleep, merging duplicates by `IncidentKey`, exposing P0/P1 area blockers, and tracking owner-only expiring waivers (max 3 attempts rule).
* **Verification Commands:** `./gradlew -p backend :aegis:test --tests 'org.meanders.aegis.defects.*' -PtargetPackage='org.meanders.aegis.defects' :aegis:jacocoTestCoverageVerification :aegis:pitest && ./gradlew -p backend :test --tests 'org.meanders.ArchitectureTest'` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-23 Implement `backend/aegis/` cross-session episodic memory (PG + OpenSearch, staleness tagging, Parquet archive)

* **Stage:** `B4`
* **Depends On:** `B4-22`, `B2-20`
* **Owning Module / Paths:** `backend/aegis/src/main/java/org/meanders/aegis/memory/`, `backend/aegis/src/test/java/org/meanders/aegis/memory/`
* **Required Reading:** `docs/spec/23-aegis-and-quality-loop.md`, `docs/adr/0066-agentic-episodic-memory-in-aegis.md`
* **REQ IDs:** `REQ-23-074`, `REQ-23-075`
* **Deliverable:** Redacted episodic-memory store rejecting any unredacted secret/ADR-0019 site detail, tagging lessons with owning spec part and library version for staleness flagging (Gap 230), heavy-window consolidation executed by a `worker` job so `aegis` stays stopped during heavy/weekend windows (Part 23), archiving aged rows to Parquet, and degrading cleanly to static lessons if `aegis` is down.
* **Verification Commands:** `./gradlew -p backend :aegis:test --tests 'org.meanders.aegis.memory.*' -PtargetPackage='org.meanders.aegis.memory' :aegis:jacocoTestCoverageVerification :aegis:pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-24 Implement `backend/aegis/` -> `operations` self-healing repair playbook catalog with SMT pre-verification and rollback

* **Stage:** `B4`
* **Depends On:** `B4-23`, `B1-14`, `B2-21`
* **Owning Module / Paths:** `backend/aegis/src/main/java/org/meanders/aegis/healing/`, `backend/src/main/java/org/meanders/operations/healing/`, `backend/aegis/src/test/java/org/meanders/aegis/healing/`, `backend/src/test/java/org/meanders/operations/healing/`
* **Required Reading:** `docs/spec/23-aegis-and-quality-loop.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/adr/0068-self-healing-operations-loop.md`, `docs/adr/0094-maximum-autonomy-prompt-injection-barrier-and-approval-inbox.md`
* **REQ IDs:** `REQ-23-076`, `REQ-23-077`
* **Deliverable:** Defect-to-playbook curation and `policy`/OPA/SMT + M1 pre-verification inside `backend/aegis/` before dispatching signed verified non-destructive recovery playbooks via Kafka/HTTP/Temporal to autonomous execution in `operations` (surviving `aegis` heavy-window sleep without `operations` importing `aegis` or `policy` per Part 25), mandatory post-repair health verification, automatic rollback on failed check, and 365-day audit retention.
* **Verification Commands:** `./gradlew -p backend :aegis:test --tests 'org.meanders.aegis.healing.*' -PtargetPackage='org.meanders.aegis.healing' :aegis:jacocoTestCoverageVerification :aegis:pitest && ./gradlew -p backend :test --tests 'org.meanders.operations.healing.*' -PtargetPackage='org.meanders.operations.healing' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `240k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-25 Upgrade weekend stage runner (`S1`–`S6`) into a `backend/aegis/`-driven service with overdue reminders

* **Stage:** `B4`
* **Depends On:** `B4-22`, `B1-14`
* **Owning Module / Paths:** `backend/aegis/src/main/java/org/meanders/aegis/weekend/`, `backend/aegis/src/test/java/org/meanders/aegis/weekend/`
* **Required Reading:** `docs/spec/23-aegis-and-quality-loop.md`, `docs/spec/29-test-strategy.md`, `docs/spec/33-build-order-and-maintenance.md`, `docs/adr/0100-global-heavy-run-failure-and-fault-blocking.md`
* **REQ IDs:** `REQ-23-078`, `REQ-23-079`, `REQ-23-080`, `REQ-23-094`, `REQ-33-004`
* **Deliverable:** Aegis-driven weekend orchestration reading `{DATA_ROOT}` weekend reports written while `aegis` slept, synchronizing heavy-run faults, unreviewed findings, and owner-recorded overrides into `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}` with `MEANDERS_HEAVY_REQUIRE_STATE=1` enforcement (ADR-0100), tracking overdue scans/restore drills/waivers, and exposing chat-ready maintenance reminders.
* **Verification Commands:** `./gradlew -p backend :aegis:test --tests 'org.meanders.aegis.weekend.*' -PtargetPackage='org.meanders.aegis.weekend' :aegis:jacocoTestCoverageVerification :aegis:pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `195k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-26 Implement `backend/aegis/` GitHub Issues sync via host allowlist egress proxy and Journey 13 BDD tests

* **Stage:** `B4`
* **Depends On:** `B4-24`, `B4-25`, `B0.5-07`
* **Owning Module / Paths:** `backend/aegis/src/main/java/org/meanders/aegis/github/`, `backend/aegis/src/test/java/org/meanders/bdd/Slice7AegisBddTest.java`
* **Required Reading:** `docs/spec/23-aegis-and-quality-loop.md`, `docs/spec/29-test-strategy.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-04-077`, `REQ-29-019`
* **Deliverable:** Redacted GitHub Issues sync routed strictly through the host allowlist egress proxy (Gap 253) plus full Journey 13 Testcontainers/WireMock BDD (dedupe, P0/P1 blocking, waivers, Kafka buffering while `aegis` sleeps, PITR + OpenSearch watermark reconciliation check).
* **Verification Commands:** `./gradlew -p backend :aegis:check :aegis:pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

---

## Stage B4 Full Soak and Exit (`B4-27` to `B4-EXIT`)

### B4-27 Execute full 24-hour 16-service soak and complete weekend stages `S1`–`S6`

* **Stage:** `B4`
* **Depends On:** `B4-08`, `B4-21`, `B4-26`
* **Owning Module / Paths:** `tools/measure/run-b4-24h-soak.sh`, `tools/measure/tests/test-b4-24h-soak.sh`, `docs/spikes/B4-soak-and-weekend-report.md`
* **Required Reading:** `docs/spec/29-test-strategy.md`, `docs/spec/33-build-order-and-maintenance.md`, `docs/spec/34-operating-profile-and-resource-budget.md`
* **REQ IDs:** `REQ-29-006`, `REQ-33-003`, `REQ-33-005`
* **Deliverable:** Uninterrupted 24-hour soak of all 16 day-state services (including 24/7 `loki`, `tempo`, and `aegis`) plus heavy-window transitions (`Heavy-JVM` + `Heavy-Native-AI`) under the clean-room synthetic corpus and full `S1`–`S6` weekend pass proving zero OOMs and strict `<= resources.cap_gb` compliance.
* **Verification Commands:** `bash tools/measure/tests/test-b4-24h-soak.sh && bash tools/measure/run-b4-24h-soak.sh` (`100%` pass within Part 34 ceilings).
* **Est. Context Budget:** `160k` tokens (`<= 400k` cap; Mode A `GanitEvolve`).

### B4-EXIT Stage B4 Exit Gate Verification

* **Stage:** `B4`
* **Depends On:** `B4-01` through `B4-27`
* **Owning Module / Paths:** `docs/spikes/B4-exit-gate-report.md`
* **Required Reading:** `docs/spec/27-configuration-registry.md`, `docs/spec/29-test-strategy.md`, `docs/spec/33-build-order-and-maintenance.md`
* **REQ IDs:** `REQ-32-006`, `REQ-33-001`
* **Deliverable:** Verify Slice 7 BDD green, `axe-core` + 200%–400% zoom reflow zero violations across all 14 Part 12 pages, `reference/plugin` consumer contracts green, graduate the 2 Stage B4 build-rollout OpenFeature flags (`aegis.episodic_memory`, `aegis.self_healing_loop`, Part 27) with M1.10 kill-switch handoffs, verify `S1`–`S6` green, 24-hour 16-service soak green, 100 percent tests/coverage, `>= 90` percent mutation across all 4 languages (`ADR-0098`), and zero open P0/P1 issues before opening Stage `B5`.
* **Verification Commands:** `./gradlew -p backend check pitest :aegis:check :aegis:pitest`, `pnpm --dir frontend test && pnpm --dir frontend exec stryker run`, `bash tools/hooks/check-readiness.sh --all`.
* **Est. Context Budget:** `100k` tokens (`<= 400k` cap).
