# ADR-0062: RLAIF judge harness with rubric, owner audits, and bias checks

Status: Accepted (amended in part by ADR-0087 — chunked to at most 3.0 GB)
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

## Context

Part 8 (`docs/spec/08-ranking-learning-evaluation.md`) relies on owner
decisions and active-learning batches (ADR-0047) to label link suggestions and
duplicate pairs. Scaling evaluation across hundreds of candidate pairs per week
is bottlenecked by single-owner labeling bandwidth. A local RLAIF judge harness
can supply auxiliary rubric-based preference labels — provided judge labels
never silently overwrite owner labels, decay over time, and are continuously
audited for position/length/self-preference bias.

## Decision

Add an **RLAIF judge harness** to part 8
(`docs/spec/08-ranking-learning-evaluation.md`) and its traceability matrix
(`docs/traceability/08-ranking-learning-evaluation.md`, `REQ-08-077` and
`REQ-08-078`):

1. **Owning module and lane:** Owned by `ranking` (no new module). Runs
   exclusively in the **overnight** (or optional GPU worker) lane inside the
   ephemeral worker container — never in the core Spring Boot web JVM.
2. **Memory estimate (ADR-0034):** Peak ephemeral worker budget <= 3.5 GB for
   the local quantized judge model (within the 13 GB host cap; zero always-on
   RAM; scheduled sequentially with other overnight LLM jobs).
3. **Rubric, provenance, decay, and owner precedence:**
   - Every judge label is produced against a versioned explicit rubric and
     constitutional criteria (relevance, anchor naturalness, non-cannibalization,
     and policy compliance).
   - Judge labels carry provenance `label_source = RLAIF_JUDGE` and **never
     silently replace or outrank owner labels** (`OWNER_DECISION` always wins).
   - Judge label training weight decays exponentially with age
     (`ranking.rlaif.decay_half_life_days`, default `60`).
4. **Owner spot audits and weekly bias checks:**
   - A configurable fraction of judge-labeled items
     (`ranking.rlaif.audit_sample_rate`, default `0.10`) is routed to the
     owner's weekly audit queue; if owner-judge agreement falls below the part
     8 agreement threshold (`80%`), judge labels are automatically quarantined.
   - Weekly automated bias checks test for position bias (A/B swap invariance),
     verbosity bias, and self-preference bias, logging scores to Prometheus.
5. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `ranking.rlaif_judge` (ADR-0028, off by default); once shipped, the
   permanent kill switch lives in dashboard M1.10 (ADR-0028). Disabling it
   excludes `RLAIF_JUDGE` rows from training immediately; owner labels remain
   untouched for instant rollback.
6. **Evaluation evidence plan:** Promoted only when judge-augmented training
   shows paired bootstrap gain on the pure owner-labeled holdout set and passes
   all weekly bias checks.
7. **Data stored and retention:** Judge labels, rubric versions, rationales,
   and weekly bias reports stored in the `ranking` schema in PostgreSQL,
   retained for 180 days.
8. **Licence check (ADR-0021):** Uses an Apache-2.0 / MIT local LLM served via
   llama.cpp (MIT), verified from primary sources before first use per ADR-0021.

## Alternatives considered

* **Treating judge labels identically to owner labels:** Risks model collapse
  and silent drift away from owner preferences.
* **Hosted LLM-as-a-judge APIs:** Violates the home-network privacy rule
  (part 13, ADR-0019).

## Consequences

* Expands auxiliary labeling throughput safely with explicit provenance,
  exponential decay, owner spot audits, and weekly bias guardrails.
* Amends `docs/spec/08-ranking-learning-evaluation.md` and
  `docs/traceability/08-ranking-learning-evaluation.md`.
* Default owner spot-audit rate is `ranking.rlaif.audit_sample_rate = 0.10`
  and judge label decay half-life is `ranking.rlaif.decay_half_life_days = 60`
  (confirmed by owner on 2026-12-02). Open questions: none.
