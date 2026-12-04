# Family M6: Bayesian inference (meta-algorithm, M2 Evidence layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M2 Evidence (gates M3 Search and M4 Allocation; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family brings full hierarchical Bayesian
inference, empirical Bayes shrinkage, Laplace and variational posterior
approximations, convergence diagnostics, and leave-one-out predictive model
checks to Meanders' noisy forum SEO metrics. It ensures the autopilot neither
overreacts to small-sample noise on quiet forum sections nor waits forever when
strong hierarchical evidence accumulates across related clusters.

All ten methods are paper-inspired from foundational peer-reviewed statistical
literature and implemented clean-room in Java (Apache Commons Statistics and
Numbers for distributions/tests; Hipparchus strictly for matrices/solvers per
ADR-0036, Gap 237 / ADR-0097). Under
the two-speed execution architecture (ADR-0091, Part 34), iterative posterior
samplers and variational updates run during the nightly `Heavy-JVM` window and
persist posterior summaries into PostgreSQL for fast daytime decision checks.

## Weight balance (ADR-0017, ADR-0091)

Every method in M6 has a proposed starting weight, floor, ceiling, and share
cap inside the M6 evidence ensemble. Starting weights sum to 1.00 across all
ten methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10). M1
guardrails can always veto or reverse M6 outputs.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M6.1 | Empirical Bayes James-Stein shrinkage | Paper-inspired (Efron & Morris 1973) | 0.12 | 0.04 | 0.22 | 0.26 |
| M6.2 | Variational posterior approximation | Paper-inspired (Blei et al. 2017) | 0.12 | 0.04 | 0.22 | 0.26 |
| M6.3 | Multi-chain R-hat convergence diagnostic | Paper-inspired (Gelman & Rubin 1992) | 0.11 | 0.04 | 0.20 | 0.24 |
| M6.4 | Adaptive No-U-Turn Hamiltonian sampler | Paper-inspired (Hoffman & Gelman 2014) | 0.11 | 0.04 | 0.20 | 0.24 |
| M6.5 | Pareto-smoothed leave-one-out check | Paper-inspired (Vehtari et al. 2017) | 0.10 | 0.03 | 0.18 | 0.22 |
| M6.6 | Bayes factor model comparison | Paper-inspired (Kass & Raftery 1995) | 0.10 | 0.03 | 0.18 | 0.22 |
| M6.7 | Laplace posterior mode approximation | Paper-inspired (Tierney & Kadane 1986) | 0.09 | 0.03 | 0.17 | 0.21 |
| M6.8 | Bayesian evidence interpolation prior | Paper-inspired (MacKay 1992) | 0.09 | 0.03 | 0.17 | 0.21 |
| M6.9 | Deviance information complexity check | Paper-inspired (Spiegelhalter et al. 2002) | 0.08 | 0.03 | 0.16 | 0.20 |
| M6.10 | Posterior predictive discrepancy audit | Paper-inspired (Gelman et al. 1996) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M6.1 Empirical Bayes James-Stein shrinkage

* **Origin:** paper-inspired (Efron & Morris 1973).
* **What it does:** Shrinks noisy per-section CTR and owner accept-rate
  estimates toward the forum-wide empirical prior proportionally to each
  section's sample variance so small sections do not trigger wild tuning swings.
* **Sources:** Bradley Efron and Carl Morris, *Stein's Estimation Rule and Its
  Competitors: An Empirical Bayes Approach*, Journal of the American
  Statistical Association 68(341), 1973, pages 117 to 130, DOI
  10.1080/01621459.1973.10481350.
* **Clean-room note:** Uses the published empirical Bayes shrinkage principle,
  implemented independently in Java with Hipparchus over section-level
  click and acceptance rates.
* **Settings:** `m6.eb.min_groups` (default 5, limits 3 to 50),
  `m6.eb.shrinkage_floor` (default 0.05, limits 0.01 to 0.30).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Primary
  small-sample stabilizer across unequal forum categories.
* **Tests:** a small section with 3 observations shrinks tightly toward the
  global mean while a section with 500 observations stays close to its sample
  mean.
* **Verified:** 2026-12-03.

### M6.2 Variational posterior approximation

* **Origin:** paper-inspired (Blei, Kucukelbir & McAuliffe 2017).
* **What it does:** Fits mean-field variational posteriors by maximizing the
  evidence lower bound (ELBO) over hierarchical method-effect parameters during
  `Heavy-JVM` when full MCMC would exceed the nightly CPU budget.
* **Sources:** David M. Blei, Alp Kucukelbir, and Jon D. McAuliffe,
  *Variational Inference: A Review for Statisticians*, Journal of the American
  Statistical Association 112(518), 2017, pages 859 to 877, DOI
  10.1080/01621459.2017.1285773.
* **Clean-room note:** Uses the published coordinate-ascent mean-field ELBO
  optimization concept, written independently in Java with Hipparchus.
* **Settings:** `m6.vi.max_iters` (default 200, limits 50 to 1000),
  `m6.vi.elbo_tol` (default 0.0001, limits 0.00001 to 0.01).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Fast,
  scalable Bayesian inference across all 700 methods inside `resources.cap_gb`.
