# Family M13: changepoint and anomaly detection (meta-algorithm, M2 Evidence layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M2 Evidence (gates M3 Search and M4 Allocation; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family detects sudden regime breaks, silent
indexing drops, core-update shocks, crawler glitches, and multivariate feature
anomalies as quickly as possible with bounded false-alarm rates. Combining
CUSUM, EWMA control charts, Bayesian Online Changepoint Detection (BOCPD),
exact linear-time PELT segmentation, Shiryaev-Roberts quickest detection,
multiple structural-break tests, outlier-robust changepoints, Isolation Forest,
and Local Outlier Factor, it feeds early warnings to M1.3 rollback, M5.9
conflict holds, and Aegis self-healing workflows.

All ten methods are paper-inspired from foundational peer-reviewed changepoint
and anomaly-detection literature and implemented clean-room in Java (Apache
Commons Statistics and Numbers for distributions/tests; Hipparchus strictly for
matrices/solvers per ADR-0036, Gap 237 / ADR-0097). Under the two-speed
execution architecture (ADR-0091, Part 34),
offline PELT/Bai-Perron historical segmentations and Isolation Forest ensembles
run during `Heavy-JVM`, while online CUSUM/EWMA/BOCPD updates evaluate in
milliseconds on daily ingest.

## Weight balance (ADR-0017, ADR-0091)

Every method in M13 has a proposed starting weight, floor, ceiling, and share
cap inside the M13 detection ensemble. Starting weights sum to 1.00 across all
ten methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10). M1
guardrails can always veto or reverse M13 outputs.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M13.1 | Two-sided CUSUM shift detector | Paper-inspired (Page 1954) | 0.12 | 0.04 | 0.22 | 0.26 |
| M13.2 | Bayesian online changepoint (BOCPD) | Paper-inspired (Adams & MacKay 2007) | 0.12 | 0.04 | 0.22 | 0.26 |
| M13.3 | Pruned exact linear segmentation (PELT) | Paper-inspired (Killick et al. 2012) | 0.11 | 0.04 | 0.20 | 0.24 |
| M13.4 | EWMA small-drift control chart | Paper-inspired (Roberts 1959) | 0.11 | 0.04 | 0.20 | 0.24 |
| M13.5 | Shiryaev-Roberts quickest detection | Paper-inspired (Shiryaev 1963) | 0.10 | 0.03 | 0.18 | 0.22 |
| M13.6 | Outlier-robust biweight changepoint | Paper-inspired (Fearnhead & Rigaill 2019) | 0.10 | 0.03 | 0.18 | 0.22 |
| M13.7 | Isolation Forest multivariate anomaly | Paper-inspired (Liu et al. 2008) | 0.09 | 0.03 | 0.17 | 0.21 |
| M13.8 | Local Outlier Factor density check | Paper-inspired (Breunig et al. 2000) | 0.09 | 0.03 | 0.17 | 0.21 |
| M13.9 | Multiple linear structural-break test | Paper-inspired (Bai & Perron 1998) | 0.08 | 0.03 | 0.16 | 0.20 |
| M13.10 | Penalized kernel offline segmentation | Paper-inspired (Truong et al. 2020) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M13.1 Two-sided CUSUM shift detector

* **Origin:** paper-inspired (Page 1954).
* **What it does:** Accumulates upper and lower standardized residual sums over
  daily clicks, impressions, and owner accept rate, firing an immediate shift
  signal when sustained drift crosses the decision boundary $h$.
* **Sources:** E. S. Page, *Continuous Inspection Schemes*, Biometrika 41(1-2),
  1954, pages 100 to 115, DOI 10.1093/biomet/41.1-2.100.
* **Clean-room note:** Uses the published two-sided tabular CUSUM recurrence
  implemented independently in Java with calibrated allowance $k$ and limit $h$.
* **Settings:** `m13.cusum.slack_k` (default 0.50, limits 0.20 to 1.50),
  `m13.cusum.limit_h` (default 5.0, limits 3.0 to 10.0).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Fast,
  mathematically optimal detector for sustained step drops or gains.
* **Tests:** a sustained -1.5 sigma drop triggers alarm within 6 observations;
  stationary zero-mean noise stays below `m13.cusum.limit_h`.
* **Verified:** 2026-12-03.

### M13.2 Bayesian online changepoint (BOCPD)

* **Origin:** paper-inspired (Adams & MacKay 2007).
* **What it does:** Maintains a real-time posterior distribution over the
  current regime run-length $r_t$ using conjugate predictive updates so
  Meanders gets an explicit probability of a regime reset on every daily
  ingest.
* **Sources:** Ryan Prescott Adams and David J. C. MacKay, *Bayesian Online
  Changepoint Detection*, arXiv:0710.3742, 2007, DOI
  10.48550/arXiv.0710.3742.
* **Clean-room note:** Uses the published recursive run-length message passing
  with bounded run-length pruning in Java so memory stays strictly $O(R_{\max})$.
