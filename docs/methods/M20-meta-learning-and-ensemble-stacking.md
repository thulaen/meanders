# Family M20: meta-learning and ensemble stacking (meta-algorithm, M3 Search layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M3 Search (peer of M4 Allocation; gated by M2 Evidence; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This mathematical meta-algorithm family coordinates all 70 method families
into one coherent, self-improving autopilot ensemble. Using cross-validated
stacked generalization (Super Learner), online Hedge / exponentially weighted
expert aggregation, Gaussian-process Bayesian optimization (EGO / Expected
Improvement), Tree-structured Parzen surrogate blending, bagged and boosted
meta-learners, and fast gradient-based few-shot warm-starts (MAML-style
meta-initialization), it tunes Meanders' entire 700-method engine smoothly
within ADR-0017 bounded weight floors and ceilings.

All ten methods are paper-inspired from foundational peer-reviewed ensemble-
learning, online-aggregation, and hyperparameter-optimization literature and
implemented clean-room in Java (Apache Commons Statistics and Numbers for
distributions; Hipparchus strictly for Cholesky/matrix solvers; Tribuo and
XGBoost4J per ADR-0036, Gap 237 / ADR-0097).
Under the two-speed execution architecture (ADR-0091, Part 34), out-of-fold
stacking fits, Gaussian-process surrogates, and meta-warm-starts compute during
`Heavy-JVM` weekly search cycles and publish immutable versioned weight tables
to PostgreSQL.

## Weight balance (ADR-0017, ADR-0091)

Every method in M20 has a proposed starting weight, floor, ceiling, and share
cap inside the M20 meta-learning ensemble. Starting weights sum to 1.00 across
all ten methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10). M1
guardrails always veto any stacked or proposed weight violating hard bounds.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M20.1 | Cross-validated Super Learner stacking | Paper-inspired (van der Laan et al. 2007) | 0.12 | 0.04 | 0.22 | 0.26 |
| M20.2 | Online Hedge multiplicative expert weights | Paper-inspired (Freund & Schapire 1997) | 0.12 | 0.04 | 0.22 | 0.26 |
| M20.3 | Practical GP Bayesian optimization | Paper-inspired (Snoek et al. 2012) | 0.11 | 0.04 | 0.20 | 0.24 |
| M20.4 | Efficient Global Optimization (EGO EI) | Paper-inspired (Jones et al. 1998) | 0.11 | 0.04 | 0.20 | 0.24 |
| M20.5 | Multi-level out-of-fold stacked meta-model | Paper-inspired (Wolpert 1992) | 0.10 | 0.03 | 0.18 | 0.22 |
| M20.6 | Exponentially weighted average forecaster | Paper-inspired (Cesa-Bianchi & Lugosi 2006) | 0.10 | 0.03 | 0.18 | 0.22 |
| M20.7 | TPE density-ratio surrogate ensemble | Paper-inspired (Bergstra et al. 2011) | 0.09 | 0.03 | 0.17 | 0.21 |
| M20.8 | Bootstrap-aggregated meta-predictor | Paper-inspired (Breiman 1996) | 0.09 | 0.03 | 0.17 | 0.21 |
| M20.9 | Gradient-boosted meta-feature scorer | Paper-inspired (Friedman 2001) | 0.08 | 0.03 | 0.16 | 0.20 |
| M20.10 | Few-shot meta-initialized section warm-start | Paper-inspired (Finn et al. 2017) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M20.1 Cross-validated Super Learner stacking

* **Origin:** paper-inspired (van der Laan, Polley & Hubbard 2007).
* **What it does:** Combines all 70 method families' out-of-fold predictions
  via bounded non-negative convex regression (constrained inside M1.1 floors
  and ceilings via M16.1) to achieve asymptotic oracle performance at least as
  good as the single best constituent family.
* **Sources:** Mark J. van der Laan, Eric C. Polley, and Alan E. Hubbard,
  *Super Learner*, Statistical Applications in Genetics and Molecular Biology
  6(1), 2007, article 25, DOI 10.2202/1544-6115.1309.
