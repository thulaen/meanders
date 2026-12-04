# Family M9: conformal calibration (meta-algorithm, M2 Evidence layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M2 Evidence (gates M3 Search and M4 Allocation; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family equips Meanders with distribution-free,
finite-sample uncertainty quantification. Instead of trusting uncalibrated
point predictions from rerankers, lift models, or opportunity forecasters, M9
wraps them in conformal prediction intervals and risk-controlling prediction
sets that remain valid under heavy-tailed forum traffic, covariate shift, and
non-exchangeable time-series drift.

All ten methods are paper-inspired from primary peer-reviewed conformal
inference literature and implemented clean-room in Java (Apache Commons
Statistics and Numbers for distributions/tests; Hipparchus strictly for
matrices/solvers per ADR-0036, Gap 237 / ADR-0097).
Under the two-speed execution architecture (ADR-0091, Part 34), calibration
quantiles, covariate-shift likelihood ratios, and rolling coverage trackers
recompute during `Heavy-JVM` and persist lookup thresholds in PostgreSQL and
Caffeine for instant daytime confidence gating.

## Weight balance (ADR-0017, ADR-0091)

Every method in M9 has a proposed starting weight, floor, ceiling, and share
cap inside the M9 calibration ensemble. Starting weights sum to 1.00 across all
ten methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10). M1
guardrails can always veto or reverse M9 outputs.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M9.1 | Split-conformal prediction intervals | Paper-inspired (Lei et al. 2018) | 0.12 | 0.04 | 0.22 | 0.26 |
| M9.2 | Conformalized quantile regression (CQR) | Paper-inspired (Romano et al. 2019) | 0.12 | 0.04 | 0.22 | 0.26 |
| M9.3 | Covariate-shift weighted conformal guard | Paper-inspired (Tibshirani et al. 2019) | 0.11 | 0.04 | 0.20 | 0.24 |
| M9.4 | Adaptive online conformal tracking (ACI) | Paper-inspired (Gibbs & Candes 2021) | 0.11 | 0.04 | 0.20 | 0.24 |
| M9.5 | Regularized adaptive prediction sets (RAPS) | Paper-inspired (Angelopoulos et al. 2021) | 0.10 | 0.03 | 0.18 | 0.22 |
| M9.6 | Jackknife+ small-sample predictive band | Paper-inspired (Barber et al. 2021) | 0.10 | 0.03 | 0.18 | 0.22 |
| M9.7 | Distribution-free risk-controlling sets | Paper-inspired (Bates et al. 2021) | 0.09 | 0.03 | 0.17 | 0.21 |
| M9.8 | Non-exchangeable decay-weighted conformal | Paper-inspired (Barber et al. 2023) | 0.09 | 0.03 | 0.17 | 0.21 |
| M9.9 | Least-ambiguous class-conditional sets | Paper-inspired (Sadinle et al. 2019) | 0.08 | 0.03 | 0.16 | 0.20 |
| M9.10 | Nonconformity p-value calibration audit | Paper-inspired (Shafer & Vovk 2008) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M9.1 Split-conformal prediction intervals

* **Origin:** paper-inspired (Lei et al. 2018).
* **What it does:** Reserves a held-out calibration slice of recent link and
  traffic predictions, computes finite-sample adjusted residual quantiles, and
  guarantees distribution-free coverage $(1 - \alpha)$ on expected click and
  accept-rate forecasts without Gaussian assumptions.
* **Sources:** Jing Lei, Max G'Sell, Alessandro Rinaldo, Ryan J. Tibshirani,
  and Larry Wasserman, *Distribution-Free Predictive Inference for Regression*,
  Journal of the American Statistical Association 113(523), 2018, pages 1094 to
  1111, DOI 10.1080/01621459.2017.1307116.
* **Clean-room note:** Uses the published split-conformal finite-sample
  quantile adjustment, written independently in Java over held-out post-level
  calibration sets.
* **Settings:** `m9.split.alpha` (default 0.10, limits 0.01 to 0.30),
  `m9.split.min_calib_size` (default 50, limits 20 to 500).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Fast,
  assumption-free foundation for calibrated autopilot intervals.
* **Tests:** empirical coverage on exchangeable skewed synthetic data meets or
  exceeds `1 - m9.split.alpha` within finite-sample tolerance.
* **Verified:** 2026-12-03.

### M9.2 Conformalized quantile regression (CQR)

* **Origin:** paper-inspired (Romano, Patterson & Candes 2019).
* **What it does:** Combines local quantile predictors (upper and lower click
  bounds per traffic tier) with conformal residual correction so high-variance
  viral threads get appropriately wider intervals while calm evergreen guides
  keep tight, sharp intervals.
* **Sources:** Yaniv Romano, Evan Patterson, and Emmanuel J. Candes,
  *Conformalized Quantile Regression*, Advances in Neural Information
  Processing Systems 32 (NeurIPS 2019), pages 3543 to 3553 (arXiv:1905.03222).
* **Clean-room note:** Uses the published signed quantile-conformity score,
  implemented independently in Java over Tribuo/XGBoost4J quantile models.
