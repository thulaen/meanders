# ADR-0037: Expand mandatory and domain review skills to 28 non-overlapping skills

Status: Accepted (amended in part by ADR-0095 — tenth core review maintainability-review)
Date: 2026-12-02
Decided by: Owner

## Context

Meanders started with nine core review skills under `.claude/skills/`
(`code-review`, `performance-review`, `architecture-review`,
`security-review`, `tdd-review`, `observability-review`, `qa-review`,
`documentation-review`, `adversarial-review`). As the specification grew to
cover 24 modules, Postgres 19 RLS, Java 25 virtual threads, OpenSearch,
Apache AGE, XenForo 2.3.14 PHP, React/TypeScript, ML ranking, OPA policies,
Aegis lessons, and clean-room IP rules, the owner requested a complete set of
**28 enterprise-grade review skills** with zero duplicates, overlaps, or
conflicts.

Per ADR-0031, skill files require a specification, test cases, edge cases,
and owner approval before creation.

## Decision

Add 19 domain-specific review skills under `.claude/skills/` alongside the
existing 9 core skills (28 total), each with a single, non-overlapping
scope and standard PASS/FAIL output format:

10. `spec-compliance-review` — 1:1 traceability to approved spec, traceability ID, test cases, and edge cases (ADR-0031).
11. `privacy-redaction-review` — zero owner site names, domains, countries, languages, topics, or unredacted Aegis data (ADR-0019).
12. `database-rls-review` — Postgres 19 per-module schemas, Flyway migrations, RLS on every table, `SET LOCAL` binding, indexes, N+1 checks.
13. `concurrency-idempotency-review` — Java 25 virtual threads, `ScopedValue`/`StructuredTaskScope` (`--enable-preview`, ADR-0036), race conditions, transactions, partial writes, idempotency.
14. `api-contract-review` — OpenAPI-first REST, Spring API versioning, RFC 9457 `ProblemDetail`, Kafka schema compatibility, MCP tool contracts.
15. `resilience-fault-review` — timeouts, Resilience4j retries/breakers, Temporal determinism, dead-letter queues, graceful shutdown/draining.
16. `caching-consistency-review` — Caffeine invalidation, stale-data windows, permission-aware caching, Postgres/OpenSearch/AGE sync consistency.
17. `supply-chain-license-review` — locked dependencies (Gradle/pnpm/Composer), CycloneDX SBOM, GPL-3.0-or-later compatibility (runtime vs. test-only), CVEs.
18. `accessibility-i18n-review` — WCAG 2.2 AA, keyboard/focus/ARIA/contrast/reduced motion, FormatJS, timezone/DST/Unicode/locale safety.
19. `frontend-state-review` — strict TypeScript/React, TanStack/Zustand state, loading/empty/error/retry/offline/unsaved states, leak & bundle budgets.
20. `xenforo-addon-review` — PHP 8.x / XenForo 2.3.14 conventions, Ed25519 signatures, BBCode safe-zones/escaping, reversible edits, GA4 link tags.
21. `ml-ranking-eval-review` — feature-store train/serve parity, nDCG@10 & Precision@6 gates, position-bias correction, shadow mode, reproducibility.
22. `clean-room-ip-review` — primary patent/paper verification, clean-room separation, active-patent design-arounds, "inspired by" labels.
23. `policy-guardrail-review` — OPA rules, M1–M5 layer authority/cooldowns, ADR-0017 weight floors/ceilings/share caps, M1.10 owner-only switch.
24. `storage-backup-review` — `/srv/data` placement (zero OS-drive caches/temps), drive IDs, full-disk safe pause, pgBackRest PITR & restore drills.
25. `container-deploy-review` — Docker Compose limits (13 GB cap, ADR-0034), Buildpacks (`bootBuildImage`), pinned images, Linux/Windows portability (ADR-0023), no Python/WSL.
26. `fuzz-parser-review` — Jazzer fuzz targets and parser resource limits on all external inputs (BBCode, HTML/Tika, API JSON, URLs).
27. `aegis-lessons-review` — confirms Aegis lessons were read before work, recorded mistakes are not repeated, and new findings are logged (ADR-0030).
28. `operator-ux-review` — GOV.UK/BBC GEL/Kraken light-theme clarity, beginner point-and-click flow, generated tooltips, progress/ETA/cancel, Error Center.

### Execution, test cases, and edge cases

* **Execution:** The 9 core skills remain required on every commit (enforced
  by `tools/hooks/check-commit-msg.sh`). Each of the 19 domain skills runs
  whenever the staged diff touches its domain, and all 28 run on full-stack
  or release reviews.
* **Test cases:**
  1. Every skill directory under `.claude/skills/` contains a valid
     `SKILL.md` with YAML frontmatter (`name`, `description`), `## Checklist`,
     `## What blocks`, and `## Output` ending with `REVIEW <name>: PASS` or
     `REVIEW <name>: FAIL (<count> blocking)`.
  2. Total count of skill directories under `.claude/skills/` equals 28.
  3. No two skills share the same primary checklist ownership.
* **Edge cases:**
  1. Documentation-only commits: domain skills whose files are untouched by
     the staged diff are not applicable and need not block.
  2. Empty staged diff: a skill that did not read the whole diff must not
     report `PASS`.
  3. Cross-cutting changes (for example a database migration that also
     changes an API contract): both `database-rls-review` and
     `api-contract-review` run independently and report their own findings.

## Alternatives considered

* **Stuffing all 19 checklists into the existing 9 skills.** Rejected; overly
  long checklists dilute focus and cause missed domain defects.
* **Requiring all 28 names in the commit-msg hook immediately.** Deferred;
  keeping the 9 core names in `check-commit-msg.sh` avoids churn on
  documentation commits while domain skills run whenever relevant.

## Consequences

* **Easier:** Every enterprise quality gate in `docs/handoff-brief.md` and
  ADRs 0001–0036 has a dedicated, focused, non-overlapping review skill.
* **Harder:** Agents must select and run all applicable domain skills on
  multi-domain changes.
* **To revisit:** Wire automated domain-skill triggers into the Dagger
  pipeline (ADR-0033) when Phase 1 code begins.
