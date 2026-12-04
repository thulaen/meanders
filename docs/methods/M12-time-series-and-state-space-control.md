# Family M12: time-series and state-space control (meta-algorithm, M2 Evidence layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M2 Evidence (gates M3 Search and M4 Allocation; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family models the temporal dynamics of forum
impressions, clicks, engagement, and GSC/GA4 reporting lag using Kalman
filters, structural state-space models, dynamic linear models, LOESS seasonal
decomposition, damped exponential smoothing, and ARMA residual diagnostics. It
separates true post-linking trajectory changes from weekday/annual seasonality
and reporting lag so the autopilot never mistakes a seasonal dip for a failed
update.

All ten methods are paper-inspired from classic peer-reviewed state-space and
time-series literature and implemented clean-room in Java (Apache Commons
Statistics and Numbers for distributions/tests; Hipparchus strictly for Kalman
matrices and L1/L2 solvers per ADR-0036, Gap 237 / ADR-0097).
Under the two-speed execution architecture (ADR-0091, Part 34), Kalman
smoothers, state-space MLE fits, and seasonal decompositions run during
`Heavy-JVM` and persist filtered state estimates in PostgreSQL.

## Weight balance (ADR-0017, ADR-0091)

Every method in M12 has a proposed starting weight, floor, ceiling, and share
cap inside the M12 time-series ensemble. Starting weights sum to 1.00 across
all ten methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10). M1
guardrails can always veto or reverse M12 outputs.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M12.1 | Discrete Kalman state-space filter | Paper-inspired (Kalman 1960) | 0.12 | 0.04 | 0.22 | 0.26 |
| M12.2 | Structural unobserved-components model | Paper-inspired (Harvey 1989) | 0.12 | 0.04 | 0.22 | 0.26 |
| M12.3 | Bayesian dynamic linear model (DLM) | Paper-inspired (West & Harrison 1997) | 0.11 | 0.04 | 0.20 | 0.24 |
| M12.4 | Robust STL seasonal-trend decomposition | Paper-inspired (Cleveland et al. 1990) | 0.11 | 0.04 | 0.20 | 0.24 |
| M12.5 | Innovations state-space ETS forecaster | Paper-inspired (Hyndman et al. 2002) | 0.10 | 0.03 | 0.18 | 0.22 |
| M12.6 | Forward-backward state-space smoother | Paper-inspired (Durbin & Koopman 2012) | 0.10 | 0.03 | 0.18 | 0.22 |
| M12.7 | Holt-Winters triple exponential filter | Paper-inspired (Winters 1960) | 0.09 | 0.03 | 0.17 | 0.21 |
| M12.8 | Piecewise holiday-aware structural trend | Paper-inspired (Taylor & Letham 2018) | 0.09 | 0.03 | 0.17 | 0.21 |
| M12.9 | Damped-trend forecast stabilization | Paper-inspired (Gardner 1985) | 0.08 | 0.03 | 0.16 | 0.20 |
| M12.10 | ARMA innovation whiteness diagnostic | Paper-inspired (Box & Jenkins 1970) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M12.1 Discrete Kalman state-space filter

* **Origin:** paper-inspired (Kalman 1960).
* **What it does:** Tracks latent true daily click and CTR level plus slope
  from noisy Search Console observations while explicitly handling missing days
  during API outages or `guard.fresh.gsc_lag_days` lag windows.
* **Sources:** R. E. Kalman, *A New Approach to Linear Filtering and Prediction
  Problems*, Journal of Basic Engineering 82(1), 1960, pages 35 to 45, DOI
  10.1115/1.3662552.
* **Clean-room note:** Uses the published linear-Gaussian predict/update
  recursions implemented independently in Java with Hipparchus matrix algebra.
* **Settings:** `m12.kalman.process_var_ratio` (default 0.05, limits 0.001 to
  1.00), `m12.kalman.obs_var_floor` (default 0.01, limits 0.0001 to 1.00).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Exact
  recursive state estimation resilient to missing observations.
* **Tests:** recovers a smooth noisy ramp accurately and propagates state
  uncertainty smoothly across 3 consecutive missing days without crashing.
* **Verified:** 2026-12-03.

### M12.2 Structural unobserved-components model

* **Origin:** paper-inspired (Harvey 1989).
* **What it does:** Decomposes forum traffic series into interpretable local
  level, stochastic slope, trigonometric weekday/annual seasonality, and
  irregular noise components so evidence tests inspect clean level shifts.
* **Sources:** Andrew C. Harvey, *Forecasting, Structural Time Series Models
  and the Kalman Filter*, Cambridge University Press, 1989, DOI
  10.1017/CBO9781107049994.
* **Clean-room note:** Uses the published local-linear-trend plus Fourier
  seasonal state-space formulation implemented independently in Java.
