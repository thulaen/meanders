# Traceability: family L4, co-visitation

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L4](../../methods/L4-covisitation.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L4-001 | L4.1 computes item-to-item cosine co-visitation similarity between forum pages over GA4 sessions within `covisit.window_days`. | L4.1 Item-to-item cosine co-visitation | Two pages co-visited in 15 of 20 sessions score high; disjoint pages score 0.0. | Either page has zero sessions in `covisit.window_days`, expect score 0.0 without divide-by-zero (derived). | none yet |
| REQ-L4-002 | L4.2 computes Dunning log-likelihood ratio (`G^2`) co-visitation significance and filters pairs below `covisit.llr_min_score`. | L4.2 Log-likelihood ratio co-visitation significance | Statistically significant niche pair outscores a chance hub co-occurrence. | Zero-cell contingency entries handled cleanly without log(0) (derived). | none yet |
| REQ-L4-003 | L4.3 dampens raw co-visitation counts by page popularity raised to `covisit.popularity_exponent` so mega-hubs do not dominate. | L4.3 Popularity-dampened co-visitation | Dampening reduces relative score of a 10,000-visit hub compared to a focused peer. | Page has visit count 1, expect finite positive denominator (derived). | none yet |
| REQ-L4-004 | L4.4 computes directed next-page transition probability within `covisit.max_step_gap` steps in GA4 sessions. | L4.4 Directed next-page transition probability | `A -> B` scores higher than `B -> A` when 80 percent of shared sessions visit A before B. | Self-transition `A -> A` on reload is excluded from link candidates (derived). | none yet |
| REQ-L4-005 | L4.5 applies exponential recency decay with half-life `covisit.half_life_days` to GA4 co-visitation counts. | L4.5 Recency-decayed co-visitation | Pair co-visited 5 times last week outscores pair co-visited 5 times 60 days ago. | Event timestamp is at current day (age 0), expect weight 1.0 (derived). | none yet |
| REQ-L4-006 | L4.6 weights co-visitation pairs by destination GA4 engagement for visits meeting `covisit.min_engaged_seconds`. | L4.6 Engagement-weighted co-visitation | Destination with 90s average engaged time outscores a 3s bounce destination. | All visits fall below `covisit.min_engaged_seconds`, expect score 0.0 (derived). | none yet |
| REQ-L4-007 | L4.7 scores destination relatedness via session-based k-NN over the top `covisit.sknn_neighbors` most similar historical GA4 sessions. | L4.7 Session-based k-NN relatedness (SKNN) | Recovers relevant page co-occurring in similar multi-page sessions. | Fewer than `covisit.sknn_neighbors` historical sessions exist, expect all available sessions used (derived). | none yet |
| REQ-L4-008 | L4.8 computes smoothed positive Pointwise Mutual Information lift (`covisit.pmi_smoothing`) over co-visitation pairs. | L4.8 Co-visitation PMI lift | Independent page visits yield 0.0; strongly coupled niche pair yields positive PMI. | Negative raw PMI clamped to 0.0 (positive PMI) (derived). | none yet |
| REQ-L4-009 | L4.9 fits a closed-form L2-regularized item-item linear model (EASE) with regularization `covisit.ease_l2_lambda` and strictly zero diagonal (no self-links). | L4.9 Regularized linear item similarity (EASE) | Enforces zero diagonal (no self-links) and recovers held-out co-visited pages. | Sparse session matrix is rank-deficient, expect L2 ridge ensures invertibility (derived). | none yet |
| REQ-L4-010 | L4.10 applies empirical-Bayes shrinkage (`covisit.shrinkage_k`) toward zero on low-support co-visitation scores. | L4.10 Minimum-support shrinkage estimator | Pair with 20 shared sessions retains over 65 percent of raw score; 1-session pair shrinks sharply. | Zero shared sessions yields shrunk score 0.0 (derived). | none yet |
| REQ-L4-011 | Each L4 method is gated by an OpenFeature flag `methods.l4.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L4-012 | Each L4 method emits telemetry reporting call count, p50 and p95 duration, active co-visitation pair counts, and shrinkage-filtered counts. | Feature flags and telemetry | Execute L4 scoring and verify call count, p50 and p95 duration, active co-visitation pair counts, and shrinkage-filtered counts update (derived). | Zero individual session IDs stored or emitted in telemetry (ADR-0019) (derived). | none yet |

## Findings

None. All findings are closed.
