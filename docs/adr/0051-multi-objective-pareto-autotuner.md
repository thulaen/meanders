# ADR-0051: Multi-objective autotuner with Pareto frontier

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 8 (`docs/spec/08-ranking-learning-evaluation.md`) specifies the phase 3
weekly autotuner, but optimizing a single scalar ranking objective can degrade
crawl budget efficiency, concentrate link equity on too few target threads, or
increase owner review effort. The autotuner needs multi-objective optimization
so trade-offs are explicit and owner-selectable.

## Decision

Extend the phase 3 autotuner in part 8
(`docs/spec/08-ranking-learning-evaluation.md`) and its traceability matrix
(`docs/traceability/08-ranking-learning-evaluation.md`, `REQ-08-073` and
`REQ-08-074`) with a **multi-objective Pareto frontier**:

1. **Four objectives:** Each weekly autotuner run computes the non-dominated
   Pareto frontier across four explicit objectives:
   - *Ranking gain* (offline NDCG / MRR lift on the evaluation set).
   - *Crawl budget impact* (estimated crawl/re-index cost).
   - *Link equity concentration* (Gini / entropy balance across target threads).
   - *Owner effort* (expected weekly review volume and edit rate).
2. **Versioned operating point:** The owner selects an operating point (either
   a named preset or a custom weight vector on the frontier) stored as a
   versioned setting (`ranking.autotuner.pareto_point`) in PostgreSQL. Every
   frontier snapshot is persisted for audit and rollback.
3. **Module ownership and feature flag:** Owned by the `ranking` module (no new
   module); gated by OpenFeature flag `ranking.pareto_autotuner` (ADR-0028),
   off by default until phase 3.

## Alternatives considered

* **Single fixed scalarized loss:** Hides trade-offs between ranking gain and
  owner review fatigue.
* **Fully autonomous operating-point switching:** Removes owner control over
  effort and link-equity concentration.

## Consequences

* Makes trade-offs across ranking gain, crawl budget, link equity, and owner
  effort transparent and versioned.
* Amends `docs/spec/08-ranking-learning-evaluation.md` and
  `docs/traceability/08-ranking-learning-evaluation.md`.
* Open question: Should the default operating point preset be `BALANCED` (equal
  normalized weight across all four objectives) until the owner picks a custom
  point (proposed: yes, `ranking.autotuner.pareto_point = BALANCED`; owner to
  confirm on ADR acceptance)?