* **Tests:** ELBO increases monotonically across coordinate-ascent iterations
  and recovers known Gaussian-conjugate posterior means within tolerance.
* **Verified:** 2026-12-03.

### M6.3 Multi-chain R-hat convergence diagnostic

* **Origin:** paper-inspired (Gelman & Rubin 1992).
* **What it does:** Compares between-chain and within-chain variance across
  multiple independently seeded posterior chains and withholds M2 promotion
  evidence whenever the potential scale reduction factor exceeds threshold.
* **Sources:** Andrew Gelman and Donald B. Rubin, *Inference from Iterative
  Simulation Using Multiple Sequences*, Statistical Science 7(4), 1992, pages
  457 to 472, DOI 10.1214/ss/1177011136.
* **Clean-room note:** Uses the published split-chain variance-ratio
  convergence test, written independently in Java with deterministic seeded
  chain initialization.
* **Settings:** `m6.rhat.num_chains` (default 4, limits 2 to 8),
  `m6.rhat.max_threshold` (default 1.05, limits 1.01 to 1.15).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Prevents
  acting on unconverged posterior lift estimates.
* **Tests:** well-mixed identical chains yield R-hat near 1.0; two stuck
  diverging chains exceed `m6.rhat.max_threshold` and fail convergence.
* **Verified:** 2026-12-03.

### M6.4 Adaptive No-U-Turn Hamiltonian sampler

* **Origin:** paper-inspired (Hoffman & Gelman 2014).
* **What it does:** Runs bounded-depth adaptive Hamiltonian trajectory sampling
  during `Heavy-JVM` for high-stakes hierarchical lift models where correlated
  method weights require accurate joint posterior uncertainty.
* **Sources:** Matthew D. Hoffman and Andrew Gelman, *The No-U-Turn Sampler:
  Adaptively Setting Path Lengths in Hamiltonian Monte Carlo*, Journal of
  Machine Learning Research 15(47), 2014, pages 1593 to 1623, DOI
  10.5555/2627435.2638586 (arXiv:1111.4246).
* **Clean-room note:** Uses the published recursive doubling no-U-turn leapfrog
  criterion with dual-averaging step-size adaptation, implemented independently
  in Java with fixed seeds and strict tree-depth caps.
* **Settings:** `m6.nuts.max_tree_depth` (default 6, limits 3 to 10),
  `m6.nuts.target_accept` (default 0.80, limits 0.65 to 0.95).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Gold-
  standard posterior uncertainty for low-dimensional hierarchical lift models.
* **Tests:** recovers the mean and covariance of a correlated 2D Gaussian
  target within Monte Carlo error with fixed seed determinism.
* **Verified:** 2026-12-03.

### M6.5 Pareto-smoothed leave-one-out check

* **Origin:** paper-inspired (Vehtari, Gelman & Gabry 2017).
* **What it does:** Evaluates out-of-sample predictive accuracy of competing
  meta-models via Pareto-smoothed importance sampling LOO-CV without refitting
  the model once per page, flagging high-leverage outlier pages via the Pareto
  shape diagnostic $k$.
* **Sources:** Aki Vehtari, Andrew Gelman, and Jonah Gabry, *Practical Bayesian
  Model Evaluation Using Leave-One-Out Cross-Validation and WAIC*, Statistics
  and Computing 27(5), 2017, pages 1413 to 1432, DOI 10.1007/s11222-016-9696-4.
* **Clean-room note:** Uses the published generalized-Pareto tail smoothing of
  importance ratios, implemented independently in Java over posterior log-
  likelihood matrices.
* **Settings:** `m6.psis.k_warn_threshold` (default 0.70, limits 0.50 to
  0.85), `m6.psis.min_draws` (default 500, limits 200 to 4000).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Guards
  against promoting overfitted tuning models driven by one outlier thread.
* **Tests:** an overfitted model loses to a parsimonious model on PSIS-LOO
  expected log predictive density; an injected extreme point raises Pareto $k$.
* **Verified:** 2026-12-03.

### M6.6 Bayes factor model comparison

* **Origin:** paper-inspired (Kass & Raftery 1995).
* **What it does:** Computes marginal-likelihood Bayes factors comparing a
  proposed challenger hypothesis against the null (no-change champion)
  hypothesis, requiring decisive evidence strength before endorsing a major
  autopilot shift.
* **Sources:** Robert E. Kass and Adrian E. Raftery, *Bayes Factors*, Journal
  of the American Statistical Association 90(430), 1995, pages 773 to 795, DOI
  10.1080/01621459.1995.10476572.
* **Clean-room note:** Uses the published marginal-likelihood ratio scale
  (Jeffreys/Kass-Raftery evidence grades), computed independently in Java via
  bridge or Laplace marginal approximations.
* **Settings:** `m6.bf.min_log_bf` (default 1.10, limits 0.50 to 3.00),
  `m6.bf.prior_scale` (default 0.50, limits 0.10 to 2.00).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Quantifies
  evidence both for a real gain and for genuine equivalence.