* **Clean-room note:** Uses the published V-fold cross-validated convex
  combination meta-learner projected strictly onto ADR-0017 positive floor
  simplexes in Java during `Heavy-JVM`.
* **Settings:** `m20.sl.cv_folds` (default 5, limits 3 to 10),
  `m20.sl.min_oof_samples` (default 100, limits 30 to 1000).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Flagship
  theoretically grounded combiner across all 70 families.
* **Tests:** Super Learner out-of-fold loss matches or beats the best single
  base learner while keeping every family above its positive floor.
* **Verified:** 2026-12-03.

### M20.2 Online Hedge multiplicative expert weights

* **Origin:** paper-inspired (Freund & Schapire 1997).
* **What it does:** Treats each scoring family as an online expert whose weight
  updates multiplicatively after every verified outcome batch according to its
  realized loss, clipped strictly inside `[floor, ceiling]` so no expert ever
  zeros out.
* **Sources:** Yoav Freund and Robert E. Schapire, *A Decision-Theoretic
  Generalization of On-Line Learning and an Application to Boosting*, Journal
  of Computer and System Sciences 55(1), 1997, pages 119 to 139, DOI
  10.1006/jcss.1997.1504.
* **Clean-room note:** Uses the published Hedge exponential loss weighting
  coupled with M16.1 bounded simplex projection in Java.
* **Settings:** `m20.hedge.eta` (default 0.15, limits 0.02 to 0.60),
  `m20.hedge.loss_clip` (default 1.0, limits 0.2 to 5.0).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Clean,
  regret-bounded online weight adaptation between weekly offline searches.
* **Tests:** consistently lower-loss experts gain weight smoothly while higher-
  loss experts settle gently at their positive floor without zeroing.
* **Verified:** 2026-12-03.

### M20.3 Practical GP Bayesian optimization

* **Origin:** paper-inspired (Snoek, Larochelle & Adams 2012).
* **What it does:** Fits a Matérn-5/2 Gaussian Process surrogate with ARD
  length-scales over low-dimensional family-level weight subspaces during
  `Heavy-JVM` to optimize expensive held-out evaluations in Java (giving
  Meanders Optuna-class Bayesian search with zero Python).
* **Sources:** Jasper Snoek, Hugo Larochelle, and Ryan P. Adams, *Practical
  Bayesian Optimization of Machine Learning Algorithms*, Advances in Neural
  Information Processing Systems 25 (NeurIPS 2012), pages 2951 to 2959, DOI
  10.48550/arXiv.1206.2944.
* **Clean-room note:** Uses the published Matérn-5/2 GP kernel and integrated
  acquisition framing implemented independently in pure Java (Hipparchus
  Cholesky).
* **Settings:** `m20.gpbo.jitter` (default 0.0001, limits 0.000001 to 0.01),
  `m20.gpbo.acq_restarts` (default 20, limits 5 to 100).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Pure-Java
  sample-efficient Bayesian optimizer for smooth continuous tuning blocks.
* **Tests:** finds the global optimum of a synthetic 3D Branin-like function
  in fewer trials than random search with deterministic fixed seed.
* **Verified:** 2026-12-03.

### M20.4 Efficient Global Optimization (EGO EI)

* **Origin:** paper-inspired (Jones, Schonlau & Welch 1998).
* **What it does:** Maximizes analytical Expected Improvement (EI) over the
  current incumbent champion using closed-form Gaussian CDF/PDF evaluations to
  balance local refinement around good weights against exploring uncertain
  regions.
* **Sources:** Donald R. Jones, Matthias Schonlau, and William J. Welch,
  *Efficient Global Optimization of Expensive Black-Box Functions*, Journal of
  Global Optimization 13(4), 1998, pages 455 to 492, DOI
  10.1023/A:1008306431147.
