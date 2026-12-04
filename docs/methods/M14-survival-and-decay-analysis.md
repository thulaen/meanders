# Family M14: survival and decay analysis (meta-algorithm, M2 Evidence layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M2 Evidence (gates M3 Search and M4 Allocation; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family models time-to-event lifecycles across
forum threads, rankings, and placed internal links under right-censoring (when
an observation window ends before a page decays, graduates, or gets indexed).
Using Kaplan-Meier survival curves, Cox proportional hazards, Nelson-Aalen
cumulative hazards, Weibull parametric decay, Fine-Gray competing risks,
log-rank and Prentice weighted rank tests, marginal recurrent-event models, and
random survival forests, it tells M2 and C12/C19 accurately how fast pages
gain indexation or lose search visibility without biasing against newly
published threads.

All ten methods are paper-inspired from foundational peer-reviewed survival-
analysis literature and implemented clean-room in Java (Apache Commons
Statistics and Numbers for distributions/tests; Hipparchus strictly for
matrices and numerical optimization per ADR-0036, Gap 237 / ADR-0097).
Under the two-speed execution architecture (ADR-0091, Part 34), survival curves,
Cox partial-likelihood fits, and random survival forest ensembles pre-compute
during `Heavy-JVM` and persist hazard tables in PostgreSQL.

## Weight balance (ADR-0017, ADR-0091)

Every method in M14 has a proposed starting weight, floor, ceiling, and share
cap inside the M14 survival-analysis ensemble. Starting weights sum to 1.00
across all ten methods; no method can be set to zero or switched off by an
agent or meta-algorithm (only the owner may disable a method for safety via
M1.10). M1 guardrails can always veto or reverse M14 outputs.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M14.1 | Kaplan-Meier right-censored survival curve | Paper-inspired (Kaplan & Meier 1958) | 0.12 | 0.04 | 0.22 | 0.26 |
| M14.2 | Cox proportional-hazards decay regressor | Paper-inspired (Cox 1972) | 0.12 | 0.04 | 0.22 | 0.26 |
| M14.3 | Nelson-Aalen cumulative hazard estimator | Paper-inspired (Nelson 1972; Aalen 1978) | 0.11 | 0.04 | 0.20 | 0.24 |
| M14.4 | Weibull accelerated-failure half-life fit | Paper-inspired (Weibull 1951) | 0.11 | 0.04 | 0.20 | 0.24 |
| M14.5 | Fine-Gray competing-risk subdistribution | Paper-inspired (Fine & Gray 1999) | 0.10 | 0.03 | 0.18 | 0.22 |
| M14.6 | Mantel-Haenszel log-rank cohort test | Paper-inspired (Mantel 1966) | 0.10 | 0.03 | 0.18 | 0.22 |
| M14.7 | Prentice early-weighted censored rank test | Paper-inspired (Prentice 1978) | 0.09 | 0.03 | 0.17 | 0.21 |
| M14.8 | Marginal recurrent-event failure model | Paper-inspired (Wei et al. 1989) | 0.09 | 0.03 | 0.17 | 0.21 |
| M14.9 | Random survival forest nonlinear hazard | Paper-inspired (Ishwaran et al. 2008) | 0.08 | 0.03 | 0.16 | 0.20 |
| M14.10 | Martingale-residual hazard fit diagnostic | Paper-inspired (Aalen 1978) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M14.1 Kaplan-Meier right-censored survival curve

* **Origin:** paper-inspired (Kaplan & Meier 1958).
* **What it does:** Estimates nonparametric survival curves for time-to-index,
  time-to-rank-graduation, and time-to-traffic-decay across forum cohorts while
  properly handling active right-censored threads that have not yet experienced
  the event.
* **Sources:** E. L. Kaplan and Paul Meier, *Nonparametric Estimation from
  Incomplete Observations*, Journal of the American Statistical Association
  53(282), 1958, pages 457 to 481, DOI 10.1080/01621459.1958.10501452.
* **Clean-room note:** Uses the published product-limit estimator with
  Greenwood variance bands implemented independently in Java.
* **Settings:** `m14.km.min_at_risk` (default 10, limits 5 to 100),
  `m14.km.conf_level` (default 0.95, limits 0.80 to 0.99).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Exact
  censored baseline for measuring how long placed links keep delivering clicks.
* **Tests:** matches exact textbook product-limit survival probabilities on a
  10-subject censored fixture without biasing censored rows as failures.
* **Verified:** 2026-12-03.

### M14.2 Cox proportional-hazards decay regressor

* **Origin:** paper-inspired (Cox 1972).
* **What it does:** Quantifies how page covariates (inbound link count, topic
  category, update recency, and C8 quality) multiplicatively accelerate or slow
  traffic decay and graduation hazards without assuming a fixed baseline curve.
* **Sources:** D. R. Cox, *Regression Models and Life-Tables*, Journal of the
  Royal Statistical Society: Series B 34(2), 1972, pages 187 to 220, DOI
  10.1111/j.2517-6161.1972.tb00899.x.