* **Tests:** a synthetic zero-effect sample favors the null model; a strong
  positive lift exceeds `m6.bf.min_log_bf`.
* **Verified:** 2026-12-03.

### M6.7 Laplace posterior mode approximation

* **Origin:** paper-inspired (Tierney & Kadane 1986).
* **What it does:** Approximates smooth unimodal posteriors around the MAP
  estimate using the local Hessian curvature so daytime evidence updates run in
  milliseconds when quick calibration checks are needed.
* **Sources:** Luke Tierney and Joseph B. Kadane, *Accurate Approximations for
  Posterior Moments and Marginal Densities*, Journal of the American
  Statistical Association 81(393), 1986, pages 82 to 86, DOI
  10.1080/01621459.1986.10478240.
* **Clean-room note:** Uses the published second-order Laplace expansion around
  the posterior mode, written independently in Java with Hipparchus Newton-
  Raphson and Cholesky routines.
* **Settings:** `m6.laplace.newton_iters` (default 30, limits 10 to 100),
  `m6.laplace.hessian_ridge` (default 0.0001, limits 0.000001 to 0.01).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Enables
  millisecond Bayesian posterior checks for routine daytime audits.
* **Tests:** matches exact analytical posterior moments on a Beta-Binomial
  model within tight error tolerance.
* **Verified:** 2026-12-03.

### M6.8 Bayesian evidence interpolation prior

* **Origin:** paper-inspired (MacKay 1992).
* **What it does:** Sets regularization hyperparameters automatically by
  maximizing Type-II marginal likelihood (empirical evidence) rather than hand-
  tuning penalty constants, preventing under- or over-regularized meta-models.
* **Sources:** David J. C. MacKay, *Bayesian Interpolation*, Neural Computation
  4(3), 1992, pages 415 to 447, DOI 10.1162/neco.1992.4.3.415.
* **Clean-room note:** Uses the published effective-number-of-parameters
  evidence iteration, written independently in Java over linearized ranking
  lift regressions.
* **Settings:** `m6.evidence.max_outer_iters` (default 20, limits 5 to 60),
  `m6.evidence.alpha_min` (default 0.01, limits 0.001 to 0.50).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Keeps
  meta-model regularization self-calibrated as forum data grows.
* **Tests:** chooses stronger regularization on noisy small datasets and
  lighter regularization on large clean datasets.
* **Verified:** 2026-12-03.

### M6.9 Deviance information complexity check

* **Origin:** paper-inspired (Spiegelhalter et al. 2002).
* **What it does:** Tracks effective parameter count ($p_D$) alongside
  posterior deviance so unnecessarily complex hierarchical models do not win
  over simpler models with identical predictive fit.
* **Sources:** David J. Spiegelhalter, Nicola G. Best, Bradley P. Carlin, and
  Angelika van der Linde, *Bayesian measures of model complexity and fit*,
  Journal of the Royal Statistical Society: Series B 64(4), 2002, pages 583 to
  639, DOI 10.1111/1467-9868.00353.
* **Clean-room note:** Uses the published deviance-plus-effective-complexity
  criterion, computed independently in Java from stored posterior draws.
* **Settings:** `m6.dic.min_delta` (default 2.0, limits 1.0 to 10.0),
  `m6.dic.max_effective_params` (default 100.0, limits 10.0 to 500.0).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Keeps
  hierarchical tuning models compact and interpretable.
* **Tests:** adding 10 irrelevant noise parameters worsens DIC even if raw
  training log-likelihood nudges upward.
* **Verified:** 2026-12-03.

### M6.10 Posterior predictive discrepancy audit

* **Origin:** paper-inspired (Gelman, Meng & Stern 1996).
* **What it does:** Simulates replicated datasets from the fitted posterior
  and checks whether observed forum metrics (zero-click ratios, tail click
  skew, variance) fall inside the replicated distribution, halting promotion
  evidence when a model is visibly misspecified.
* **Sources:** Andrew Gelman, Xiao-Li Meng, and Hal Stern, *Posterior
  Predictive Assessment of Model Fitness via Realized Discrepancies*,
  Statistica Sinica 6(4), 1996, pages 733 to 760
  (https://www3.stat.sinica.edu.tw/statistica/oldpdf/A6n41.pdf).
* **Clean-room note:** Uses the published posterior-predictive p-value
  discrepancy check, implemented independently in Java with seeded replications
  over first-party metric distributions.
* **Settings:** `m6.ppc.replications` (default 500, limits 100 to 2000),
  `m6.ppc.extreme_tail_alpha` (default 0.02, limits 0.005 to 0.10).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Catches
  broken distributional assumptions before they corrupt tuning decisions.
* **Tests:** a Gaussian model fitted to heavily bimodal data fails the
  posterior predictive discrepancy tail check while a well-specified model
  passes cleanly.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m6.<number>` (for example
  `methods.m6.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` posterior runtime
  (p50 and p95), R-hat failures, Pareto-$k$ warnings, model rejection counts,
  and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
