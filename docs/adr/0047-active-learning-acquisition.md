# ADR-0047: Active learning acquisition for the labeled set

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 8 (`docs/spec/08-ranking-learning-evaluation.md`) builds the evaluation
and training labeled set from owner decisions and a weekly audit sample, but
random sampling spends scarce owner labeling time on easy, redundant pairs.
Selecting the most informative next items to label by uncertainty and diversity
accelerates ranker convergence while keeping every selection auditable.

## Decision

Add **active learning acquisition** to part 8
(`docs/spec/08-ranking-learning-evaluation.md`) and its traceability matrix
(`docs/traceability/08-ranking-learning-evaluation.md`, `REQ-08-069` and
`REQ-08-070`):

1. **Acquisition strategy (uncertainty + diversity):** The `ranking` module
   selects the next unlabeled items for the owner's labeling queue using a
   hybrid uncertainty-and-diversity score:
   - *Uncertainty:* margin/entropy from the calibrated ranker (or multi-label
     conformal prediction set size from ADR-0046 when enabled).
   - *Diversity:* farthest-first / k-center coverage over dense embeddings so
     selected items span distinct forum topics and link families rather than
     clustering on one thread.
2. **Mandatory acquisition audit trail:** Every acquired item records its
   `acquisition_reason` (e.g., `CONFORMAL_AMBIGUOUS`, `LOW_MARGIN`,
   `DIVERSITY_COVERAGE`, `RANDOM_CONTROL`), uncertainty score, diversity
   distance, and model version in PostgreSQL so label-selection bias can be
   audited and stratified during evaluation.
3. **Random control slice:** At least 20% of each weekly labeling batch
   (`ranking.active_learning.control_ratio`, default `0.20`) is drawn uniformly
   at random to preserve an unbiased evaluation monitor.
4. **Module ownership and feature flag:** Owned by the `ranking` module (no new
   module); gated by OpenFeature flag `ranking.active_learning` (ADR-0028), off
   by default until phase 3.

## Alternatives considered

* **Pure uncertainty sampling:** Clusters on noisy boundary items and starves
  under-represented forum sections.
* **Pure random sampling:** Wastes owner labeling budget on already-settled
  pairs.

## Consequences

* Owner labeling effort focuses on high-value ambiguous and diverse items while
  preserving a 20% random control slice for unbiased drift monitoring.
* Amends `docs/spec/08-ranking-learning-evaluation.md` and
  `docs/traceability/08-ranking-learning-evaluation.md`.
* Open question: Should the random control slice default to `0.20` (20%) of
  each weekly labeling batch (proposed: yes, `ranking.active_learning.control_ratio = 0.20`;
  owner to confirm on ADR acceptance)?