* **Settings:** `m9.cqr.alpha` (default 0.10, limits 0.01 to 0.30),
  `m9.cqr.min_width_floor` (default 0.01, limits 0.001 to 0.10).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Handles
  heteroscedastic forum traffic where high-impression pages vary far more than
  quiet pages.
* **Tests:** produces strictly narrower intervals on low-noise strata and wider
  intervals on high-noise strata while preserving overall marginal coverage.
* **Verified:** 2026-12-03.

### M9.3 Covariate-shift weighted conformal guard

* **Origin:** paper-inspired (Tibshirani et al. 2019).
* **What it does:** Reweights calibration residuals by density ratios between
  newly targeted forum sections and historical calibration pages so prediction
  intervals stay valid when Meanders expands into a different section.
* **Sources:** Ryan J. Tibshirani, Rina Foygel Barber, Emmanuel J. Candes, and
  Aaditya Ramdas, *Conformal Prediction Under Covariate Shift*, Advances in
  Neural Information Processing Systems 32 (NeurIPS 2019), pages 2530 to 2540,
  DOI 10.48550/arXiv.1904.06019.
* **Clean-room note:** Uses the published likelihood-ratio weighted quantile
  formula, implemented independently in Java using bounded probabilistic
  classifier density ratios.
* **Settings:** `m9.shift.max_weight_ratio` (default 10.0, limits 2.0 to
  50.0), `m9.shift.alpha` (default 0.10, limits 0.01 to 0.30).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Prevents
  overconfident decisions when moving into newly active categories.
* **Tests:** under synthetic covariate shift, weighted conformal maintains
  target coverage where unweighted split conformal under-covers.
* **Verified:** 2026-12-03.

### M9.4 Adaptive online conformal tracking (ACI)

* **Origin:** paper-inspired (Gibbs & Candes 2021).
* **What it does:** Continuously adjusts the effective miscoverage target
  $\alpha_t$ week by week based on realized misses so long-run coverage stays
  locked onto target even when search-engine behavior drifts gradually over
  seasons.
* **Sources:** Isaac Gibbs and Emmanuel J. Candes, *Adaptive Conformal
  Inference Under Distribution Shift*, Advances in Neural Information
  Processing Systems 34 (NeurIPS 2021), pages 1660 to 1672, DOI
  10.48550/arXiv.2106.00170.
* **Clean-room note:** Uses the published online step-size update on $\alpha_t$
  clamped inside `[0, 1]`, written independently in Java over weekly outcome
  feedback streams.
* **Settings:** `m9.aci.step_gamma` (default 0.02, limits 0.005 to 0.10),
  `m9.aci.target_alpha` (default 0.10, limits 0.01 to 0.30).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Keeps
  long-run calibration self-healing across months of drifting forum traffic.
* **Tests:** after an injected sudden variance jump, $\alpha_t$ tightens to
  restore empirical coverage toward `1 - m9.aci.target_alpha`.
* **Verified:** 2026-12-03.

### M9.5 Regularized adaptive prediction sets (RAPS)

* **Origin:** paper-inspired (Angelopoulos et al. 2021).
* **What it does:** Produces compact, calibrated multi-class prediction sets
  for C5 query intent and C4 topic classification by penalizing tail label
  inclusion so ambiguous queries carry explicit uncertainty sets instead of
  forced single-class guesses.
* **Sources:** Anastasios Nikolas Angelopoulos, Stephen Bates, Jitendra Malik,
  and Michael I. Jordan, *Uncertainty Sets for Image Classifiers using
  Conformal Prediction*, ICLR 2021, DOI 10.48550/arXiv.2009.14193.
* **Clean-room note:** Uses the published rank-regularized cumulative softmax
  nonconformity score, applied cleanly in Java to C5/C4 text classifiers.
* **Settings:** `m9.raps.k_reg` (default 2, limits 1 to 6),
  `m9.raps.lambda_penalty` (default 0.10, limits 0.01 to 0.50).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Produces
  crisp, honest ambiguity sets on mixed-intent forum queries.
* **Tests:** clear single-intent queries return size-1 sets while ambiguous
  queries return size-2 sets meeting target coverage.
* **Verified:** 2026-12-03.

### M9.6 Jackknife+ small-sample predictive band

* **Origin:** paper-inspired (Barber et al. 2021).
* **What it does:** Uses leave-one-out / K-fold CV+ residual intervals when
  labeled owner-decision counts are still modest, avoiding wasting a large
  calibration split while guaranteeing worst-case $(1 - 2\alpha)$ coverage.
* **Sources:** Rina Foygel Barber, Emmanuel J. Candes, Aaditya Ramdas, and
  Ryan J. Tibshirani, *Predictive inference with the jackknife+*, The Annals of
  Statistics 49(1), 2021, pages 486 to 507, DOI 10.1214/20-AOS1965.
* **Clean-room note:** Uses the published CV+ leave-fold-out predictive bound
  construction, implemented independently in Java during `Heavy-JVM`.
* **Settings:** `m9.jplus.cv_folds` (default 10, limits 5 to 20),
  `m9.jplus.alpha` (default 0.10, limits 0.02 to 0.25).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Maximizes
  data efficiency early in a new forum section's lifecycle.