* **Clean-room note:** Uses the published partial-likelihood Newton-Raphson
  estimator with Breslow tie handling written independently in Java during
  `Heavy-JVM`.
* **Settings:** `m14.cox.l2_ridge` (default 0.10, limits 0.01 to 5.00),
  `m14.cox.max_iters` (default 40, limits 10 to 150).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Isolates
  which content and link factors truly extend evergreen thread longevity.
* **Tests:** recovers the true positive hazard-ratio covariate on synthetic
  censored survival data within standard-error tolerance.
* **Verified:** 2026-12-03.

### M14.3 Nelson-Aalen cumulative hazard estimator

* **Origin:** paper-inspired (Nelson 1972; Aalen 1978).
* **What it does:** Computes smooth nonparametric cumulative hazard rates over
  time for link rot, broken targets, and ranking drop-offs, enabling clean
  instantaneous hazard smoothing across forum sections.
* **Sources:** Wayne Nelson, *Theory and Applications of Hazard Plotting for
  Censored Failure Data*, Technometrics 14(4), 1972, pages 945 to 966, DOI
  10.1080/00401706.1972.10488991; Odd Aalen, *Nonparametric Inference for a
  Family of Counting Processes*, The Annals of Statistics 6(4), 1978, pages 701
  to 726, DOI 10.1214/aos/1176344247.
* **Clean-room note:** Uses the published event-over-risk-set cumulative sum
  and kernel hazard smoother implemented independently in Java.
* **Settings:** `m14.na.smooth_bandwidth_days` (default 14, limits 3 to 60),
  `m14.na.min_events` (default 5, limits 2 to 50).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Cleanly
  tracks instantaneous decay risk over a thread's lifetime.
* **Tests:** cumulative hazard increases monotonically at event times and
  remains flat across censored-only intervals.
* **Verified:** 2026-12-03.

### M14.4 Weibull accelerated-failure half-life fit

* **Origin:** paper-inspired (Weibull 1951).
* **What it does:** Fits parametric two-parameter Weibull shape ($k$) and scale
  ($\lambda$) per forum category to distinguish infant-mortality short-lived
  topics ($k < 1$), constant-rate random decay ($k \approx 1$), and aging
  wear-out technical guides ($k > 1$).
* **Sources:** Waloddi Weibull, *A Statistical Distribution Function of Wide
  Applicability*, Journal of Applied Mechanics 18(3), 1951, pages 293 to 297,
  DOI 10.1115/1.4010337.
* **Clean-room note:** Uses the published Weibull maximum-likelihood estimator
  over right-censored lifetimes written independently in Java with Hipparchus.
* **Settings:** `m14.weibull.min_uncensored` (default 15, limits 5 to 100),
  `m14.weibull.shape_bounds_max` (default 5.0, limits 2.0 to 10.0).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Separates
  perishable news threads from aging evergreen handbooks mathematically.
* **Tests:** recovers $k > 1.5$ on synthetic aging data and $k < 0.8$ on
  infant-mortality data accurately.
* **Verified:** 2026-12-03.

### M14.5 Fine-Gray competing-risk subdistribution

* **Origin:** paper-inspired (Fine & Gray 1999).
* **What it does:** Estimates cumulative incidence cleanly when a thread faces
  mutually exclusive competing outcomes (for example, graduating to top-7 vs.
  being merged/archived vs. losing indexation), preventing standard Kaplan-
  Meier from overstating any single outcome probability.
* **Sources:** Jason P. Fine and Robert J. Gray, *A Proportional Hazards Model
  for the Subdistribution of a Competing Risk*, Journal of the American
  Statistical Association 94(446), 1999, pages 496 to 509, DOI
  10.1080/01621459.1999.10474144.
* **Clean-room note:** Uses the published inverse-probability-of-censoring
  weighted subdistribution hazard estimator implemented in Java during
  `Heavy-JVM`.
* **Settings:** `m14.fg.max_risks` (default 4, limits 2 to 8),
  `m14.fg.censor_weight_floor` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Produces
  calibrated probabilities across C19's competing page-state transitions.
* **Tests:** summed cumulative incidences across all competing risks never
  exceed 1.0 on any synthetic censored cohort.
* **Verified:** 2026-12-03.

### M14.6 Mantel-Haenszel log-rank cohort test

* **Origin:** paper-inspired (Mantel 1966).
* **What it does:** Tests whether a challenger linking configuration achieves a
  statistically faster time-to-graduation or longer ranking retention curve
  than the control cohort across the entire right-censored observation horizon.
* **Sources:** Nathan Mantel, *Evaluation of Survival Data and Two New Rank
  Order Statistics Arising in Its Consideration*, Cancer Chemotherapy Reports
  50(3), 1966, pages 163 to 170 (PubMed PMID 5910392).
* **Clean-room note:** Uses the published Mantel-Haenszel observed-minus-
  expected contingency test summed across event times in Java.
* **Settings:** `m14.logrank.alpha` (default 0.05, limits 0.005 to 0.15),
  `m14.logrank.min_events_total` (default 12, limits 6 to 100).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Classic
  nonparametric survival-curve comparison test for challenger promotion.
