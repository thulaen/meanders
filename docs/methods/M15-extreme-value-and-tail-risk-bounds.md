# Family M15: extreme-value and tail-risk bounds (meta-algorithm, M2 Evidence layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M2 Evidence (gates M3 Search and M4 Allocation; feeds worst-case tail alarms into M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family guards Meanders against rare,
catastrophic tail events rather than average-case noise: worst-case topic-
cluster traffic drawdowns, heavy-tailed latency spikes, sudden mass rejection
waves, and finite-sample concentration failures. Using Fisher-Tippett-Gnedenko
block maxima, Pickands-Balkema-de Haan peaks-over-threshold Generalized Pareto
models, Conditional Value-at-Risk (CVaR), Hill tail-index estimation, and
Hoeffding/McDiarmid concentration bounds, it feeds quantitative tail-risk
signals to M2 gates and M1.3 rollback guards.

All ten methods are paper-inspired from foundational peer-reviewed extreme-
value theory, risk-management, and concentration-inequality literature and
implemented clean-room in Java (Apache Commons Statistics and Numbers for
distributions/tests; Hipparchus strictly for optimization/solvers per ADR-0036,
Gap 237 / ADR-0097). Under the two-speed
execution architecture (ADR-0091, Part 34), GEV/GPD maximum-likelihood fits
and CVaR drawdown profiles compute during `Heavy-JVM` and expose fast lookup
bounds for daytime promotion checks.

## Weight balance (ADR-0017, ADR-0091)

Every method in M15 has a proposed starting weight, floor, ceiling, and share
cap inside the M15 tail-risk ensemble. Starting weights sum to 1.00 across all
ten methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10). M1
guardrails always retain absolute veto authority over M15 signals.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M15.1 | Conditional Value-at-Risk (CVaR) drawdown | Paper-inspired (Rockafellar & Uryasev 2000) | 0.12 | 0.04 | 0.22 | 0.26 |
| M15.2 | Peaks-over-threshold GPD tail model | Paper-inspired (Pickands 1975) | 0.12 | 0.04 | 0.22 | 0.26 |
| M15.3 | Exceedance-threshold selection diagnostic | Paper-inspired (Balkema & de Haan 1974) | 0.11 | 0.04 | 0.20 | 0.24 |
| M15.4 | Generalized Extreme Value block maxima | Paper-inspired (Fisher & Tippett 1928) | 0.11 | 0.04 | 0.20 | 0.24 |
| M15.5 | Hill heavy-tail power-law index | Paper-inspired (Hill 1975) | 0.10 | 0.03 | 0.18 | 0.22 |
| M15.6 | Hoeffding bounded-sum concentration guard | Paper-inspired (Hoeffding 1963) | 0.10 | 0.03 | 0.18 | 0.22 |
| M15.7 | Covariate-aware threshold exceedance fit | Paper-inspired (Davison & Smith 1990) | 0.09 | 0.03 | 0.17 | 0.21 |
| M15.8 | Return-level profile-likelihood bound | Paper-inspired (Coles 2001) | 0.09 | 0.03 | 0.17 | 0.21 |
| M15.9 | Max-domain tail-type classification | Paper-inspired (Gnedenko 1943) | 0.08 | 0.03 | 0.16 | 0.20 |
| M15.10 | McDiarmid bounded-difference stability | Paper-inspired (McDiarmid 1989) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M15.1 Conditional Value-at-Risk (CVaR) drawdown

* **Origin:** paper-inspired (Rockafellar & Uryasev 2000).
* **What it does:** Evaluates the expected shortfall (mean loss inside the
  worst $\alpha$ tail of topic clusters or held-out pages) for every candidate
  configuration so a challenger that gains +2% average clicks by crashing one
  pillar cluster by -40% is blocked cleanly.
* **Sources:** R. Tyrrell Rockafellar and Stanislav Uryasev, *Optimization of
  Conditional Value-at-Risk*, Journal of Risk 2(3), 2000, pages 21 to 41, DOI
  10.21314/JOR.2000.038.