* **Settings:** `m13.bocpd.hazard_lambda` (default 60.0, limits 14.0 to 365.0),
  `m13.bocpd.max_run_length` (default 180, limits 30 to 365).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Provides
  calibrated probabilistic changepoint alerts instead of brittle binary trips.
* **Tests:** an injected variance or mean regime shift drives posterior mass
  onto short run lengths (`r_t <= 3`) promptly.
* **Verified:** 2026-12-03.

### M13.3 Pruned exact linear segmentation (PELT)

* **Origin:** paper-inspired (Killick, Fearnhead & Eckley 2012).
* **What it does:** Segments historical Search Console and GA4 series into
  exact optimal stationary regimes in $O(n)$ average time during `Heavy-JVM` so
  causal estimators only draw pre-intervention baselines from the current clean
  regime.
* **Sources:** Rebecca Killick, Paul Fearnhead, and Idris A. Eckley, *Optimal
  Detection of Changepoints with a Linear Computational Cost*, Journal of the
  American Statistical Association 107(500), 2012, pages 1590 to 1598, DOI
  10.1080/01621459.2012.737745.
* **Clean-room note:** Uses the published inequality-pruned dynamic programming
  recurrence with BIC/MBIC penalty written independently in Java.
* **Settings:** `m13.pelt.min_seg_len` (default 14, limits 5 to 60),
  `m13.pelt.penalty_scale` (default 1.0, limits 0.5 to 3.0).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Cleanly
  partitions historical regimes before training or baseline estimation.
* **Tests:** recovers two exact planted mean shifts in a 200-day series and
  produces zero false splits on a stationary series.
* **Verified:** 2026-12-03.

### M13.4 EWMA small-drift control chart

* **Origin:** paper-inspired (Roberts 1959).
* **What it does:** Monitors an exponentially weighted moving average of
  acceptance rate, latency, and CTR residuals against exact time-varying
  control limits to catch gentle gradual degradation that sharp step detectors
  miss.
* **Sources:** S. W. Roberts, *Control Chart Tests Based on Geometric Moving
  Averages*, Technometrics 1(3), 1959, pages 239 to 250, DOI
  10.1080/00401706.1959.10489860.
* **Clean-room note:** Uses the published EWMA recurrence and exact finite-time
  variance control bounds in Java.
* **Settings:** `m13.ewma.lambda` (default 0.20, limits 0.05 to 0.50),
  `m13.ewma.sigma_limit` (default 3.0, limits 2.0 to 4.5).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Catches
  slow creeping quality erosion early.
* **Tests:** a small +0.6 sigma persistent drift crosses the EWMA control band
  while isolated single-day noise stays inside limits.
* **Verified:** 2026-12-03.

### M13.5 Shiryaev-Roberts quickest detection

* **Origin:** paper-inspired (Shiryaev 1963).
* **What it does:** Accumulates sequential likelihood ratios across all
  possible unknown change times to minimize expected detection delay subject to
  a strict average run length to false alarm ($ARL_0$), feeding fast alerts to
  M1.3 rollback guards.
* **Sources:** A. N. Shiryaev, *On Optimum Methods in Quickest Detection
  Problems*, Theory of Probability and Its Applications 8(1), 1963, pages 22 to
  46, DOI 10.1137/1108002.
* **Clean-room note:** Uses the published Shiryaev-Roberts recursive
  likelihood-ratio statistic implemented in log-domain in Java.
* **Settings:** `m13.sr.log_threshold` (default 4.5, limits 2.5 to 8.0),
  `m13.sr.target_shift_sigma` (default 1.0, limits 0.4 to 2.5).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Minimizes
  detection delay when a bad deployment causes sudden post-link drops.
* **Tests:** fires faster than naive sliding windows after a -1.5 sigma shift
  while holding synthetic false-alarm rate below target.
* **Verified:** 2026-12-03.

### M13.6 Outlier-robust biweight changepoint

* **Origin:** paper-inspired (Fearnhead & Rigaill 2019).
* **What it does:** Replaces squared-error segment costs inside dynamic-
  programming changepoint detection with a bounded biweight loss so single-day
  bot traffic spikes never trigger fake double changepoints.
* **Sources:** Paul Fearnhead and Guillem Rigaill, *Changepoint Detection in
  the Presence of Outliers*, Journal of the American Statistical Association
  114(525), 2019, pages 169 to 183, DOI 10.1080/01621459.2017.1385466.
* **Clean-room note:** Uses the published bounded biweight cost function over
  dynamic-programming segmentations in Java during `Heavy-JVM`.
