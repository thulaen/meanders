# Family M3: search

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

M3 proposes new settings and weights for the methods in the catalog. It is
the autotuner's search layer (ADR-0020: fully automatic, with the owner
informed after the fact). M3 and M4 are peers. M3 acts on settings, and M4
acts on traffic and placements. M1 limits what M3 may propose, M2 decides
whether its evidence is strong enough, and M5 times its runs.

Meta-algorithms control settings and actions. They are not scored link
methods, so they have no weights and no ADR-0017 weight table. M3 searches
only inside the bounds that M1.1 defines. It can never propose a weight of
zero, one outside its floor and ceiling, or the switching off of a method
(ADR-0017). Eight methods (M3.1, M3.2, M3.3, M3.5, M3.6, M3.8, M3.9, M3.10) are paper-inspired,
implemented clean-room in Java from the published idea only. Two (M3.4, M3.7)
are design records.

The 0.95 nDCG@10 target in M3.2 applies once the labeled set reaches its
minimum size (Appendix A). Until then M3.2 reports scores without a pass or
fail.

## What M3 may not do

* M3 never changes a setting outside M1.1 bounds or by more than the M1.2
  step limit.
* M3 never promotes its own result. M4.7 and the release gates decide that.
* M3 never trains on or tunes against agent labels that failed M2.10.

## Methods

### M3.1 Tree-structured Parzen search

* **Origin:** paper-inspired.
* **What it does:** Proposes new settings and weights by modeling which past
  trials did well and which did poorly, and sampling where the good ones are
  denser. It runs weekly, with random search as the baseline to compare
  against.
