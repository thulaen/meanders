# Family M10: robust and nonparametric stats (meta-algorithm, M2 Evidence layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M2 Evidence (gates M3 Search and M4 Allocation; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family protects Meanders' evidence gate from
heavy-tailed viral spikes, bot bursts, skewed click distributions, and
non-Gaussian forum metrics. Using Huber and Tukey redescending M-estimators,
rank-based two-sample and paired tests, Hodges-Lehmann location shifts,
Theil-Sen robust slopes, least-median-of-squares regression, bootstrap
resampling, Kendall rank concordance, and Benjamini-Hochberg false-discovery
control, it keeps lift and quality verdicts steady even when 10% of threads
behave wildly.

All ten methods are paper-inspired from foundational peer-reviewed robust and
nonparametric statistics literature and implemented clean-room in Java (Apache
Commons Statistics and Numbers for distributions and rank/nonparametric tests;
Hipparchus strictly for matrices/solvers per ADR-0036, Gap 237 / ADR-0097).
Under the two-speed execution architecture (ADR-0091,
Part 34), iterative M-estimators, LMS subsampling, and 10k-resample bootstraps
run during `Heavy-JVM` and store robust test summaries in PostgreSQL.

## Weight balance (ADR-0017, ADR-0091)

Every method in M10 has a proposed starting weight, floor, ceiling, and share
cap inside the M10 robust-evidence ensemble. Starting weights sum to 1.00
across all ten methods; no method can be set to zero or switched off by an
agent or meta-algorithm (only the owner may disable a method for safety via
M1.10). M1 guardrails can always veto or reverse M10 outputs.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M10.1 | Huber M-estimator robust lift location | Paper-inspired (Huber 1964) | 0.12 | 0.04 | 0.22 | 0.26 |
| M10.2 | Tukey biweight redescending outlier filter | Paper-inspired (Beaton & Tukey 1974) | 0.12 | 0.04 | 0.22 | 0.26 |
| M10.3 | Paired Wilcoxon signed-rank lift test | Paper-inspired (Wilcoxon 1945) | 0.11 | 0.04 | 0.20 | 0.24 |
| M10.4 | Mann-Whitney stochastic-dominance test | Paper-inspired (Mann & Whitney 1947) | 0.11 | 0.04 | 0.20 | 0.24 |
| M10.5 | Nonparametric bootstrap confidence band | Paper-inspired (Efron 1979) | 0.10 | 0.03 | 0.18 | 0.22 |
| M10.6 | Benjamini-Hochberg multi-test FDR guard | Paper-inspired (Benjamini & Hochberg 1995) | 0.10 | 0.03 | 0.18 | 0.22 |
| M10.7 | Kendall rank-order stability check | Paper-inspired (Kendall 1938) | 0.09 | 0.03 | 0.17 | 0.21 |
| M10.8 | Hodges-Lehmann pseudomedian effect size | Paper-inspired (Hodges & Lehmann 1963) | 0.09 | 0.03 | 0.17 | 0.21 |
| M10.9 | Theil-Sen median-slope trend estimator | Paper-inspired (Theil 1950; Sen 1968) | 0.08 | 0.03 | 0.16 | 0.20 |
| M10.10 | Least-median-of-squares high-breakdown fit | Paper-inspired (Rousseeuw 1984) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M10.1 Huber M-estimator robust lift location

* **Origin:** paper-inspired (Huber 1964).
* **What it does:** Estimates average per-page click and engagement lift with a
  quadratic loss near zero and linear loss in the tails so a single viral
  thread cannot hijack the mean lift estimate for an entire tuning cycle.
* **Sources:** Peter J. Huber, *Robust Estimation of a Location Parameter*, The
  Annals of Mathematical Statistics 35(1), 1964, pages 73 to 101, DOI
  10.1214/aoms/1177703732.
* **Clean-room note:** Uses the published iteratively reweighted Huber
  psi-function with MAD scale estimation, written independently in Java.
* **Settings:** `m10.huber.delta_k` (default 1.345, limits 0.80 to 2.50),
  `m10.huber.max_iters` (default 50, limits 10 to 200).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. High-
  efficiency robust baseline for noisy forum metric means.
* **Tests:** injecting a 100x outlier on 1 of 50 pages shifts the Huber
  estimate minimally compared to the sample arithmetic mean.
* **Verified:** 2026-12-03.

### M10.2 Tukey biweight redescending outlier filter

