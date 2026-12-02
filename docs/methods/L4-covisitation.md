# Family L4: co-visitation relatedness

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family measures item-to-item relatedness between forum pages from
first-party GA4 session co-visitation history (respecting GA4's 1–2 day
data lag), surfacing destination pages that real readers naturally visit
together with the source page.

All ten methods in this family are researched from primary peer-reviewed
papers (Appendix A step 4). Every method is implemented clean-room in Java
over PostgreSQL GA4 aggregates and Hipparchus (ADR-0021) from the published
idea only.

## Weight balance (ADR-0017)

Every method in L4 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L4.1 | Item-to-item cosine co-visitation | Paper-inspired (Linden et al. 2003) | 0.14 | 0.04 | 0.24 | 0.28 |
| L4.2 | Log-likelihood ratio co-visitation significance | Paper-inspired (Dunning 1993) | 0.12 | 0.04 | 0.22 | 0.26 |
| L4.3 | Popularity-dampened co-visitation | Paper-inspired (Davidson et al. 2010) | 0.12 | 0.04 | 0.22 | 0.26 |
| L4.4 | Directed next-page transition probability | Paper-inspired (Rendle et al. 2010) | 0.11 | 0.04 | 0.20 | 0.24 |
| L4.5 | Recency-decayed co-visitation | Paper-inspired (Ding & Li 2005) | 0.09 | 0.03 | 0.18 | 0.22 |
| L4.6 | Engagement-weighted co-visitation | Paper-inspired (Fox et al. 2005) | 0.10 | 0.03 | 0.18 | 0.22 |
| L4.7 | Session-based k-NN relatedness (SKNN) | Paper-inspired (Ludewig & Jannach 2018) | 0.08 | 0.03 | 0.16 | 0.20 |
| L4.8 | Co-visitation PMI lift | Paper-inspired (Church & Hanks 1990) | 0.08 | 0.03 | 0.16 | 0.20 |
| L4.9 | Regularized linear item similarity (EASE) | Paper-inspired (Steck 2019) | 0.08 | 0.03 | 0.16 | 0.20 |
| L4.10 | Minimum-support shrinkage estimator | Paper-inspired (Bell & Koren 2007) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L4.1 Item-to-item cosine co-visitation

* **Origin:** paper-inspired (Linden, Smith & York 2003).
* **What it does:** Computes cosine similarity between forum pages over
  binary GA4 session co-visitation counts (canonicalized via C14.1),
  producing a symmetric item-to-item relatedness score.
