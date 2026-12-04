# Family M8: causal and counterfactual checks (meta-algorithm, M2 Evidence layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M2 Evidence (gates M3 Search and M4 Allocation; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family verifies whether observed Search Console
and GA4 gains after internal linking or autopilot weight shifts are genuine
causal effects rather than seasonal waves, Google updates, or selection bias.
It brings potential-outcomes matching, inverse-propensity weighting, doubly
robust estimation, synthetic controls, staggered difference-in-differences,
double machine learning, causal DAG backdoor guards, and Rosenbaum hidden-bias
sensitivity checks directly into the M2 evidence gate.

All ten methods are paper-inspired from foundational peer-reviewed causal
inference and econometrics literature and implemented clean-room in Java
(Apache Commons Statistics and Numbers for distributions/tests; Hipparchus
strictly for Kalman matrices and QP solvers; Tribuo for cross-fitted learners
per ADR-0036, Gap 237 / ADR-0097). Under the two-speed execution architecture
(ADR-0091, Part 34), cross-fitted propensity/outcome models, synthetic-control
quadratic programs, and sensitivity bounds run during `Heavy-JVM` and store
auditable lift verdicts in PostgreSQL.

## Weight balance (ADR-0017, ADR-0091)

Every method in M8 has a proposed starting weight, floor, ceiling, and share
cap inside the M8 causal-verification ensemble. Starting weights sum to 1.00
across all ten methods; no method can be set to zero or switched off by an
agent or meta-algorithm (only the owner may disable a method for safety via
M1.10). M1 guardrails can always veto or reverse M8 outputs.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M8.1 | Doubly robust AIPW lift estimator | Paper-inspired (Robins et al. 1994) | 0.12 | 0.04 | 0.22 | 0.26 |
| M8.2 | Synthetic control counterfactual builder | Paper-inspired (Abadie et al. 2010) | 0.12 | 0.04 | 0.22 | 0.26 |
| M8.3 | Staggered cohort diff-in-diff estimator | Paper-inspired (Callaway & Sant'Anna 2021) | 0.11 | 0.04 | 0.20 | 0.24 |
| M8.4 | Double debiased ML orthogonal lift | Paper-inspired (Chernozhukov et al. 2018) | 0.11 | 0.04 | 0.20 | 0.24 |
| M8.5 | Propensity-score balance and IPW guard | Paper-inspired (Rosenbaum & Rubin 1983) | 0.10 | 0.03 | 0.18 | 0.22 |
| M8.6 | Bayesian structural counterfactual lift | Paper-inspired (Brodersen et al. 2015) | 0.10 | 0.03 | 0.18 | 0.22 |
| M8.7 | Rosenbaum hidden-confounder sensitivity | Paper-inspired (Rosenbaum 2002) | 0.09 | 0.03 | 0.17 | 0.21 |
| M8.8 | Causal DAG backdoor adjustment audit | Paper-inspired (Pearl 1995) | 0.09 | 0.03 | 0.17 | 0.21 |
| M8.9 | Potential-outcomes SUTVA interference guard | Paper-inspired (Rubin 1974) | 0.08 | 0.03 | 0.16 | 0.20 |
| M8.10 | Instrumental-variable local lift check | Paper-inspired (Imbens & Angrist 1994) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M8.1 Doubly robust AIPW lift estimator

* **Origin:** paper-inspired (Robins, Rotnitzky & Zhao 1994).
* **What it does:** Combines an outcome regression model with an inverse
  propensity-score weighting model so the estimated SEO lift remains consistent
  if either the propensity model or the outcome model is correctly specified.
* **Sources:** James M. Robins, Andrea Rotnitzky, and Lue Ping Zhao,
  *Estimation of Regression Coefficients When Some Regressors Are Not Always
  Observed*, Journal of the American Statistical Association 89(427), 1994,
  pages 846 to 866, DOI 10.1080/01621459.1994.10476818.
* **Clean-room note:** Uses the published augmented inverse probability
  weighting (AIPW) estimator, written independently in Java with trimmed
  propensity weights to prevent variance explosion.
* **Settings:** `m8.aipw.propensity_trim` (default 0.05, limits 0.01 to 0.15),
  `m8.aipw.min_treated_pages` (default 15, limits 5 to 100).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Robust
  flagship causal estimator for observational and semi-randomized link cohorts.
* **Tests:** recovers true synthetic lift accurately even when one of the two
  nuisance models (propensity or outcome) is deliberately misspecified.
* **Verified:** 2026-12-03.

### M8.2 Synthetic control counterfactual builder

* **Origin:** paper-inspired (Abadie, Diamond & Hainmueller 2010).
* **What it does:** Constructs a non-negative convex combination of untreated
  control pages whose pre-intervention Search Console trend closely tracks the
  treated topic cluster, plus runs in-space placebo checks over donor pages.
* **Sources:** Alberto Abadie, Alexis Diamond, and Jens Hainmueller,
  *Synthetic Control Methods for Comparative Case Studies: Estimating the
  Effect of California's Tobacco Control Program*, Journal of the American
  Statistical Association 105(490), 2010, pages 493 to 505, DOI
  10.1198/jasa.2009.ap08746.
* **Clean-room note:** Uses the published simplex-constrained donor weighting
  and placebo RMSPE ratio check, solved cleanly in Java via projected gradient
  during `Heavy-JVM`.
* **Settings:** `m8.synth.pre_weeks` (default 12, limits 6 to 52),
  `m8.synth.max_donors` (default 50, limits 10 to 200).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Ideal for
  evaluating whole-cluster linking rollouts where few treated clusters exist.
* **Tests:** recovers an injected +15% post-period lift with placebo rank in
  the top tail and returns near-zero lift on untreated placebo runs.
* **Verified:** 2026-12-03.

### M8.3 Staggered cohort diff-in-diff estimator

* **Origin:** paper-inspired (Callaway & Sant'Anna 2021).
* **What it does:** Computes group-time average treatment effects cleanly when
  internal links are rolled out across different weeks, avoiding the negative-
  weighting bias that classic two-way fixed effects suffer under staggered
  adoption.
* **Sources:** Brantly Callaway and Pedro H. C. Sant'Anna, *Difference-in-
  Differences with multiple time periods*, Journal of Econometrics 225(2),
  2021, pages 200 to 230, DOI 10.1016/j.jeconom.2020.12.001.
* **Clean-room note:** Uses the published group-time cohort comparison against
  never-treated and not-yet-treated control pages, implemented independently in
  Java over weekly GSC panel snapshots.
* **Settings:** `m8.csdid.min_cohort_size` (default 10, limits 5 to 100),
  `m8.csdid.pretrend_alpha` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Essential
  because forum linking naturally rolls out across weeks rather than all at
  once.
* **Tests:** recovers true heterogeneous staggered effects without sign flip
  where naive pooled DiD fails.
* **Verified:** 2026-12-03.

### M8.4 Double debiased ML orthogonal lift

* **Origin:** paper-inspired (Chernozhukov et al. 2018).
* **What it does:** Uses cross-fitted Neyman-orthogonal residual-on-residual
  regression (with Tribuo/XGBoost4J nuisance learners) to estimate causal lift
  after controlling for rich high-dimensional page features without
  regularization bias.
* **Sources:** Victor Chernozhukov, Denis Chetverikov, Mert Demirer, Esther
  Duflo, Christian Hansen, Whitney Newey, and James Robins, *Double/debiased
  machine learning for treatment and structural parameters*, The Econometrics
  Journal 21(1), 2018, pages C1 to C68, DOI 10.1111/ectj.12097.
* **Clean-room note:** Uses the published K-fold cross-fitting and Neyman-
  orthogonal score equations, implemented independently in Java during
  `Heavy-JVM`.
* **Settings:** `m8.dml.cv_folds` (default 5, limits 3 to 10),
  `m8.dml.min_samples` (default 100, limits 40 to 1000).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Handles
  rich nonlinear confounders (age, authority, length, topic) cleanly.
* **Tests:** achieves valid 95% confidence interval coverage on nonlinear
  synthetic confounded data where naive regression is heavily biased.
* **Verified:** 2026-12-03.

### M8.5 Propensity-score balance and IPW guard

* **Origin:** paper-inspired (Rosenbaum & Rubin 1983).
* **What it does:** Verifies covariate overlap and post-weighting standardized
  mean balance between linked pages and unlinked control pages before any
  observational lift estimate is allowed into M2 evidence.
* **Sources:** Paul R. Rosenbaum and Donald B. Rubin, *The central role of the
  propensity score in observational studies for causal effects*, Biometrika
  70(1), 1983, pages 41 to 55, DOI 10.1093/biomet/70.1.41.
* **Clean-room note:** Uses the published propensity-score balancing score and
  standardized-difference diagnostic, written independently in Java with
  logistic propensity models.
* **Settings:** `m8.ps.max_smd` (default 0.10, limits 0.05 to 0.25),
  `m8.ps.overlap_min` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Blocks
  apples-to-oranges comparisons between top pillars and thin replies.
* **Tests:** an imbalanced treated-vs-control split with SMD 0.45 is flagged
  and rejected; a balanced split with SMD 0.04 passes.
* **Verified:** 2026-12-03.

### M8.6 Bayesian structural counterfactual lift

* **Origin:** paper-inspired (Brodersen et al. 2015).
* **What it does:** Fits a state-space regression counterfactual using
  untreated control topic series and spike-and-slab predictor selection to
  compute posterior credible intervals on cumulative post-linking click lift.
* **Sources:** Kay H. Brodersen, Fabian Gallusser, Jim Koehler, Nicolas Remy,
  and Steven L. Scott, *Inferring causal impact using Bayesian structural
  time-series models*, The Annals of Applied Statistics 9(1), 2015, pages 247
  to 274, DOI 10.1214/14-AOAS788.
* **Clean-room note:** Uses the published local-level-plus-regression
  structural counterfactual formulation, implemented cleanly in Java with
  Hipparchus Kalman smoothing during `Heavy-JVM` (complementing M2.5/C18.5 with
  bounded ensemble weighting).
* **Settings:** `m8.bsts.credible_level` (default 0.95, limits 0.80 to 0.99),
  `m8.bsts.pre_min_days` (default 42, limits 21 to 180).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Produces
  intuitive counterfactual bands resilient to weekday and seasonal cycles.
* **Tests:** injected +20% click shift lies cleanly inside the 95% posterior
  lift interval; zero-shift series contains 0 inside the interval.
* **Verified:** 2026-12-03.

### M8.7 Rosenbaum hidden-confounder sensitivity

* **Origin:** paper-inspired (Rosenbaum 2002).
* **What it does:** Computes the minimum unobserved confounding odds ratio
  ($\Gamma$) required to explain away a seemingly significant lift result,
  requiring higher $\Gamma$ robustness before approving big weight moves.
* **Sources:** Paul R. Rosenbaum, *Observational Studies*, 2nd edition,
  Springer, 2002, DOI 10.1007/978-1-4757-3692-2.
* **Clean-room note:** Uses the published Wilcoxon signed-rank sensitivity
  bounds over matched page pairs, implemented independently in Java.
* **Settings:** `m8.rosenbaum.min_gamma` (default 1.30, limits 1.05 to 3.00),
  `m8.rosenbaum.alpha` (default 0.05, limits 0.01 to 0.10).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Distinguishes
  rock-solid gains from fragile results sensitive to hidden confounders.
* **Tests:** a barely significant result fails at $\Gamma = 1.30$; a strong
  consistent gain remains significant above $\Gamma = 1.30$.
* **Verified:** 2026-12-03.

### M8.8 Causal DAG backdoor adjustment audit

* **Origin:** paper-inspired (Pearl 1995).
* **What it does:** Checks candidate adjustment covariate sets against the
  explicit forum causal graph (for example, adjusting for pre-link page age
  and authority while forbidding post-treatment collider conditioning such as
  post-link impressions) so regressions never introduce collider bias.
* **Sources:** Judea Pearl, *Causal diagrams for empirical research*,
  Biometrika 82(4), 1995, pages 669 to 688, DOI 10.1093/biomet/82.4.669.
* **Clean-room note:** Uses the published d-separation and backdoor criterion
  algorithm implemented independently in Java over Meanders' declared variable
  DAG.
* **Settings:** `m8.dag.reject_colliders` (default true, fixed true),
  `m8.dag.max_adjustment_vars` (default 12, limits 3 to 30).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Prevents
  subtle post-treatment bias in automated feature-selection regressions.
* **Tests:** including a post-treatment descendant in the covariate set fails
  the backdoor check; a valid pre-treatment adjustment set passes.
* **Verified:** 2026-12-03.

### M8.9 Potential-outcomes SUTVA interference guard

* **Origin:** paper-inspired (Rubin 1974).
* **What it does:** Checks whether treated and control pages share heavy
  internal links or overlapping Search Console queries (network spillover /
  SUTVA violation), discounting contaminated control pages or shifting to
  cluster-level randomization units automatically.
* **Sources:** Donald B. Rubin, *Estimating causal effects of treatments in
  randomized and nonrandomized studies*, Journal of Educational Psychology
  66(5), 1974, pages 688 to 701, DOI 10.1037/h0037350.
* **Clean-room note:** Uses the published potential-outcomes stability (no
  interference) requirement, verified in Java via graph-distance and query-
  overlap spillover audits across M4.3 split assignments.
* **Settings:** `m8.sutva.max_cross_edge_ratio` (default 0.10, limits 0.01 to
  0.30), `m8.sutva.min_hop_buffer` (default 2, limits 1 to 4).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Stops
  internal links from leaking treatment effects into the control group.
* **Tests:** when 40% of control pages receive direct links from treated pages,
  the interference guard triggers cluster-level separation.
* **Verified:** 2026-12-03.

### M8.10 Instrumental-variable local lift check

* **Origin:** paper-inspired (Imbens & Angrist 1994).
* **What it does:** Uses randomized suggestion queue ordering and pacing slot
  availability as an encouragement instrument for owner-accepted placements to
  estimate local average treatment effects (LATE) free of editorial selection
  bias.
* **Sources:** Guido W. Imbens and Joshua D. Angrist, *Identification and
  Estimation of Local Average Treatment Effects*, Econometrica 62(2), 1994,
  pages 467 to 475, DOI 10.2307/2951620.
* **Clean-room note:** Uses the published Wald/two-stage instrumental-variable
  ratio with first-stage F-statistic strength guard, written independently in
  Java over randomized ACP queue order logs; returns `"not run"` during Day
  1–60 cold start whenever complier denominator is zero or below
  `m8.iv.min_complier_share` (zero `NaN`/0-div, Gap 260 / ADR-0097).
* **Settings:** `m8.iv.min_first_stage_f` (default 10.0, limits 5.0 to 30.0),
  `m8.iv.min_complier_share` (default 0.15, limits 0.05 to 0.50).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Isolates
  true placement lift even though the owner selectively accepts suggestions.
* **Tests:** weak instrument with first-stage F = 2 is rejected as under-
  identified; strong encouragement instrument recovers true complier lift.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m8.<number>` (for example
  `methods.m8.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` evaluation duration
  (p50 and p95), balance/SUTVA rejection counts, Rosenbaum $\Gamma$ summaries,
  and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