* **Origin:** paper-inspired (Beaton & Tukey 1974).
* **What it does:** Assigns smooth decreasing weights that reach exactly zero
  beyond a tuning cutoff (Tukey's bisquare) so extreme bot spikes or
  accidental moderator bulk edits are completely zeroed out of evidence
  summaries.
* **Sources:** Albert E. Beaton and John W. Tukey, *The Fitting of Power
  Series, Meaning Polynomials, Illustrated on Band-Spectroscopic Data*,
  Technometrics 16(2), 1974, pages 147 to 185, DOI
  10.1080/00401706.1974.10489171.
* **Clean-room note:** Uses the published redescending bisquare weight
  function scaled by MAD, implemented independently in Java.
* **Settings:** `m10.tukey.cutoff_c` (default 4.685, limits 2.50 to 8.00),
  `m10.tukey.max_iters` (default 50, limits 10 to 200).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Completely
  neutralizes gross traffic anomalies without manual pruning.
* **Tests:** a corrupted 1,000x spike receives weight 0.0 while clean inlier
  pages keep near-1.0 weight.
* **Verified:** 2026-12-03.

### M10.3 Paired Wilcoxon signed-rank lift test

* **Origin:** paper-inspired (Wilcoxon 1945).
* **What it does:** Tests before-vs-after ranking and engagement shifts on the
  same matched forum pages using signed ranks rather than raw magnitudes,
  remaining valid for heavily right-skewed Search Console impressions.
* **Sources:** Frank Wilcoxon, *Individual Comparisons by Ranking Methods*,
  Biometrics Bulletin 1(6), 1945, pages 80 to 83, DOI 10.2307/3001968.
* **Clean-room note:** Uses the published signed-rank test with tie-correction
  and exact small-sample / normal-approximation p-values in Java (Apache Commons
  Statistics, ADR-0036).
* **Settings:** `m10.wilcoxon.alpha` (default 0.05, limits 0.005 to 0.15),
  `m10.wilcoxon.min_nonzero_pairs` (default 10, limits 6 to 50).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Dependable
  distribution-free paired before/after verification test.
* **Tests:** consistent positive shifts across 20 skewed pages yield p-value
  below `m10.wilcoxon.alpha`; symmetric zero-shift data yields p-value near 0.5.
* **Verified:** 2026-12-03.

### M10.4 Mann-Whitney stochastic-dominance test

* **Origin:** paper-inspired (Mann & Whitney 1947).
* **What it does:** Compares unpaired treated pages against control pages via
  rank-sum U statistics to test whether treated pages stochastically outperform
  controls without assuming normality or equal variance.
* **Sources:** H. B. Mann and D. R. Whitney, *On a Test of Whether one of Two
  Random Variables is Stochastically Larger than the Other*, The Annals of
  Mathematical Statistics 18(1), 1947, pages 50 to 60, DOI
  10.1214/aoms/1177730491.
* **Clean-room note:** Uses the published rank-sum U statistic with tie
  adjustment and rank-biserial effect size in Java (Apache Commons Statistics,
  ADR-0036).
* **Settings:** `m10.mw.alpha` (default 0.05, limits 0.005 to 0.15),
  `m10.mw.min_group_size` (default 12, limits 5 to 100).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Clean
  unpaired nonparametric complement to M10.3.
* **Tests:** treated pages shifted upward by +10% pass significance; identical
  distributions fail to reject null.
* **Verified:** 2026-12-03.

### M10.5 Nonparametric bootstrap confidence band

* **Origin:** paper-inspired (Efron 1979).
* **What it does:** Resamples source-post clusters with replacement using an
  injected deterministic seed to compute bias-corrected percentile confidence
  intervals on arbitrary nonlinear metrics (such as nDCG@10 and ratio-of-sums
  CTR).
* **Sources:** Bradley Efron, *Bootstrap Methods: Another Look at the
  Jackknife*, The Annals of Statistics 7(1), 1979, pages 1 to 26, DOI
  10.1214/aos/1176344552.
* **Clean-room note:** Uses the published cluster-bootstrap resampling method
  over whole forum threads (preserving within-thread correlation) in Java.
* **Settings:** `m10.boot.resamples` (default 2000, limits 500 to 20000),
  `m10.boot.conf_level` (default 0.95, limits 0.80 to 0.99).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Handles
  ratio and ranking metrics lacking closed-form variance formulas.
* **Tests:** fixed seed repeats the exact interval; true mean of a skewed
  synthetic population falls inside the 95% band at nominal rate.
* **Verified:** 2026-12-03.

### M10.6 Benjamini-Hochberg multi-test FDR guard

* **Origin:** paper-inspired (Benjamini & Hochberg 1995).
* **What it does:** Applies step-up false-discovery-rate adjustment across
  simultaneous method-family and section-level hypotheses (extending M2.8 with
  weighted ensemble participation and family-grouped q-value diagnostics) so
  scanning 70 families never promotes noise by chance.
* **Sources:** Yoav Benjamini and Yosef Hochberg, *Controlling the False
  Discovery Rate: A Practical and Powerful Approach to Multiple Testing*,
  Journal of the Royal Statistical Society: Series B 57(1), 1995, pages 289 to
  300, DOI 10.1111/j.2517-6161.1995.tb02031.x.
* **Clean-room note:** Uses the published BH step-up q-value ordering over
  grouped family-level p-value vectors in Java.
* **Settings:** `m10.fdr.q_level` (default 0.10, limits 0.01 to 0.25),
  `m10.fdr.min_batch_tests` (default 2, limits 2 to 200).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Controls
  false positives when evaluating dozens of families in parallel.
* **Tests:** 50 pure-null p-values produce near-zero false discoveries; 3 true
  signals embedded among 47 nulls are retained cleanly.
* **Verified:** 2026-12-03.

### M10.7 Kendall rank-order stability check

* **Origin:** paper-inspired (Kendall 1938).
* **What it does:** Measures rank concordance ($\tau_b$) between challenger and
  champion suggestion lists (and between consecutive weekly scoring runs) to
  verify that small weight tweaks produce smooth rank refinements rather than
  chaotic rank scrambling.
* **Sources:** Maurice G. Kendall, *A New Measure of Rank Correlation*,
  Biometrika 30(1-2), 1938, pages 81 to 93, DOI 10.1093/biomet/30.1-2.81.
* **Clean-room note:** Uses the published tie-adjusted Kendall $\tau_b$ rank
  correlation computed in $O(n \log n)$ in Java.
* **Settings:** `m10.kendall.min_tau` (default 0.60, limits 0.20 to 0.95),
  `m10.kendall.top_k` (default 20, limits 5 to 100).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Detects
  unstable ranker churn before a challenger reaches production.
* **Tests:** identical rankings yield $\tau_b = 1.0$; reversed rankings yield
  $-1.0$; scrambled list below `m10.kendall.min_tau` flags instability.
* **Verified:** 2026-12-03.

### M10.8 Hodges-Lehmann pseudomedian effect size

* **Origin:** paper-inspired (Hodges & Lehmann 1963).
* **What it does:** Computes the median of all pairwise Walsh averages (or
  cross-group differences) as a robust, high-efficiency nonparametric point
  estimate of SEO lift magnitude paired with M10.3/M10.4.
* **Sources:** J. L. Hodges Jr. and E. L. Lehmann, *Estimates of Location Based
  on Rank Tests*, The Annals of Mathematical Statistics 34(2), 1963, pages 598
  to 611, DOI 10.1214/aoms/1177704172.
* **Clean-room note:** Uses the published pairwise-difference median estimator
  with exact or subsampled fast selection in Java.
* **Settings:** `m10.hl.max_exact_n` (default 500, limits 100 to 2000),
  `m10.hl.min_effect_floor` (default 0.01, limits 0.001 to 0.10).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Supplies a
  trustworthy outlier-proof lift magnitude next to rank p-values.
* **Tests:** recovers a constant +0.05 shift exactly even with 15% corrupted
  outlier values.
* **Verified:** 2026-12-03.

### M10.9 Theil-Sen median-slope trend estimator

* **Origin:** paper-inspired (Theil 1950; Sen 1968).
* **What it does:** Fits a robust linear trend over weekly Search Console
  impressions and accept rates using the median of pairwise slopes (29.3%
  breakdown point), ignoring single-week crawler hiccups or holiday dips.
* **Sources:** Henri Theil, *A rank-invariant method of linear and polynomial
  regression analysis*, Proceedings of the Royal Netherlands Academy of
  Sciences 53, 1950, pages 386 to 392; Pranab Kumar Sen, *Estimates of the
  Regression Coefficient Based on Kendall's Tau*, Journal of the American
  Statistical Association 63(324), 1968, pages 1379 to 1389, DOI
  10.1080/01621459.1968.10480934.
* **Clean-room note:** Uses the published pairwise-slope median estimator with
  exact ties handling in Java.
* **Settings:** `m10.tsen.min_points` (default 8, limits 4 to 52),
  `m10.tsen.flat_slope_eps` (default 0.001, limits 0.0001 to 0.02).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Measures
  clean baseline trends without outlier distortion.
* **Tests:** recovers slope +2.0 accurately when 2 of 12 weekly points are
  corrupted by 50x spikes.
* **Verified:** 2026-12-03.

### M10.10 Least-median-of-squares high-breakdown fit

* **Origin:** paper-inspired (Rousseeuw 1984).
* **What it does:** Minimizes the median squared residual across subsampled
  page cohorts (approaching the 50% breakdown point) to identify clean inlier
  relationships when up to a third of a topic section suffers severe anomalies
  or spam waves.
* **Sources:** Peter J. Rousseeuw, *Least Median of Squares Regression*,
  Journal of the American Statistical Association 79(388), 1984, pages 871 to
  880, DOI 10.1080/01621459.1984.10477105.
* **Clean-room note:** Uses the published elemental-subset median-squared-error
  search with fixed seeded subsampling in Java during `Heavy-JVM`.
* **Settings:** `m10.lms.subsamples` (default 300, limits 50 to 2000),
  `m10.lms.inlier_z_cap` (default 2.5, limits 1.5 to 4.0).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Maximum
  outlier resistance for severely noisy forum sub-sections.
* **Tests:** recovers the true linear trend even when 35% of data points are
  corrupted leverage outliers.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m10.<number>` (for example
  `methods.m10.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, runtime (p50 and p95), outlier
  down-weight fraction, FDR rejection rate, Kendall stability score, and memory
  usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