* **Settings:** `m12.ucm.fourier_harmonics` (default 3, limits 1 to 8),
  `m12.ucm.min_series_days` (default 56, limits 28 to 365).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Separates
  structural level gains from cyclical calendar fluctuations cleanly.
* **Tests:** extracts a known 7-day + 365-day seasonal wave and isolates a
  clean +12% step intervention.
* **Verified:** 2026-12-03.

### M12.3 Bayesian dynamic linear model (DLM)

* **Origin:** paper-inspired (West & Harrison 1997).
* **What it does:** Uses conjugate discount-factor Bayesian updating over time-
  varying regression coefficients (modeling how page features predict CTR over
  time) so recent months carry higher precision automatically without manual
  window resets.
* **Sources:** Mike West and Jeff Harrison, *Bayesian Forecasting and Dynamic
  Models*, 2nd edition, Springer, 1997, DOI 10.1007/978-1-4757-9365-9.
* **Clean-room note:** Uses the published discount-factor covariance inflation
  and sequential Normal-Inverse-Gamma update in Java.
* **Settings:** `m12.dlm.discount_delta` (default 0.95, limits 0.80 to 0.995),
  `m12.dlm.prior_df` (default 5.0, limits 2.0 to 50.0).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Adapts
  regression weights smoothly as search behavior evolves.
* **Tests:** tracks a smoothly drifting true slope while reporting calibrated
  posterior predictive variance.
* **Verified:** 2026-12-03.

### M12.4 Robust STL seasonal-trend decomposition

* **Origin:** paper-inspired (Cleveland et al. 1990).
* **What it does:** Applies iterative inner/outer LOESS smoothing with
  robustness weights to extract trend and multi-period seasonality (day-of-week
  and annual cycles) for downstream causal and changepoint methods.
* **Sources:** Robert B. Cleveland, William S. Cleveland, Jean E. McRae, and
  Irma Terpenning, *STL: A Seasonal-Trend Decomposition Procedure Based on
  Loess*, Journal of Official Statistics 6(1), 1990, pages 3 to 73.
* **Clean-room note:** Uses the published two-loop LOESS seasonal-trend
  algorithm written independently in Java with robustness outer iterations
  (extending M2.6 with bounded ensemble diagnostics).
* **Settings:** `m12.stl.robust_outer_iters` (default 4, limits 1 to 15),
  `m12.stl.seasonal_window` (default 7, limits 5 to 21).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Outlier-
  proof seasonal detrending before lift comparison.
* **Tests:** isolated single-day spike lands cleanly in the remainder component
  without distorting the seasonal or trend curves.
* **Verified:** 2026-12-03.

### M12.5 Innovations state-space ETS forecaster

* **Origin:** paper-inspired (Hyndman et al. 2002).
* **What it does:** Selects among additive and multiplicative Error-Trend-
  Seasonality state-space specifications using corrected AIC (AICc) to build
  well-calibrated short-horizon baseline forecasts for each forum section.
* **Sources:** Rob J. Hyndman, Anne B. Koehler, Ralph D. Snyder, and Simone
  Grose, *A state space framework for automatic forecasting using exponential
  smoothing methods*, International Journal of Forecasting 18(3), 2002, pages
  439 to 454, DOI 10.1016/S0169-2070(01)00110-8.
* **Clean-room note:** Uses the published single-source-of-error state-space
  innovations likelihood and AICc model selection implemented in Java.
* **Settings:** `m12.ets.horizon_days` (default 28, limits 7 to 90),
  `m12.ets.allow_multiplicative` (default true).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Automates
  additive vs. multiplicative seasonality selection per section.
* **Tests:** picks multiplicative seasonality on exponentially growing seasonal
  data and additive seasonality on constant-amplitude data via AICc.
* **Verified:** 2026-12-03.

### M12.6 Forward-backward state-space smoother

* **Origin:** paper-inspired (Durbin & Koopman 2012).
* **What it does:** Runs Rauch-Tung-Striebel / disturbance smoothing backward
  over completed experiment windows to reconstruct the cleanest retrospective
  pre/post trajectory and pinpoint exact intervention onset timing.
* **Sources:** James Durbin and Siem Jan Koopman, *Time Series Analysis by
  State Space Methods*, 2nd edition, Oxford University Press, 2012, DOI
  10.1093/acprof:oso/9780199641178.001.0001.
* **Clean-room note:** Uses the published backward state-and-disturbance
  smoother equations written cleanly in Java over M12.1 forward filter caches.