* **Clean-room note:** Uses the published convex tail-expectation formulation
  computed cleanly in Java over per-cluster held-out lift distributions.
* **Settings:** `m15.cvar.tail_alpha` (default 0.05, limits 0.01 to 0.20),
  `m15.cvar.max_drawdown_cap` (default 0.10, limits 0.02 to 0.30).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Primary
  coherent tail-risk safeguard protecting individual topic clusters from silent
  regressions.
* **Tests:** a candidate hurting the worst 5% of clusters by -25% breaches
  `m15.cvar.max_drawdown_cap` even when the global mean is positive.
* **Verified:** 2026-12-03.

### M15.2 Peaks-over-threshold GPD tail model

* **Origin:** paper-inspired (Pickands 1975).
* **What it does:** Fits a Generalized Pareto Distribution (GPD) to exceedances
  above a high threshold on daily error rates, ranking drops, and query latency
  to estimate rare 1-in-100-day tail risks accurately from limited history.
* **Sources:** James Pickands III, *Statistical Inference Using Extreme Order
  Statistics*, The Annals of Statistics 3(1), 1975, pages 119 to 131, DOI
  10.1214/aos/1176343003.
* **Clean-room note:** Uses the published GPD shape/scale tail exceedance fit
  via probability-weighted moments and MLE in Java.
* **Settings:** `m15.gpd.threshold_quantile` (default 0.90, limits 0.80 to
  0.98), `m15.gpd.min_exceedances` (default 25, limits 10 to 200).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Accurate
  parametric extrapolation into rare severe operational and SEO tails.
* **Tests:** recovers positive shape parameter $\xi > 0$ on synthetic heavy-
  tailed Pareto exceedances and near-zero $\xi$ on exponential tails.
* **Verified:** 2026-12-03.

### M15.3 Exceedance-threshold selection diagnostic

* **Origin:** paper-inspired (Balkema & de Haan 1974).
* **What it does:** Evaluates mean-residual-life linearity across candidate
  thresholds to automatically pick the lowest valid threshold where the GPD
  asymptotic tail regime begins, balancing bias against variance.
* **Sources:** A. A. Balkema and L. de Haan, *Residual Life Time at Great
  Age*, The Annals of Probability 2(5), 1974, pages 792 to 804, DOI
  10.1214/aop/1176996548.
* **Clean-room note:** Uses the published mean-excess linearity stability check
  implemented independently in Java over sorted loss samples.
* **Settings:** `m15.mrl.grid_points` (default 15, limits 5 to 40),
  `m15.mrl.linearity_r2_min` (default 0.85, limits 0.60 to 0.98).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Keeps
  peaks-over-threshold models automated without manual threshold eyeballing.
* **Tests:** selects a stable threshold inside the true Pareto tail of a
  Gaussian-bulk plus Pareto-tail mixture.
* **Verified:** 2026-12-03.

### M15.4 Generalized Extreme Value block maxima

* **Origin:** paper-inspired (Fisher & Tippett 1928).
* **What it does:** Fits Generalized Extreme Value (GEV) distributions to
  weekly maximum latency, peak memory spikes, and worst daily cluster drops so
  capacity and rollback triggers account for true worst-block behavior.
* **Sources:** R. A. Fisher and L. H. C. Tippett, *Limiting forms of the
  frequency distribution of the largest or smallest member of a sample*,
  Mathematical Proceedings of the Cambridge Philosophical Society 24(2), 1928,
  pages 180 to 190, DOI 10.1017/S0305004100015681.
* **Clean-room note:** Uses the published unified three-parameter GEV block-
  maxima likelihood fit written independently in Java during `Heavy-JVM`.
* **Settings:** `m15.gev.block_days` (default 7, limits 1 to 30),
  `m15.gev.min_blocks` (default 20, limits 10 to 104).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Models
  worst-case periodic peaks independently of short-term cluster correlation.