* **Settings:** `m13.rcpt.biweight_k` (default 3.0, limits 1.5 to 5.0),
  `m13.rcpt.penalty_beta` (default 10.0, limits 4.0 to 40.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Eliminates
  false changepoint alarms caused by isolated scraper bursts.
* **Tests:** a single 20-sigma spike produces zero changepoints, while a true
  permanent level shift is detected accurately.
* **Verified:** 2026-12-03.

### M13.7 Isolation Forest multivariate anomaly

* **Origin:** paper-inspired (Liu, Ting & Zhou 2008).
* **What it does:** Scores daily telemetry snapshots across joint features
  (impressions, clicks, CTR, accept rate, edit rate, link velocity, and p95
  latency) via average random-partition isolation depth to catch unusual
  multi-metric failure combinations.
* **Sources:** Fei Tony Liu, Kai Ming Ting, and Zhi-Hua Zhou, *Isolation
  Forest*, Proceedings of the 8th IEEE International Conference on Data Mining
  (ICDM 2008), pages 413 to 422, DOI 10.1109/ICDM.2008.17.
* **Clean-room note:** Uses the published randomized axis-aligned binary
  isolation tree ensemble implemented independently in Java with seeded RNG
  during `Heavy-JVM`.
* **Settings:** `m13.iforest.num_trees` (default 100, limits 50 to 300),
  `m13.iforest.anomaly_score_cap` (default 0.65, limits 0.50 to 0.85).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Spots
  weird cross-metric anomalies even when every single metric looks borderline
  normal on its own.
* **Tests:** a multivariate corner outlier receives anomaly score above
  `m13.iforest.anomaly_score_cap`; in-distribution days stay well below.
* **Verified:** 2026-12-03.

### M13.8 Local Outlier Factor density check

* **Origin:** paper-inspired (Breunig et al. 2000).
* **What it does:** Compares each page's or topic cluster's local metric
  density against its k-nearest peer threads to flag local anomalies (such as a
  normally quiet thread suddenly behaving weirdly relative to its niche peers)
  without being misled by global forum scale differences.
* **Sources:** Markus M. Breunig, Hans-Peter Kriegel, Raymond T. Ng, and Jorg
  Sander, *LOF: Identifying Density-Based Local Outliers*, Proceedings of ACM
  SIGMOD 2000, pages 93 to 104, DOI 10.1145/342009.335388.
* **Clean-room note:** Uses the published local reachability density ratio
  computed independently in Java over normalized cluster-feature vectors.
* **Settings:** `m13.lof.k_neighbors` (default 15, limits 5 to 40),
  `m13.lof.score_threshold` (default 1.8, limits 1.3 to 3.5).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Respects
  varying density across large and small forum categories.
* **Tests:** an outlier nestled next to a tight low-variance cluster yields LOF
  above `m13.lof.score_threshold`, while inliers yield LOF near 1.0.
* **Verified:** 2026-12-03.

### M13.9 Multiple linear structural-break test

* **Origin:** paper-inspired (Bai & Perron 1998).
* **What it does:** Detects structural breaks in the regression relationship
  between link features and Search Console clicks (not just mean level),
  signaling when a Google core update changed which content signals matter
  most so the search model triggers retraining.
* **Sources:** Jushan Bai and Pierre Perron, *Estimating and Testing Linear
  Models with Multiple Structural Changes*, Econometrica 66(1), 1998, pages 47
  to 78, DOI 10.2307/2998540.
* **Clean-room note:** Uses the published global least-squares break-fraction
  dynamic program and sup-F sequential break test written independently in Java
  during `Heavy-JVM`.
* **Settings:** `m13.bp.max_breaks` (default 3, limits 1 to 5),
  `m13.bp.trim_fraction` (default 0.15, limits 0.10 to 0.25).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Detects
  regression-slope shifts after major search-engine algorithm changes.
* **Tests:** a sign-flip in feature-to-click slope mid-year is flagged by the
  sup-F test even when overall mean clicks stayed flat.
* **Verified:** 2026-12-03.

### M13.10 Penalized kernel offline segmentation

* **Origin:** paper-inspired (Truong, Oudre & Vayatis 2020).
* **What it does:** Runs nonparametric RBF-kernel offline changepoint
  segmentation over multivariate section-metric vectors during `Heavy-JVM` so
  simultaneous changes in mean, variance, and skewness are detected cleanly
  without parametric distribution assumptions.
* **Sources:** Charles Truong, Laurent Oudre, and Nicolas Vayatis, *Selective
  review of offline change point detection methods*, Signal Processing 167,
  2020, 107299, DOI 10.1016/j.sigpro.2019.107299.
* **Clean-room note:** Uses the published penalized kernel-Gram offline
  segmentation cost formulation implemented independently in Java.
* **Settings:** `m13.kcpd.penalty_lambda` (default 8.0, limits 2.0 to 30.0),
  `m13.kcpd.min_seg_days` (default 14, limits 5 to 60).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Catches
  non-Gaussian distributional regime shifts cleanly across multi-KPI vectors.
* **Tests:** detects a pure variance doubling with constant mean cleanly inside
  a 120-day multivariate series.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m13.<number>` (for example
  `methods.m13.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, runtime (p50 and p95), changepoint
  and anomaly alert counts, false-alarm audit ratio, and memory usage under
  `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
