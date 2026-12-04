# ADR-0089: Unified Day-1 build sequence reconciling ADR-0071, Part 33, and Part 23

Status: Accepted (amended in part by ADR-0099: atomic 400k-token self-contained task catalog in docs/build-plan/)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the specification completion and
pipeline hardening plan on 2026-12-03. Drafted by an agent.

## Context

Three approved documents disagreed on what coding agents must build first:

* ADR-0071 required Tier 3 CI, server-side path protection on hooks/skills, and
  host/toolchain spikes (Steps 1–2) before any feature work.
* Part 33 jumped directly from B0 (Spec readiness) to B1 (Walking skeleton of 7
  Java modules and Docker Compose), omitting ADR-0071 Steps 1–2.
* Part 23 (line 640) stated that Aegis ships before the product code it
  protects, whereas Part 33 builds Aegis in stage B4.

## Decision

1. **Insert Stage B0.5 (Pipeline & Host Hardening) between B0 and B1** in Part
   33, unifying ADR-0071 Steps 1–2 with Part 33's build stages:
   * **B0 — Spec Readiness:** Parts 1–34, Appendix A, ADRs, methods, and
     traceability 100% clean, zero open questions or conflicts, `check-readiness.sh --all`
     green including R13 and R14.
   * **B0.5 — Pipeline & Host Hardening (ADR-0071 Steps 1–2):** Provision the
     Dell toolchain on `/srv/data` (Amazon Corretto 25, Node 24 LTS, Gradle
     9.x, pnpm 10.x, Dagger, gitleaks, Vale, markdownlint, lychee); run and
     record the Corretto 25, Dagger rootless sandbox, and 13 GB build spikes;
     enable Tier 3 Dagger CI (`pipeline/`) under a scoped service identity and
     GitHub path protection on `tools/hooks/`, `.claude/`, and `lefthook.yml`;
     verify R13/R14 in CI.
   * **B1 — Walking Skeleton:** 7 foundation modules (`kernel`, `security`,
     `observability`, `settings`, `storage`, `jobs`, `operations`), Compose
     stack, script-level weekend runner, PITest on core/changed classes
     (ADR-0071 Step 3), canonical exemplar files, and the 5 walking-skeleton
     measurement proofs.
   * **B2 — Data and Retrieval** -> **B3 — Engines and Decisions** -> **B4 —
     Top Surfaces, Aegis Service & 24-hour Soak** -> **B5 — Hardening &
     Release 1**.
2. **Defect tracking during B0.5–B3:** Supersede Part 23 line 640 ("Aegis
   ships before the product code that it protects"). GitHub Issues (with P0/P1
   labels and the ADR-0032 100% pass bar) serves as the active defect and
   blocking system through stages B0.5–B3; the `aegis` service ships in stage
   B4 and imports existing issues and lessons cleanly.

## Alternatives considered

* **Build Aegis before B1 walking skeleton:** Rejected; Aegis itself depends on
  the PostgreSQL, Kafka, Spring Boot, and Compose foundation built in B1.
* **Skip ADR-0071 Steps 1–2 until after B1:** Rejected; leaves hooks and skills
  without server-side CI backstop during early agent-written code.

## Consequences

* Coding agents have a single, linear build sequence (`B0 -> B0.5 -> B1 -> B2
  -> B3 -> B4 -> B5`) with unambiguous exit gates at every step.
* Part 33, Part 23, Part 18, and `AGENTS.md` are updated to cite this order.