* **Tests:** recovers Gumbel-like shape $\xi \approx 0$ on exponential block
  maxima and Frechet $\xi > 0$ on Cauchy/Pareto block maxima.
* **Verified:** 2026-12-03.

### M15.5 Hill heavy-tail power-law index

* **Origin:** paper-inspired (Hill 1975).
* **What it does:** Estimates the power-law tail exponent $\alpha$ of forum
  impression and click distributions from the top-$k$ order statistics so M2
  knows when variance is mathematically infinite and switches priority toward
  rank/median estimators (M10).
* **Sources:** Bruce M. Hill, *A Simple General Approach to Inference About the
  Tail of a Distribution*, The Annals of Statistics 3(5), 1975, pages 1163 to
  1174, DOI 10.1214/aos/1176343247.
* **Clean-room note:** Uses the published log-spacing Hill tail-index estimator
  with stability plateau averaging in Java; returns `"not run"` during Day
  1–60 cold start when positive tail samples are `< 10` or the log-ratio
  denominator is zero (zero `NaN`/0-div, Gap 260 / ADR-0097).
* **Settings:** `m15.hill.top_k_fraction` (default 0.05, limits 0.01 to 0.20),
  `m15.hill.heavy_tail_alpha_cap` (default 2.5, limits 1.5 to 4.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Detects
  infinite-variance Zipfian forum traffic before Gaussian tests fail silently.
* **Tests:** estimates $\alpha \approx 1.5$ within tolerance on synthetic
  Pareto(1.5) impressions and flags heavy-tail regime below cap.
* **Verified:** 2026-12-03.

### M15.6 Hoeffding bounded-sum concentration guard

* **Origin:** paper-inspired (Hoeffding 1963).
* **What it does:** Supplies exact, distribution-free finite-sample upper and
  lower confidence bounds on bounded metrics (accept rate, binary click rate,
  policy pass rate in `[0, 1]`) when sample counts are too small to trust
  asymptotic normal approximations.
* **Sources:** Wassily Hoeffding, *Probability Inequalities for Sums of Bounded
  Random Variables*, Journal of the American Statistical Association 58(301),
  1963, pages 13 to 30, DOI 10.1080/01621459.1963.10500830.
* **Clean-room note:** Uses the published exponential bounded-variable tail
  inequality computed directly in Java.
* **Settings:** `m15.hoeffding.delta` (default 0.05, limits 0.001 to 0.20),
  `m15.hoeffding.range_cap` (default 1.0, limits 0.1 to 10.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Rock-solid
  finite-sample guard with zero distributional assumptions.
* **Tests:** bound half-width shrinks as $O(1/\sqrt{n})$ and covers the true
  Bernoulli mean strictly above `1 - m15.hoeffding.delta` across simulations.
* **Verified:** 2026-12-03.

### M15.7 Covariate-aware threshold exceedance fit

* **Origin:** paper-inspired (Davison & Smith 1990).
* **What it does:** Allows GPD tail scale and exceedance rates to vary with
  seasonal covariates and Google-update flags (M1.4) so tail alarms tighten
  during calm weeks without firing false positives during predictable seasonal
  peaks.
* **Sources:** A. C. Davison and R. L. Smith, *Models for Exceedances over High
  Thresholds*, Journal of the Royal Statistical Society: Series B 52(3), 1990,
  pages 393 to 442, DOI 10.1111/j.2517-6161.1990.tb01796.x.
* **Clean-room note:** Uses the published non-homogeneous Poisson-GPD log-
  linear scale regression implemented independently in Java during `Heavy-JVM`.
* **Settings:** `m15.potreg.max_covariates` (default 6, limits 1 to 15),
  `m15.potreg.l2_penalty` (default 0.10, limits 0.01 to 2.00).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Adapts
  extreme-event thresholds smoothly across seasonal traffic regimes.
* **Tests:** log-scale covariate accurately separates high-season vs. low-season
  tail dispersion in synthetic exceedance data.
* **Verified:** 2026-12-03.

### M15.8 Return-level profile-likelihood bound

* **Origin:** paper-inspired (Coles 2001).
* **What it does:** Computes asymmetric profile-likelihood upper confidence
  bounds on 90-day and 365-day worst-case return levels (such as peak queue
  backlog or worst cluster drawdown) so risk budgets reflect upper tail
  uncertainty rather than symmetric Wald intervals.
* **Sources:** Stuart Coles, *An Introduction to Statistical Modeling of
  Extreme Values*, Springer Series in Statistics, 2001, DOI
  10.1007/978-1-4471-3675-0.
* **Clean-room note:** Uses the published profile log-likelihood deviance bound
  over return-level reparameterizations written independently in Java.
* **Settings:** `m15.return.horizon_periods` (default 52, limits 12 to 260),
  `m15.return.conf_level` (default 0.95, limits 0.80 to 0.99).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Prevents
  underestimating asymmetric worst-case tail uncertainty.
* **Tests:** upper profile-likelihood return-level bound is strictly wider than
  lower bound on right-skewed GPD samples.
* **Verified:** 2026-12-03.

### M15.9 Max-domain tail-type classification

* **Origin:** paper-inspired (Gnedenko 1943).
* **What it does:** Classifies each monitored KPI (CTR, latency, clicks,
  rejection burst) into its extreme-value domain of attraction (bounded
  Weibull, light-tailed Gumbel, or heavy-tailed Frechet) so downstream M1/M2
  thresholds choose appropriate tail multipliers automatically.
* **Sources:** B. Gnedenko, *Sur La Distribution Limite Du Terme Maximum D'Une
  Serie Aleatoire*, Annals of Mathematics 44(3), 1943, pages 423 to 453, DOI
  10.2307/1968974.
* **Clean-room note:** Uses the published three-domain tail sign criterion
  evaluated via profile-likelihood shape confidence intervals in Java.
* **Settings:** `m15.domain.zero_margin` (default 0.05, limits 0.01 to 0.20),
  `m15.domain.min_samples` (default 50, limits 20 to 500).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Routes
  bounded rates vs. power-law click counts to the right risk scale.
* **Tests:** classifies Uniform[0,1] as bounded Weibull, Exponential as Gumbel,
  and Pareto(2) as heavy-tailed Frechet.
* **Verified:** 2026-12-03.

### M15.10 McDiarmid bounded-difference stability

* **Origin:** paper-inspired (McDiarmid 1989).
* **What it does:** Bounds the worst-case perturbation sensitivity of nonlinear
  aggregate ranking metrics (like nDCG@10 and cluster equity) when any single
  page or thread is removed or edited, certifying algorithmic stability before
  a challenger promotes.
* **Sources:** Colin McDiarmid, *On the method of bounded differences*, Surveys
  in Combinatorics 1989, London Mathematical Society Lecture Note Series 141,
  Cambridge University Press, pages 148 to 188, DOI
  10.1017/CBO9781107359949.008.
* **Clean-room note:** Uses the published bounded-differences concentration
  inequality applied to empirically audited leave-one-page-out sensitivities in
  Java.
* **Settings:** `m15.mcdiarmid.delta` (default 0.05, limits 0.005 to 0.20),
  `m15.mcdiarmid.max_single_page_share` (default 0.10, limits 0.02 to 0.30).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Stops any
  single mega-thread from destabilizing whole-site evaluation metrics.
* **Tests:** a metric dominated 50% by one mega-thread breaches
  `m15.mcdiarmid.max_single_page_share` and triggers a stability warning.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m15.<number>` (for example
  `methods.m15.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` runtime (p50 and p95),
  CVaR drawdown gauges, GPD exceedance counts, Hill heavy-tail flags, and
  memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
