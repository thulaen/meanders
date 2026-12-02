# ADR-0059: Self-improving method synthesis loop

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 7 (`docs/spec/07-methods-framework.md`) defines the method interface and
catalog, while ADR-0038 and ADR-0040 establish `GanitEvolve` for evolutionary
algorithm improvement. Currently, proposing new methods or meta-algorithms
requires manual authoring. Automating candidate method synthesis from Aegis
defect patterns (ADR-0030) and the clean-room patent appendix lets Meanders
discover stronger methods while keeping strict simulation, versioning, and
owner-governance guardrails.

## Decision

Add a **self-improving method synthesis loop** extending `GanitEvolve`
(ADR-0038) in part 7 (`docs/spec/07-methods-framework.md`) and its traceability
matrix (`docs/traceability/07-methods-framework.md`, `REQ-07-096` and
`REQ-07-097`):

1. **Owning module and lane:** Owned by `methods` (no new module), integrating
   with `aegis` via its public API. Runs exclusively in the **overnight** (or
   optional GPU worker) lane inside the ephemeral worker container — never in
   the core Spring Boot web JVM.
2. **Memory estimate (ADR-0034):** Peak ephemeral worker budget <= 3.5 GB when
   invoking the local quantized LLM (within the 13 GB host cap; zero always-on
   RAM; never co-scheduled with heavy overnight rerankers).
3. **Synthesis, evaluation, and versioning:** A local LLM proposes candidate
   methods or meta-algorithms conforming to the part 7 method interface, seeded
   by Aegis defect patterns and the clean-room patent appendix (ADR-0017). Each
   candidate is compiled and evaluated in the offline simulation harness and
   accepted only on statistically significant **paired bootstrap gain** over the
   incumbent, passing all Tier 2 quality gates (ADR-0032, ADR-0049, ADR-0050).
   Every accepted method is versioned with a mandatory migration note and
   clean-room provenance record.
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `methods.synthesis_loop` (ADR-0028, off by default); once shipped, the
   permanent kill switch lives in dashboard M1.10 (ADR-0028). Any synthesized
   method can be rolled back instantaneously by pinning the previous method
   version in the registry.
5. **Data stored and retention:** Candidate proposals, simulation scorecards,
   and migration notes are stored in the `methods` schema in PostgreSQL,
   retained for 365 days (rejected candidates pruned after 90 days,
   configurable via `methods.synthesis.rejected_retention_days`).
6. **Licence check (ADR-0021):** Uses an Apache-2.0 / MIT local LLM (e.g.,
   Qwen 2.5 Coder / Llama-compatible Apache-2.0 weights served via llama.cpp
   MIT) verified from primary sources before first use per ADR-0021; no
   proprietary or copyleft-incompatible runtime dependencies.

## Alternatives considered

* **Building a second parallel synthesis loop outside `GanitEvolve`:**
  Rejected; duplicates ADR-0038 and fragments audit trails.
* **Auto-deploying synthesized methods without simulation or Tier 2 gates:**
  Rejected; violates ADR-0031 and ADR-0032.

## Consequences

* Automates discovery of stronger clean-room methods from real Aegis failure
  patterns while preserving 100% gate compliance and instant rollback.
* Amends `docs/spec/07-methods-framework.md` and
  `docs/traceability/07-methods-framework.md`.
* Open question: Should rejected synthesis candidates be pruned after `90` days
  while accepted candidates and migration notes are retained for `365` days
  (proposed: yes, `methods.synthesis.rejected_retention_days = 90`; owner to
  confirm on ADR acceptance)?