* **Sources:** James Bergstra, Rémi Bardenet, Yoshua Bengio and Balázs Kégl,
  "Algorithms for hyper-parameter optimization", *Advances in Neural
  Information Processing Systems 24* (NIPS 2011), pages 2546 to 2554
  ([proceedings](https://papers.nips.cc/paper/4443-algorithms-for-hyper-parameter-optimization)).
* **Clean-room note:** The published idea is two density estimates over good
  and poor trials, with the next trial picked by their ratio. Meanders writes
  its own estimator and its own handling of bounded and stepped settings.
* **Settings:** `search.tpe.trials_per_cycle` (default 40, limits 10 to 500),
  `search.tpe.good_fraction` (default 0.25, limits 0.1 to 0.5),
  `search.tpe.startup_trials` (default 20 random, limits 5 to 100).
* **Weight:** none (rule).
* **Tests:** on a known test function it beats random search in a fixed
  number of trials; every proposal lies inside M1.1 bounds; a fixed seed
  repeats the trials.
* **Verified:** 2026-12-02.

### M3.2 Held-out evaluation

* **Origin:** paper-inspired.
* **What it does:** Splits off held-out data and scores nDCG@10 and Precision
  @6 for every candidate setting. It reports the scores against the ADR-0003
  floor and against the current champion.
* **Sources:** Kalervo Järvelin and Jaana Kekäläinen, "Cumulated gain-based
  evaluation of IR techniques", *ACM Transactions on Information Systems*
  20(4), 2002, pages 422 to 446
  ([DOI](https://doi.org/10.1145/582415.582418)).
* **Clean-room note:** The published idea is a rank-discounted gain measure.
  Meanders uses its own gain scale from the owner's labels and its own
  held-out split rule (split by source post, never by single link).
* **Settings:** `search.eval.holdout_fraction` (default 0.2, limits 0.1 to
  0.4), `search.eval.target_ndcg` (default 0.95, limits 0.5 to 1.0).
* **Weight:** none (rule).
* **Tests:** a perfect ranking scores 1.0; the split never puts links of one
  source post on both sides; below the labeled-set minimum the report has no
  pass or fail.
* **Verified:** 2026-12-02.

### M3.3 Successive halving

* **Origin:** paper-inspired.
* **What it does:** Stops weak trials early by giving every trial a small
  budget and repeatedly keeping the best half, so more of the budget goes to
  the promising ones.
* **Sources:** Kevin Jamieson and Ameet Talwalkar, "Non-stochastic best arm
  identification and hyperparameter optimization", *Proceedings of the 19th
  International Conference on Artificial Intelligence and Statistics*, PMLR
  51, 2016, pages 240 to 248
  ([proceedings](https://proceedings.mlr.press/v51/jamieson16.html)); Lisha
  Li, Kevin Jamieson, Giulia DeSalvo, Afshin Rostamizadeh and Ameet
  Talwalkar, "Hyperband: a novel bandit-based approach to hyperparameter
  optimization", *Journal of Machine Learning Research* 18(185), 2018, pages
  1 to 52 ([paper](https://jmlr.org/papers/v18/16-558.html)).
* **Clean-room note:** The published idea is to halve the field at fixed
  budget steps. Meanders uses its own budget unit (held-out sample share) and
  its own rounding.
* **Settings:** `search.halving.rate` (default 2, limits 2 to 4),
  `search.halving.min_budget` (default 0.1 of the held-out set, limits 0.02 to
  0.5).
* **Weight:** none (rule).
* **Tests:** with a known best trial it survives to the end; the total budget
  never exceeds the cycle budget.
* **Verified:** 2026-12-02.

### M3.4 Warm start

* **Origin:** design record (Appendix A, brief profiles).
* **What it does:** Starts the search from the max search budget preset and from the best
  results of earlier cycles, not from random points, so early cycles do not
  waste trials.
* **Sources:** Appendix A (M3.4 scope row); the handoff brief (profiles).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `search.warm.history_cycles` (default 12, limits 0 to 104),
  `search.warm.profile` (default "max_search_budget", values "max_search_budget" and "none").
* **Weight:** none (rule).
* **Tests:** the first trials of a cycle include the profile and the best past
  settings; with `history_cycles` 0 only the profile is used.
* **Verified:** 2026-12-02.

### M3.5 Coordinate search

* **Origin:** paper-inspired.
* **What it does:** Changes one setting family at a time and keeps the others
  fixed, so a result can be traced to the family that caused it.
* **Sources:** Stephen J. Wright, "Coordinate descent algorithms",
  *Mathematical Programming* 151(1), 2015, pages 3 to 34
  ([DOI](https://doi.org/10.1007/s10107-015-0892-3)).
* **Clean-room note:** The published idea is to optimize along one coordinate
  at a time. Meanders defines its own coordinates (setting families) and its
  own cycle order, set by M5.1.
* **Settings:** `search.coord.order` (default "by last gain", values "by last
  gain" and "round robin").
* **Weight:** none (rule).
* **Tests:** within a trial only the chosen family differs from the champion;
  every family is visited within a full round.
* **Verified:** 2026-12-02.

### M3.6 Multi-objective search

* **Origin:** paper-inspired.
* **What it does:** Balances several goals at once (clicks, impressions,
  engagement and accept rate) by keeping the trials that no other trial beats
  on all goals, then picking among them by the owner's goal order.
* **Sources:** Kalyanmoy Deb, Amrit Pratap, Sameer Agarwal and T. Meyarivan,
  "A fast and elitist multiobjective genetic algorithm: NSGA-II", *IEEE
  Transactions on Evolutionary Computation* 6(2), 2002, pages 182 to 197
  ([DOI](https://doi.org/10.1109/4235.996017)).
* **Clean-room note:** The published idea is non-dominated sorting with a
  crowding measure. Meanders uses only the non-domination idea and its own
  tie rule, and does not use the genetic operators.
* **Settings:** `search.moo.objectives` (default "clicks,impressions,
  engagement,accept_rate"), `search.moo.pick_rule` (default "accept rate
  first", values "accept rate first" and "equal").
* **Weight:** none (rule).
* **Tests:** a trial worse on every goal is dropped; a trial better on one
  goal and worse on another is kept.
* **Verified:** 2026-12-02.

### M3.7 Constraint-aware search

* **Origin:** design record (Appendix A, M1.1).
* **What it does:** Searches only inside the bounds from M1.1 and the step
  limit from M1.2. M1.1 defines the bounds and M3.7 keeps the search inside
  them.
* **Sources:** Appendix A (M3.7 scope row); M1.1; M1.2.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** none of its own; it reads the bounds from M1.1.
* **Weight:** none (rule).
* **Tests:** no proposal is outside the bounds or step limit; a proposal that
  would be outside is clamped and the clamp is recorded.
* **Verified:** 2026-12-02.

### M3.8 Weight regularization

* **Origin:** paper-inspired.
* **What it does:** Pulls proposed weights toward safe defaults, so the
  search does not chase noise. The pull is stronger when the evidence is
  weaker.
* **Sources:** Robert Tibshirani, "Regression shrinkage and selection via the
  lasso", *Journal of the Royal Statistical Society: Series B* 58(1), 1996,
  pages 267 to 288
  ([DOI](https://doi.org/10.1111/j.2517-6161.1996.tb02080.x)).
* **Clean-room note:** The published idea is a penalty that shrinks
  coefficients. Meanders shrinks toward the family's default weights and
  never toward zero (ADR-0017), so the sparsity effect of the paper is not
  used.
* **Settings:** `search.reg.strength` (default 0.1, limits 0.0 to 1.0).
* **Weight:** none (rule).
* **Tests:** with no data the weights equal the defaults; with strong data
  they move; no weight reaches its floor because of the pull alone.
* **Verified:** 2026-12-02.

### M3.9 Threshold calibration

* **Origin:** paper-inspired.
* **What it does:** Tunes score thresholds and calibrates scores so that a
  score of 0.8 means roughly an 80 percent chance that the owner accepts.
* **Sources:** Chuan Guo, Geoff Pleiss, Yu Sun and Kilian Q. Weinberger, "On
  calibration of modern neural networks", *Proceedings of the 34th
  International Conference on Machine Learning*, PMLR 70, 2017, pages 1321 to
  1330 ([proceedings](https://proceedings.mlr.press/v70/guo17a.html)).
* **Clean-room note:** The published idea is a single scaling value fit on
  held-out data. Meanders fits its own scaling on its own held-out decisions
  and checks it with its own error measure.
* **Settings:** `search.calib.bins` (default 10, limits 5 to 30),
  `search.calib.max_error` (default 0.05, limits 0.01 to 0.2).
* **Weight:** none (rule).
* **Tests:** an overconfident score set is pulled toward the observed rate;
  a calibrated set stays unchanged; error above the limit raises an alert.
* **Verified:** 2026-12-02.

### M3.10 Feature selection

* **Origin:** paper-inspired.
* **What it does:** Adds and drops model features in the ranking and search
  models. It never switches a method off (ADR-0017); it only chooses which
  features a model reads.
* **Sources:** Isabelle Guyon and André Elisseeff, "An introduction to
  variable and feature selection", *Journal of Machine Learning Research* 3,
  2003, pages 1157 to 1182
  ([paper](https://www.jmlr.org/papers/v3/guyon03a.html)).
* **Clean-room note:** The published idea is to rank features by usefulness
  and test subsets. Meanders uses its own tests on the held-out set and keeps
  every feature that the L13.10 contract marks as required.
* **Settings:** `search.features.min_gain` (default 0.002 nDCG@10, limits
  0.0005 to 0.02).
* **Weight:** none (rule).
* **Tests:** a feature with no effect is dropped; a required feature is never
  dropped; dropping a feature never switches off a method.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m3.<number>` (for example
  `methods.m3.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed.
* **Telemetry:** each method reports the number of trials, the duration (p50
  and p95), the best held-out nDCG@10 and Precision@6, and the number of
  proposals clamped by M1.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Search cadence.** Is weekly the right default for offline tuning?
   Recommendation: yes, with M5.4 allowed to skip busy weeks.
2. **Goal order.** Is "accept rate first" the right way to pick among
   trade-offs? Recommendation: yes, because the owner's accept decision is the
   strongest label (ADR-0003).
3. **Calibration error.** Is 0.05 the right limit for calibration error?
   Recommendation: start there and let M3.9 report against it.
