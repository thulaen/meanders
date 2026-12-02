# ADR-0048: Position-bias corrected click modeling for learning to rank

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 8 (`docs/spec/08-ranking-learning-evaluation.md`) records owner decisions
and shown positions in phase 2 and trains the LTR ranker in phase 3. Raw click
and acceptance signals suffer from strong position bias: items shown at rank 1
receive far more attention than equally relevant items at rank 5. Training on
uncorrected engagement data reinforces the existing ranker's ordering instead
of true relevance.

## Decision

Add **position-bias corrected click modeling (inverse propensity scoring)** to
part 8 (`docs/spec/08-ranking-learning-evaluation.md`) and its traceability
matrix (`docs/traceability/08-ranking-learning-evaluation.md`, `REQ-08-071` and
`REQ-08-072`):

1. **Where propensities are estimated:** The `ranking` module estimates
   examination propensities `P(E = 1 | k)` per display position `k` inside the
   offline batch worker over recorded shown-position and accept/click logs
   (using dual-EM / regression-EM over position and feature covariates, with
   variance-controlling clipping `ranking.ips.min_propensity`, default `0.10`).
2. **Estimation cadence:** Propensities are re-estimated weekly alongside the
   phase 3 ranker retraining job (setting `ranking.ips.window_days`, default
   90 days) and versioned in the model registry alongside the ranker artifact.
3. **How propensities enter the feature store:** Each training example receives
   its clipped inverse propensity weight `w = 1 / max(p_k, min_propensity)`
   stored in the ranking feature store as a training-only sample weight column
   (`ips_weight`); `ips_weight` is never fed as an inference-time input feature
   so serving remains position-independent.
4. **Module ownership and feature flag:** Owned by the `ranking` module (no new
   module); gated by OpenFeature flag `ranking.position_bias_ips` (ADR-0028),
   off by default until phase 3.

## Alternatives considered

* **Using shown position as an inference feature:** Leaks display bias into
  scoring and fails when position is absent at inference time.
* **Online result randomization:** Disrupts owner workflow in the dashboard and
  add-on; offline dual-EM over natural rank variation avoids user disruption.

## Consequences

* Phase 3 LTR training optimizes debiased preference rather than reinforcing
  top-slot inertia.
* Amends `docs/spec/08-ranking-learning-evaluation.md` and
  `docs/traceability/08-ranking-learning-evaluation.md`.
* Open question: Should the default minimum propensity clip
  `ranking.ips.min_propensity` be `0.10` (max weight 10x) (proposed: yes,
  `0.10` to prevent high-variance gradient spikes on deep ranks; owner to
  confirm on ADR acceptance)?