* **Tests:** two identical hazard cohorts yield non-significant log-rank
  statistic; a cohort with 2x faster graduation yields p < `m14.logrank.alpha`.
* **Verified:** 2026-12-03.

### M14.7 Prentice early-weighted censored rank test

* **Origin:** paper-inspired (Prentice 1978).
* **What it does:** Applies survivor-function early-time weighting to censored
  two-sample rank tests so fast initial indexing and first-4-week ranking gains
  are weighted appropriately without waiting for late-tail censoring noise.
* **Sources:** R. L. Prentice, *Linear rank tests with right censored data*,
  Biometrika 65(1), 1978, pages 167 to 179, DOI 10.1093/biomet/65.1.167.
* **Clean-room note:** Uses the published generalized Wilcoxon/Prentice rank-
  score weighting over right-censored samples in Java.
* **Settings:** `m14.prentice.weight_rho` (default 1.0, limits 0.0 to 2.0),
  `m14.prentice.alpha` (default 0.05, limits 0.005 to 0.15).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Complements
  M14.6 when treatment effects appear strongest early after link placement.
* **Tests:** detects early-horizon hazard separation more powerfully than
  unweighted log-rank while preserving nominal Type-I error under null.
* **Verified:** 2026-12-03.

### M14.8 Marginal recurrent-event failure model

* **Origin:** paper-inspired (Wei, Lin & Weissfeld 1989).
* **What it does:** Models recurring page-level events (repeated rank drops,
  broken-link repairs, or recurring support rounds on the same thread) using
  cluster-robust sandwich variance so multiple events on one thread never
  masquerade as independent observations.
* **Sources:** L. J. Wei, D. Y. Lin, and L. Weissfeld, *Regression Analysis of
  Multivariate Incomplete Failure Time Data by Modeling Marginal Distributions*,
  Journal of the American Statistical Association 84(408), 1989, pages 1065 to
  1073, DOI 10.1080/01621459.1989.10478873.
* **Clean-room note:** Uses the published WLW marginal proportional-hazards
  score equations with robust sandwich covariance in Java during `Heavy-JVM`.
* **Settings:** `m14.wlw.max_events_per_page` (default 5, limits 2 to 20),
  `m14.wlw.min_clusters` (default 20, limits 10 to 200).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Properly
  accounts for repeat lifecycle events on long-lived hub threads.
* **Tests:** sandwich standard errors expand appropriately under positively
  correlated within-thread recurrent events compared to naive unclustered SEs.
* **Verified:** 2026-12-03.

### M14.9 Random survival forest nonlinear hazard

* **Origin:** paper-inspired (Ishwaran et al. 2008).
* **What it does:** Grows a seeded ensemble of survival trees split by log-rank
  separation during `Heavy-JVM` to forecast nonlinear page survival curves when
  interaction effects (such as section x age x link density) violate linear
  proportional-hazards assumptions.
* **Sources:** Hemant Ishwaran, Udaya B. Kogalur, Eugene H. Blackstone, and
  Michael S. Lauer, *Random survival forests*, The Annals of Applied Statistics
  2(3), 2008, pages 841 to 860, DOI 10.1214/08-AOAS169.
* **Clean-room note:** Uses the published log-rank splitting rule and ensemble
  Nelson-Aalen terminal-node cumulative hazard averaging in Java.
* **Settings:** `m14.rsf.num_trees` (default 100, limits 30 to 300),
  `m14.rsf.min_node_events` (default 5, limits 3 to 20).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Captures
  complex nonlinear decay interactions across forum archetypes.
* **Tests:** achieves higher Harrell concordance index (C-index) than linear
  Cox on synthetic XOR-interaction survival data with fixed-seed determinism.
* **Verified:** 2026-12-03.

### M14.10 Martingale-residual hazard fit diagnostic

* **Origin:** paper-inspired (Aalen 1978).
* **What it does:** Computes counting-process martingale residuals (observed
  event indicator minus predicted cumulative hazard) to audit M14.2/M14.4
  calibration and flag forum sections whose true decay breaks proportional-
  hazards assumptions.
* **Sources:** Odd Aalen, *Nonparametric Inference for a Family of Counting
  Processes*, The Annals of Statistics 6(4), 1978, pages 701 to 726, DOI
  10.1214/aos/1176344247.
* **Clean-room note:** Uses the published counting-process martingale residual
  decomposition computed cleanly in Java over stored M14 survival predictions.
* **Settings:** `m14.mart.max_abs_mean_resid` (default 0.15, limits 0.05 to
  0.40), `m14.mart.min_audit_pages` (default 30, limits 10 to 200).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Self-
  monitors whether survival decay models remain well-calibrated over time.
* **Tests:** well-calibrated hazard predictions yield near-zero mean martingale
  residual; systematically underestimated decay triggers audit flag.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m14.<number>` (for example
  `methods.m14.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` fit runtime (p50 and
  p95), Harrell C-index summaries, median category half-life estimates, and
  memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