* **Tests:** on 60-sample skewed regression data, CV+ achieves tighter bands
  than split conformal while maintaining guaranteed coverage.
* **Verified:** 2026-12-03.

### M9.7 Distribution-free risk-controlling sets

* **Origin:** paper-inspired (Bates et al. 2021).
* **What it does:** Calibrates suggestion acceptance and policy-triage
  thresholds directly on monotonic bounded loss metrics (such as false-positive
  rejection rate) with finite-sample high-probability risk control.
* **Sources:** Stephen Bates, Anastasios Angelopoulos, Lihua Lei, Jitendra
  Malik, and Michael I. Jordan, *Distribution-Free, Risk-Controlling Prediction
  Sets*, Journal of the ACM 68(6), 2021, article 43, pages 1 to 34, DOI
  10.1145/3478535.
* **Clean-room note:** Uses the published Hoeffding/Bentkus upper confidence
  bound calibration over monotone threshold families, written independently in
  Java.
* **Settings:** `m9.rcps.risk_alpha` (default 0.05, limits 0.01 to 0.20),
  `m9.rcps.confidence_delta` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Controls
  false-positive bad-link risk directly rather than proxy accuracy alone.
* **Tests:** calibrated threshold holds out-of-sample false-positive loss below
  `m9.rcps.risk_alpha` at confidence `1 - m9.rcps.confidence_delta`.
* **Verified:** 2026-12-03.

### M9.8 Non-exchangeable decay-weighted conformal

* **Origin:** paper-inspired (Barber et al. 2023).
* **What it does:** Applies exponentially decaying temporal weights to past
  calibration residuals so recent forum behavior dominates confidence bounds
  while bounding the exact coverage-gap penalty under gradual distribution
  drift.
* **Sources:** Rina Foygel Barber, Emmanuel J. Candes, Aaditya Ramdas, and
  Ryan J. Tibshirani, *Conformal prediction beyond exchangeability*, The Annals
  of Statistics 51(2), 2023, pages 816 to 845, DOI 10.1214/23-AOS2276.
* **Clean-room note:** Uses the published fixed-weight non-exchangeable
  conformal quantile formula, implemented independently in Java over time-
  ordered residual logs.
* **Settings:** `m9.nex.decay_rho` (default 0.96, limits 0.85 to 0.995),
  `m9.nex.alpha` (default 0.10, limits 0.01 to 0.30).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Keeps
  conformal bands realistic on chronologically ordered SEO time series.
* **Tests:** recent residuals receive higher quantile weight than year-old
  residuals and adapt promptly after a synthetic variance shift.
* **Verified:** 2026-12-03.

### M9.9 Least-ambiguous class-conditional sets

* **Origin:** paper-inspired (Sadinle, Lei & Wasserman 2019).
* **What it does:** Enforces separate per-class coverage guarantees across rare
  and common categories (for example, rare YMYL safety topics vs. common
  general chat) so minority high-stakes classes never suffer silent
  undercoverage hidden by high overall accuracy.
* **Sources:** Mauricio Sadinle, Jing Lei, and Larry Wasserman, *Least
  Ambiguous Set-Valued Classifiers with Bounded Error Levels*, Journal of the
  American Statistical Association 114(525), 2019, pages 223 to 234, DOI
  10.1080/01621459.2017.1395341.
* **Clean-room note:** Uses the published Mondrian / class-conditional
  threshold calibration rule, written independently in Java over C5/C17 class
  slices.
* **Settings:** `m9.mondrian.min_class_calib` (default 20, limits 10 to 200),
  `m9.mondrian.class_alpha` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Protects
  rare high-risk topics from being swamped by majority forum categories.
* **Tests:** minority class achieves target coverage independently of majority
  class size.
* **Verified:** 2026-12-03.

### M9.10 Nonconformity p-value calibration audit

* **Origin:** paper-inspired (Shafer & Vovk 2008).
* **What it does:** Monitors the empirical uniformity of conformal p-values
  across incoming scoring batches (Kolmogorov-Smirnov uniformity check) and
  triggers recalibration whenever realized coverage drifts away from nominal
  levels.
* **Sources:** Glenn Shafer and Vladimir Vovk, *A Tutorial on Conformal
  Prediction*, Journal of Machine Learning Research 9(12), 2008, pages 371 to
  421 (arXiv:0706.3188).
* **Clean-room note:** Uses the published conformal p-value validity diagnostic
  implemented independently in Java with Apache Commons Statistics KS tests
  (ADR-0036).
* **Settings:** `m9.audit.window_size` (default 200, limits 50 to 2000),
  `m9.audit.ks_alpha` (default 0.01, limits 0.001 to 0.10).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Self-
  monitors whether every conformal calibrator remains trustworthy in production.
* **Tests:** uniform conformal p-values pass audit; systematically biased
  overconfident predictions trigger the recalibration alarm.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m9.<number>` (for example
  `methods.m9.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, calibration runtime (p50 and p95),
  empirical vs. nominal coverage gap, average interval width, recalibration
  triggers, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