* **Sources:** Greg Linden, Brent Smith, and Jeremy York, *Amazon.com
  Recommendations: Item-to-Item Collaborative Filtering*, IEEE Internet
  Computing 2003 (https://doi.org/10.1109/MIC.2003.1167344).
* **Clean-room note:** Standard item-item cosine similarity computed in
  Java over stored GA4 session-page tables.
* **Settings:** `covisit.window_days` (default 90, limits 30 to 180),
  `covisit.min_shared_sessions` (default 3, limits 2 to 20).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Core
  co-visitation baseline.
* **Tests:** two pages co-visited in 15 of 20 sessions score high; pages
  with zero shared sessions score 0.0.
* **Verified:** 2026-12-02.

### L4.2 Log-likelihood ratio co-visitation significance

* **Origin:** paper-inspired (Dunning 1993).
* **What it does:** Applies Dunning's log-likelihood ratio (`G^2`) to the
  2x2 contingency table of GA4 session visits for pages A and B, filtering
  out accidental co-visits with globally popular pages.
* **Sources:** Ted Dunning, *Accurate Methods for the Statistics of
  Surprise and Coincidence*, Computational Linguistics 1993
  (https://aclanthology.org/J93-1003/).
* **Clean-room note:** Standard contingency-table log-likelihood ratio
  implemented in Java.
* **Settings:** `covisit.llr_min_score` (default 10.0, limits 3.0 to 50.0).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. High
  statistical precision on sparse forum traffic.
* **Tests:** a statistically significant niche pair outscores a chance
  co-visit with the site's busiest thread.
* **Verified:** 2026-12-02.

### L4.3 Popularity-dampened co-visitation

* **Origin:** paper-inspired (Davidson et al. 2010).
* **What it does:** Normalizes raw co-visitation counts by a dampened
  product of both pages' marginal visit counts so high-traffic hub pages do
  not crowd out mid-traffic topical matches.
* **Sources:** James Davidson et al., *The YouTube Video Recommendation
  System*, ACM RecSys 2010 (https://doi.org/10.1145/1864708.1864770).
* **Clean-room note:** Implements configurable power-law popularity
  dampening in Java over GA4 visit counts.
* **Settings:** `covisit.popularity_exponent` (default 0.70, limits 0.30
  to 1.00).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Keeps
  co-visitation suggestions balanced across traffic tiers.
* **Tests:** dampening reduces the relative score of a 10,000-visit hub
  compared with a 200-visit topical peer.
* **Verified:** 2026-12-02.

### L4.4 Directed next-page transition probability

* **Origin:** paper-inspired (Rendle, Freudenthaler & Schmidt-Thieme 2010).
* **What it does:** Computes the directed probability that a GA4 session
  visits page B *after* visiting page A, capturing natural reading order
  (for example overview -> troubleshooting) rather than treating co-visits
  as undirected.
* **Sources:** Steffen Rendle, Christoph Freudenthaler, and Lars
  Schmidt-Thieme, *Factorizing Personalized Markov Chains for Next-Basket
  Recommendation*, WWW 2010 (https://doi.org/10.1145/1772690.1772773).
* **Clean-room note:** Computes first-order directed transition counts in
  Java from ordered GA4 session page paths.
* **Settings:** `covisit.max_step_gap` (default 2, limits 1 to 5).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Aligns
  internal links with real reader flow.
* **Tests:** `A -> B` scores higher than `B -> A` when 80% of shared
  sessions visit A before B.
* **Verified:** 2026-12-02.

### L4.5 Recency-decayed co-visitation

* **Origin:** paper-inspired (Ding & Li 2005).
* **What it does:** Applies an exponential time-decay half-life to GA4
  session co-visitation counts so recent reader behavior outweighs older
  seasonal or outdated journeys.
* **Sources:** Yi Ding and Xue Li, *Time Weight Collaborative Filtering*,
  ACM CIKM 2005 (https://doi.org/10.1145/1099554.1099689).
* **Clean-room note:** Standard exponential half-life weighting in Java
  over daily GA4 session aggregates.
* **Settings:** `covisit.half_life_days` (default 30, limits 14 to 90).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  co-visitation responsive to new threads.
* **Tests:** a pair co-visited 5 times last week outscores a pair
  co-visited 5 times 60 days ago.
* **Verified:** 2026-12-02.

### L4.6 Engagement-weighted co-visitation

* **Origin:** paper-inspired (Fox et al. 2005).
* **What it does:** Weights each co-visitation pair by the GA4 engagement
  rate and engaged time on the destination page, discounting quick bounces
  where readers immediately backed out.
* **Sources:** Steve Fox et al., *Evaluating implicit measures to improve
  web search*, ACM TOIS 2005 (https://doi.org/10.1145/1059981.1059982).
* **Clean-room note:** Multiplies GA4 co-visit weights by normalized
  destination engagement signals in Java.
* **Settings:** `covisit.min_engaged_seconds` (default 15, limits 5 to
  60).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Ensures
  co-visitation reflects satisfied reading rather than misclicks.
* **Tests:** a destination with 90s average engaged time outscores a 3s
  bounce destination with the same co-visit count.
* **Verified:** 2026-12-02.

### L4.7 Session-based k-NN relatedness (SKNN)

* **Origin:** paper-inspired (Ludewig & Jannach 2018).
* **What it does:** Finds the top-`k` historical GA4 sessions most similar
  to sessions containing page A (by Jaccard overlap) and aggregates the
  other pages visited in those neighbor sessions.
* **Sources:** Malte Ludewig and Dietmar Jannach, *Evaluation of
  Session-based Recommendation Algorithms*, UMUAI 2018
  (https://doi.org/10.1007/s11257-018-9209-6).
* **Clean-room note:** Bounded-sample session k-NN computed in Java during
  overnight batch runs.
* **Settings:** `covisit.sknn_neighbors` (default 50, limits 10 to 200).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Captures multi-page session context beyond pairwise co-visits.
* **Tests:** recovers a relevant page co-occurring in similar multi-page
  sessions.
* **Verified:** 2026-12-02.

### L4.8 Co-visitation PMI lift

* **Origin:** paper-inspired (Church & Hanks 1990).
* **What it does:** Computes positive Pointwise Mutual Information (PMI)
  over GA4 co-visitation probabilities relative to marginal page visit
  probabilities, highlighting niche page pairs with unusually strong lift.
* **Sources:** Kenneth Ward Church and Patrick Hanks, *Word Association
  Norms, Mutual Information, and Lexicography*, Computational Linguistics
  1990 (https://aclanthology.org/J90-1003/).
* **Clean-room note:** Standard positive PMI computed in Java over GA4
  session counts.
* **Settings:** `covisit.pmi_smoothing` (default 1.0, limits 0.1 to 5.0).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Surfaces high-affinity long-tail pairs.
* **Tests:** independent page visits yield 0.0; strongly coupled niche
  pages yield high positive lift.
* **Verified:** 2026-12-02.

### L4.9 Regularized linear item similarity (EASE)

* **Origin:** paper-inspired (Steck 2019).
* **What it does:** Fits a closed-form L2-regularized item-item linear
  autoencoder with zero diagonal over active forum pages' GA4 session
  matrix in overnight batch jobs using Hipparchus (ADR-0021), capturing
  higher-order co-visitation correlations.
* **Sources:** Harald Steck, *Embarrassingly Shallow Autoencoders for
  Sparse Data*, WWW 2019 (https://doi.org/10.1145/3308558.3313710).
* **Clean-room note:** Closed-form regularized Gram-matrix inversion in
  Java restricted to top active pages so memory stays inside the 13 GB cap.
* **Settings:** `covisit.ease_l2_lambda` (default 500.0, limits 50.0 to
  2000.0), `covisit.ease_max_active_pages` (default 5000, limits 1000 to
  10000).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Strong
  collaborative-filtering signal without GPU training.
* **Tests:** enforces zero diagonal (no self-links) and recovers held-out
  co-visited pages on a synthetic session matrix.
* **Verified:** 2026-12-02.

### L4.10 Minimum-support shrinkage estimator

* **Origin:** paper-inspired (Bell & Koren 2007).
* **What it does:** Applies empirical-Bayes shrinkage toward zero on raw
  co-visitation scores when the number of shared GA4 sessions is small,
  preventing 1- or 2-session coincidences from outranking well-supported
  pairs.
* **Sources:** Robert M. Bell and Yehuda Koren, *Scalable Collaborative
  Filtering with Jointly Derived Neighborhood Interpolation Weights*, ACM
  KDD 2007 (https://doi.org/10.1145/1281192.1281206).
* **Clean-room note:** Standard `n / (n + shrinkage)` dampening factor
  applied in Java.
* **Settings:** `covisit.shrinkage_k` (default 10, limits 3 to 50).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Stabilizes co-visitation scores on low-traffic forum threads.
* **Tests:** a pair with 20 shared sessions retains >65% of its raw score
  under `k=10`, while a 1-session coincidence is shrunk by >90%.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l4.<number>` (for example `methods.l4.1`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), active co-visitation pair counts, and shrinkage-filtered counts.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for L4.1 to L4.10? Recommendation:
   approve them as starting points for the autotuner.