* **Clean-room note:** Uses the published Expected Improvement acquisition
  formula with Apache Commons Statistics normal distribution evaluations in
  Java (ADR-0036).
* **Settings:** `m20.ego.xi_explore` (default 0.01, limits 0.00 to 0.15),
  `m20.ego.init_lhs_points` (default 15, limits 5 to 60).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Proven
  closed-form acquisition criterion for black-box SEO evaluation loops.
* **Tests:** EI is strictly positive in high-uncertainty unexplored regions and
  approaches zero at already evaluated suboptimal points.
* **Verified:** 2026-12-03.

### M20.5 Multi-level out-of-fold stacked meta-model

* **Origin:** paper-inspired (Wolpert 1992).
* **What it does:** Trains level-1 meta-predictors strictly on source-post-
  grouped out-of-fold predictions from level-0 families so stacking never leaks
  in-sample overfitting from flexible tree/embedding models into final blend
  weights.
* **Sources:** David H. Wolpert, *Stacked generalization*, Neural Networks
  5(2), 1992, pages 241 to 259, DOI 10.1016/S0893-6080(05)80023-1.
* **Clean-room note:** Uses the published out-of-fold cross-level stacking
  discipline with thread-grouped splits in Java.
* **Settings:** `m20.stack.group_folds` (default 5, limits 3 to 10),
  `m20.stack.meta_l2` (default 1.0, limits 0.05 to 20.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Prevents
  complex models from hijacking ensemble weights via in-sample memorization.
* **Tests:** an intentionally overfitted level-0 learner receives minimal out-
  of-fold weight compared to a generalizing learner; no thread spans two folds.
* **Verified:** 2026-12-03.

### M20.6 Exponentially weighted average forecaster

* **Origin:** paper-inspired (Cesa-Bianchi & Lugosi 2006).
* **What it does:** Applies self-tuning doubling-trick learning rates to
  online expert aggregation across shifting seasonal regimes, guaranteeing
  sub-linear regret relative to the best hindsight family mixture without
  requiring advance knowledge of horizon length.
* **Sources:** Nicolo Cesa-Bianchi and Gabor Lugosi, *Prediction, Learning,
  and Games*, Cambridge University Press, 2006, DOI 10.1017/CBO9780511546921.
* **Clean-room note:** Uses the published adaptive-rate exponentially weighted
  average forecaster with fixed-share mixing floor in Java.
* **Settings:** `m20.ewa.fixed_share_alpha` (default 0.05, limits 0.01 to
  0.20), `m20.ewa.loss_scale` (default 1.0, limits 0.1 to 5.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Tracks
  shifting best-expert sequences smoothly across seasonal SEO transitions.
* **Tests:** fixed-share EWA tracks a mid-year expert switch cleanly with
  strictly lower tracking regret than non-mixing aggregation.
* **Verified:** 2026-12-03.

### M20.7 TPE density-ratio surrogate ensemble

* **Origin:** paper-inspired (Bergstra et al. 2011).
* **What it does:** Combines multivariate kernel density estimators over top-
  performing versus weak historical trials across mixed discrete/continuous
  settings (extending M3.1 with multi-cycle surrogate blending inside the M20
  meta-search portfolio).
* **Sources:** James Bergstra, Remi Bardenet, Yoshua Bengio, and Balazs Kegl,
  *Algorithms for Hyper-Parameter Optimization*, Advances in Neural Information
  Processing Systems 24 (NeurIPS 2011), pages 2546 to 2554
  (https://proceedings.neurips.cc/paper_files/paper/2011/file/86e8f7ab32cfd12577bc2619bc635690-Paper.pdf).
* **Clean-room note:** Uses the published good-vs-bad density ratio acquisition
  over bounded discrete and continuous setting spaces implemented in pure Java.
* **Settings:** `m20.tpe.quantile_gamma` (default 0.20, limits 0.10 to 0.40),
  `m20.tpe.prior_weight` (default 1.0, limits 0.2 to 5.0).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Excels on
  high-dimensional mixed discrete/continuous setting spaces where GPs slow down.
* **Tests:** beats random search on a mixed discrete-continuous synthetic
  objective inside M1.1 bounds with fixed seed determinism.
* **Verified:** 2026-12-03.

### M20.8 Bootstrap-aggregated meta-predictor

* **Origin:** paper-inspired (Breiman 1996).
* **What it does:** Trains a seeded ensemble of bootstrapped meta-regressors
  over historical tuning cycles to cut prediction variance when forecasting
  which weight adjustments will generalize to unseen forum sections.
* **Sources:** Leo Breiman, *Bagging Predictors*, Machine Learning 24(2),
  1996, pages 123 to 140, DOI 10.1007/BF00058655.
* **Clean-room note:** Uses the published bootstrap-aggregation averaging
  ensemble with out-of-bag error estimation in Java (Tribuo).
* **Settings:** `m20.bag.num_models` (default 25, limits 10 to 100),
  `m20.bag.sample_fraction` (default 0.80, limits 0.50 to 1.00).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Dampens
  variance in noisy small-cycle meta-surrogates.
* **Tests:** bagged surrogate shows strictly lower out-of-bag variance than a
  single unbagged tree on noisy tuning logs.
* **Verified:** 2026-12-03.

### M20.9 Gradient-boosted meta-feature scorer

* **Origin:** paper-inspired (Friedman 2001).
* **What it does:** Fits shallow shrinkage-regularized gradient-boosted trees
  (XGBoost4J, ADR-0018) mapping section meta-features (post count, thread
  length, decay rate, competition density) to expected gain per candidate
  weight shift so M3 starts in promising regions.
* **Sources:** Jerome H. Friedman, *Greedy Function Approximation: A Gradient
  Boosting Machine*, The Annals of Statistics 29(5), 2001, pages 1189 to 1232,
  DOI 10.1214/aos/1013203451.
* **Clean-room note:** Uses the published stagewise additive shrinkage
  boosting principle implemented with XGBoost4J over section meta-features
  during `Heavy-JVM`.
* **Settings:** `m20.gbdt.max_depth` (default 4, limits 2 to 6),
  `m20.gbdt.learning_rate` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Captures
  nonlinear interactions between forum section traits and optimal settings.
* **Tests:** ranks promising weight proposals ahead of poor proposals on held-
  out section meta-features above baseline MSE.
* **Verified:** 2026-12-03.

### M20.10 Few-shot meta-initialized section warm-start

* **Origin:** paper-inspired (Finn, Abbeel & Levine 2017).
* **What it does:** Learns a shared cross-section base initialization vector
  across all mature forum sections during `Heavy-JVM` so a brand-new or quiet
  forum section adapts rapidly inside just a few tuning steps without starting
  blind or overfitting its first few clicks.
* **Sources:** Chelsea Finn, Pieter Abbeel, and Sergey Levine, *Model-Agnostic
  Meta-Learning for Fast Adaptation of Deep Networks*, Proceedings of ICML
  2017, PMLR 70, pages 1126 to 1135, DOI 10.48550/arXiv.1703.03400.
* **Clean-room note:** Uses the published first-order few-shot meta-
  initialization concept (Reptile/FOMAML-style inner-outer updates) applied
  strictly to bounded Java weight simplexes rather than deep neural nets.
* **Settings:** `m20.maml.inner_steps` (default 3, limits 1 to 10),
  `m20.maml.outer_step` (default 0.10, limits 0.01 to 0.40).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Gives new
  forum categories fast, safe cold-start weight adaptation from day one.
* **Tests:** on a held-out synthetic section with 10 samples, meta-initialized
  weights converge faster in 3 inner steps than uninformative uniform starts.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m20.<number>` (for example
  `methods.m20.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` meta-fit runtime (p50
  and p95), Super Learner out-of-fold gain, Hedge regret bound, GP acquisition
  improvement, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
