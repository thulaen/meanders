# ADR-0046: Conformal prediction layer for link suggestions and duplicate verdicts

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 8 (`docs/spec/08-ranking-learning-evaluation.md`) includes probability
calibration (technique 25), but point probabilities alone do not provide a
finite-sample coverage guarantee when the ranker encounters novel topics or
distribution shift. Link suggestions and duplicate verdicts need distribution-
free uncertainty quantification so the owner knows when a verdict is high
confidence versus genuinely ambiguous.

## Decision

Add a **split conformal prediction layer** to part 8
(`docs/spec/08-ranking-learning-evaluation.md`) and its traceability matrix
(`docs/traceability/08-ranking-learning-evaluation.md`, `REQ-08-067` and
`REQ-08-068`):

1. **Conformity score:** Built on the calibrated probabilities from technique
   25, the non-conformity score for a labeled pair `(x, y)` is
   `s(x, y) = 1 - p_hat(y | x)` (APS / inverse-probability score for multi-
   class duplicate verdicts and binary link acceptance).
2. **Calibration window and quantile:** The `ranking` module computes the
   finite-sample conformal quantile `q_hat` over a rolling, time-ordered
   calibration window (default 90 days, minimum 200 labeled decisions,
   configurable via `ranking.conformal.window_days` and
   `ranking.conformal.min_samples`) at target miscoverage `alpha` (default
   `0.10` for 90% coverage, setting `ranking.conformal.alpha`).
3. **Prediction sets and owner-facing display:** Every link suggestion and
   duplicate verdict carries its conformal prediction set (for example
   `{ACCEPT}`, `{REJECT}`, or `{ACCEPT, REJECT}` for uncertain items) plus the
   empirical coverage badge in the dashboard and MCP responses. Ambiguous
   multi-label sets are flagged for human review rather than auto-applied.
4. **Module ownership and feature flag:** Owned by the `ranking` module (no new
   module); gated by OpenFeature flag `ranking.conformal_prediction` (ADR-0028),
   off by default until phase 3 calibration data reaches `min_samples`.

## Alternatives considered

* **Raw calibrated thresholds only:** Provides no finite-sample coverage
  guarantee under drift.
* **Full transductive conformal prediction:** Too expensive for real-time
  composer checks and violates the 13 GB memory cap (ADR-0034).

## Consequences

* Link suggestions and duplicate verdicts expose auditable coverage guarantees
  and clear ambiguity badges to the owner.
* Amends `docs/spec/08-ranking-learning-evaluation.md` and
  `docs/traceability/08-ranking-learning-evaluation.md`.
* Open question: Should the default target miscoverage `ranking.conformal.alpha`
  be `0.10` (90% coverage) or `0.05` (95% coverage) (proposed: `0.10` to keep
  prediction sets sharp while flagging the top 10% most uncertain cases; owner
  to confirm on ADR acceptance)?