* **Settings:** `m12.smooth.max_window_days` (default 180, limits 30 to 730),
  `m12.smooth.disturbance_z_warn` (default 3.0, limits 2.0 to 5.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Cuts
  retrospective estimation variance across 4-to-8-week measurement windows.
* **Tests:** smoothed state MSE is strictly lower than forward-filtered MSE on
  noisy synthetic step-change series.
* **Verified:** 2026-12-03.

### M12.7 Holt-Winters triple exponential filter

* **Origin:** paper-inspired (Winters 1960).
* **What it does:** Maintains lightweight recursive level, trend, and weekly
  seasonal updates for every individual active thread (60,000+ pages) inside
  tight RAM budgets so rapid anomaly baselines stay fresh daily.
* **Sources:** Peter R. Winters, *Forecasting Sales by Exponentially Weighted
  Moving Averages*, Management Science 6(3), 1960, pages 324 to 342, DOI
  10.1287/mnsc.6.3.324.
* **Clean-room note:** Uses the published triple exponential smoothing
  recursions with bounded smoothing parameters in Java.
* **Settings:** `m12.hw.alpha` (default 0.20, limits 0.05 to 0.60),
  `m12.hw.beta` (default 0.05, limits 0.01 to 0.30), `m12.hw.gamma` (default
  0.15, limits 0.02 to 0.50).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Ultra-fast
  $O(1)$ per-page baseline tracker across tens of thousands of threads.
* **Tests:** tracks a linear trend with 7-day cycle with low one-step-ahead
  MAPE after two warm-up weeks.
* **Verified:** 2026-12-03.

### M12.8 Piecewise holiday-aware structural trend

* **Origin:** paper-inspired (Taylor & Letham 2018).
* **What it does:** Fits regularized piecewise-linear trend changepoints plus
  explicit calendar holiday and Google-update dummy regressors (from M1.4) so
  predictable holiday lulls never trigger false rollback alarms.
* **Sources:** Sean J. Taylor and Benjamin Letham, *Forecasting at Scale*, The
  American Statistician 72(1), 2018, pages 37 to 45, DOI
  10.1080/00031305.2017.1380080.
* **Clean-room note:** Uses the published additive trend-seasonality-holiday
  regression framing, implemented independently in Java using Hipparchus L1/L2
  solvers without copying external software code.
* **Settings:** `m12.prophet.changepoint_prior` (default 0.05, limits 0.005 to
  0.50), `m12.prophet.max_knots` (default 15, limits 5 to 40).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Absorbs
  known calendar events cleanly before M2 evaluates SEO lift.
* **Tests:** known holiday dip is absorbed by the holiday regressor with zero
  false residual alarm.
* **Verified:** 2026-12-03.

### M12.9 Damped-trend forecast stabilization

* **Origin:** paper-inspired (Gardner 1985).
* **What it does:** Applies multiplicative trend damping ($\phi < 1$) to
  multi-week counterfactual forecasts so short-term upward or downward momentum
  does not extrapolate unrealistically across 8-week experiment horizons.
* **Sources:** Everette S. Gardner Jr., *Exponential Smoothing: The State of
  the Art*, Journal of Forecasting 4(1), 1985, pages 1 to 28, DOI
  10.1002/for.3980040103.
* **Clean-room note:** Uses the published damped-trend exponential smoothing
  recurrence written independently in Java.
* **Settings:** `m12.damp.phi` (default 0.90, limits 0.70 to 0.98),
  `m12.damp.horizon_weeks` (default 8, limits 2 to 26).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  runaway counterfactual extrapolations on noisy forum traffic.
* **Tests:** multi-step forecast asymptotes smoothly under `m12.damp.phi = 0.90`
  and beats undamped trend MSE on mean-reverting traffic series.
* **Verified:** 2026-12-03.

### M12.10 ARMA innovation whiteness diagnostic

* **Origin:** paper-inspired (Box & Jenkins 1970).
* **What it does:** Checks autocorrelation (ACF/PACF and portmanteau whiteness)
  of model residuals after state-space fitting, flagging autocorrelated
  residuals so M2 inflates standard errors (Newey-West) instead of overstating
  statistical significance.
* **Sources:** George E. P. Box and Gwilym M. Jenkins, *Time Series Analysis:
  Forecasting and Control*, Holden-Day, 1970, ISBN 9780816210947.
* **Clean-room note:** Uses the published residual autocorrelation diagnostic
  check implemented independently in Java with Apache Commons Statistics
  chi-square tests (ADR-0036).
* **Settings:** `m12.arma.max_lag` (default 14, limits 5 to 30),
  `m12.arma.whiteness_alpha` (default 0.05, limits 0.005 to 0.15).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  autocorrelated daily traffic from generating bogus tiny p-values.
* **Tests:** i.i.d. white noise passes the whiteness check; AR(1) residuals
  with $\rho = 0.6$ fail and trigger standard-error inflation.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m12.<number>` (for example
  `methods.m12.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` fitting runtime (p50
  and p95), residual whiteness failure counts, forecast MAPE summaries, and
  memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
