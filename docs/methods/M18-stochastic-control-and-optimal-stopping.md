# Family M18: stochastic control and optimal stopping (meta-algorithm, M4 Allocation layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M4 Allocation (peer of M3 Search; gated by M2 Evidence; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This mathematical meta-algorithm family governs sequential decision timing,
experiment stopping rules, and multi-period budget pacing across Meanders'
allocation engine. Using Bellman dynamic programming, Wald Sequential
Probability Ratio Tests (SPRT), Chow-Robbins-Siegmund optimal stopping,
Robbins-Monro and Polyak-Juditsky averaged stochastic approximation, Kiefer-
Wolfowitz derivative-free tracking, Markov Decision Processes, Gittins dynamic
allocation indices, and Whittle restless bandits, it stops clear winners or
losers early without peeking inflation and paces link budgets optimally across
seasons.

All ten methods are paper-inspired from foundational peer-reviewed stochastic-
control and sequential-analysis literature and implemented clean-room in Java
(Hipparchus, ADR-0018). Under the two-speed execution architecture (ADR-0091,
Part 34), MDP value iterations and Whittle index tables compute during
`Heavy-JVM`, while SPRT stopping boundaries and Robbins-Monro pacing updates
evaluate in microseconds live.

## Weight balance (ADR-0017, ADR-0091)

Every method in M18 has a proposed starting weight, floor, ceiling, and share
cap inside the M18 stochastic-control ensemble. Starting weights sum to 1.00
across all ten methods; no method can be set to zero or switched off by an
agent or meta-algorithm (only the owner may disable a method for safety via
M1.10). M1 guardrails always veto any early-stop or pacing change violating
safety bounds.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M18.1 | Wald sequential probability ratio stopping | Paper-inspired (Wald 1945) | 0.12 | 0.04 | 0.22 | 0.26 |
| M18.2 | Bellman dynamic-programming budget pacing | Paper-inspired (Bellman 1957) | 0.12 | 0.04 | 0.22 | 0.26 |
| M18.3 | Robbins-Monro stochastic step tracker | Paper-inspired (Robbins & Monro 1951) | 0.11 | 0.04 | 0.20 | 0.24 |
| M18.4 | Polyak-Juditsky averaged step acceleration | Paper-inspired (Polyak & Juditsky 1992) | 0.11 | 0.04 | 0.20 | 0.24 |
| M18.5 | Discounted finite-state MDP allocator | Paper-inspired (Puterman 1994) | 0.10 | 0.03 | 0.18 | 0.22 |
| M18.6 | Whittle restless-bandit priority index | Paper-inspired (Whittle 1988) | 0.10 | 0.03 | 0.18 | 0.22 |
| M18.7 | Gittins dynamic allocation index | Paper-inspired (Gittins 1979) | 0.09 | 0.03 | 0.17 | 0.21 |
| M18.8 | Optimal stopping horizon threshold | Paper-inspired (Chow et al. 1971) | 0.09 | 0.03 | 0.17 | 0.21 |
| M18.9 | Approximate dynamic rollout pacing | Paper-inspired (Bertsekas 2012) | 0.08 | 0.03 | 0.16 | 0.20 |
| M18.10 | Kiefer-Wolfowitz noisy finite-diff tuner | Paper-inspired (Kiefer & Wolfowitz 1952) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M18.1 Wald sequential probability ratio stopping

* **Origin:** paper-inspired (Wald 1945).
* **What it does:** Continuously tests challenger vs. champion cumulative
  log-likelihood ratios against exact Wald upper and lower boundaries so
  clearly failing challengers halt immediately and clearly winning challengers
  advance cleanly without peeking-induced false positives.
* **Sources:** A. Wald, *Sequential Tests of Statistical Hypotheses*, The
  Annals of Mathematical Statistics 16(2), 1945, pages 117 to 186, DOI
  10.1214/aoms/1177731118.
* **Clean-room note:** Uses the published sequential log-likelihood ratio
  decision boundaries derived from target Type-I and Type-II error rates,
  written independently in Java with finite-horizon truncation.
* **Settings:** `m18.sprt.alpha` (default 0.05, limits 0.005 to 0.15),
  `m18.sprt.beta` (default 0.10, limits 0.01 to 0.25).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Primary
  peeking-safe sequential stopping engine for live allocation tests.
* **Tests:** empirical Type-I and Type-II error rates under continuous daily
  peeking stay within `m18.sprt.alpha` and `m18.sprt.beta`.
* **Verified:** 2026-12-03.

### M18.2 Bellman dynamic-programming budget pacing

* **Origin:** paper-inspired (Bellman 1957).
* **What it does:** Solves finite-horizon backward induction over remaining
  days and remaining link-velocity quota (L11) inside each weekly/monthly cycle
  so placement slots are saved for high-value opportunities rather than spent
  early on mediocre posts.
* **Sources:** Richard Bellman, *Dynamic Programming*, Princeton University
  Press, 1957, ISBN 978-0691079516.
* **Clean-room note:** Uses the published backward Bellman optimality equation
  over discrete remaining-quota x remaining-day grids in Java during
  `Heavy-JVM`.
* **Settings:** `m18.bellman.horizon_days` (default 30, limits 7 to 90),
  `m18.bellman.reserve_quantile` (default 0.75, limits 0.50 to 0.95).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Raises
  average quality per placed link under strict L11 pacing limits.
* **Tests:** achieves strictly higher total reward than greedy first-come-
  first-served pacing on stochastic arriving candidate streams.
* **Verified:** 2026-12-03.

### M18.3 Robbins-Monro stochastic step tracker

* **Origin:** paper-inspired (Robbins & Monro 1951).
* **What it does:** Tracks target acceptance rate or pacing utilization online
  using diminishing square-summable step sizes ($\sum a_t = \infty$,
  $\sum a_t^2 < \infty$) so threshold controllers converge cleanly despite noisy
  daily owner feedback.
* **Sources:** Herbert Robbins and Sutton Monro, *A Stochastic Approximation
  Method*, The Annals of Mathematical Statistics 22(3), 1951, pages 400 to 407,
  DOI 10.1214/aoms/1177729586.
* **Clean-room note:** Uses the published stochastic root-finding recurrence
  clamped inside M1.1 bounds in Java.
* **Settings:** `m18.rm.step_c` (default 0.25, limits 0.05 to 1.00),
  `m18.rm.decay_power` (default 0.75, limits 0.55 to 1.00).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Smooth,
  mathematically convergent online pacing controller.
* **Tests:** converges to the true root of a noisy monotone acceptance curve
  with shrinking variance across rounds.
* **Verified:** 2026-12-03.

### M18.4 Polyak-Juditsky averaged step acceleration

* **Origin:** paper-inspired (Polyak & Juditsky 1992).
* **What it does:** Maintains a running suffix average of M18.3 stochastic
  iterates with slower step-size decay so control parameters achieve optimal
  asymptotic variance without brittle manual step-size tuning.
* **Sources:** B. T. Polyak and A. B. Juditsky, *Acceleration of Stochastic
  Approximation by Averaging*, SIAM Journal on Control and Optimization 30(4),
  1992, pages 838 to 855, DOI 10.1137/0330046.
* **Clean-room note:** Uses the published iterate-averaging estimator over
  bounded stochastic approximation updates in Java.
* **Settings:** `m18.pj.burnin_steps` (default 10, limits 3 to 100),
  `m18.pj.step_power` (default 0.65, limits 0.51 to 0.85).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Cuts
  estimation jitter in online allocation threshold controllers.
* **Tests:** averaged iterate shows strictly lower MSE than unaveraged last
  iterate on a noisy linear-feedback control benchmark.
* **Verified:** 2026-12-03.

### M18.5 Discounted finite-state MDP allocator

* **Origin:** paper-inspired (Puterman 1994).
* **What it does:** Models each topic cluster's lifecycle state (cold, growing,
  holding, maturing, saturated) as a compact Markov Decision Process and solves
  policy iteration during `Heavy-JVM` to allocate link-support attention where
  long-term discounted visibility gain is highest.
* **Sources:** Martin L. Puterman, *Markov Decision Processes: Discrete
  Stochastic Dynamic Programming*, John Wiley & Sons, 1994, DOI
  10.1002/9780470316887.
* **Clean-room note:** Uses the published discounted policy-iteration algorithm
  over discrete cluster lifecycle states with positive floor exploration in
  Java.
* **Settings:** `m18.mdp.discount_gamma` (default 0.92, limits 0.70 to 0.99),
  `m18.mdp.policy_iters` (default 50, limits 10 to 200).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Aligns
  short-term placement budgets with multi-quarter cluster growth.
* **Tests:** policy iteration converges to exact optimal value function on a
  5-state synthetic cluster MDP within tolerance.
* **Verified:** 2026-12-03.

### M18.6 Whittle restless-bandit priority index

* **Origin:** paper-inspired (Whittle 1988).
* **What it does:** Assigns a Lagrangian subsidy priority index to every
  monitored topic group whose search visibility drifts even while untouched
  ("restless" arms), prioritizing limited review and linking slots toward
  groups with the highest marginal rescue payoff.
* **Sources:** P. Whittle, *Restless Bandits: Activity Allocation in a Changing
  World*, Journal of Applied Probability 25(A), 1988, pages 287 to 298, DOI
  10.2307/3214163.
* **Clean-room note:** Uses the published Whittle index relaxation computed
  via binary search on single-arm subsidy indifference in Java during
  `Heavy-JVM`.
* **Settings:** `m18.whittle.discount_beta` (default 0.95, limits 0.80 to
  0.99), `m18.whittle.bisect_steps` (default 25, limits 10 to 50).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Ideal for
  deciding which decaying or rising topic groups need attention right now.
* **Tests:** a rapidly decaying high-traffic cluster earns a strictly higher
  Whittle index than an already stable low-decay cluster.
* **Verified:** 2026-12-03.

### M18.7 Gittins dynamic allocation index

* **Origin:** paper-inspired (Gittins 1979).
* **What it does:** Computes forward-looking retirement-subsidy Gittins
  indices for newly introduced challenger configurations under geometric
  discounting so promising untested configurations earn structured trial
  allocations cleanly.
* **Sources:** J. C. Gittins, *Bandit Processes and Dynamic Allocation
  Indices*, Journal of the Royal Statistical Society: Series B 41(2), 1979,
  pages 148 to 164, DOI 10.1111/j.2517-6161.1979.tb01068.x.
* **Clean-room note:** Uses the published dynamic-programming calibration-arm
  index approximation for Beta-Bernoulli arms in Java.
* **Settings:** `m18.gittins.discount_beta` (default 0.95, limits 0.80 to
  0.99), `m18.gittins.horizon_cap` (default 60, limits 20 to 200).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Classic
  Bayes-optimal forward-looking trial index for new configurations.
* **Tests:** an uncertain arm with higher upside variance scores higher Gittins
  index than a known arm with identical posterior mean.
* **Verified:** 2026-12-03.

### M18.8 Optimal stopping horizon threshold

* **Origin:** paper-inspired (Chow, Robbins & Siegmund 1971).
* **What it does:** Computes the Snell-envelope continuation value of running a
  challenger experiment one more week versus locking in the current leader and
  freeing the experiment slot for the next candidate.
* **Sources:** Y. S. Chow, Herbert Robbins, and David Siegmund, *Great
  Expectations: The Theory of Optimal Stopping*, Houghton Mifflin, 1971, ISBN
  978-0395053140.
* **Clean-room note:** Uses the published backward-induction optimal-stopping
  continuation vs. immediate-payoff comparison implemented in Java.
* **Settings:** `m18.stop.week_cost_weight` (default 0.02, limits 0.002 to
  0.20), `m18.stop.max_weeks` (default 12, limits 4 to 26).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Prevents
  experiments from dragging on past diminishing information returns.
* **Tests:** when expected marginal information value drops below
  `m18.stop.week_cost_weight`, M18.8 recommends stopping cleanly.
* **Verified:** 2026-12-03.

### M18.9 Approximate dynamic rollout pacing

* **Origin:** paper-inspired (Bertsekas 2012).
* **What it does:** Runs one-step lookahead rollout simulation on top of M4.8's
  base pacing heuristic during `Heavy-JVM` to strictly improve multi-week
  placement scheduling when exact state spaces grow large.
* **Sources:** Dimitri P. Bertsekas, *Dynamic Programming and Optimal Control*
  (Vol. I, 4th edition, 2017, ISBN 978-1886529434; Vol. II, 4th edition, 2012,
  ISBN 978-1886529441; set ISBN 978-1886529083), Athena Scientific.
* **Clean-room note:** Uses the published base-policy rollout improvement
  principle with seeded scenario trajectories in Java.
* **Settings:** `m18.rollout.scenarios` (default 40, limits 10 to 200),
  `m18.rollout.lookahead_days` (default 14, limits 3 to 45).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Guarantees
  policy improvement over static calendar pacing heuristics.
* **Tests:** rollout schedule achieves average simulated reward greater than or
  equal to the base heuristic across identical seeded trajectories.
* **Verified:** 2026-12-03.

### M18.10 Kiefer-Wolfowitz noisy finite-diff tuner

* **Origin:** paper-inspired (Kiefer & Wolfowitz 1952).
* **What it does:** Performs derivative-free two-point finite-difference
  stochastic ascent over live continuous pacing or threshold parameters whose
  exact gradients cannot be differentiated analytically through live forum
  responses.
* **Sources:** J. Kiefer and J. Wolfowitz, *Stochastic Estimation of the
  Maximum of a Regression Function*, The Annals of Mathematical Statistics
  23(3), 1952, pages 462 to 466, DOI 10.1214/aoms/1177729392.
* **Clean-room note:** Uses the published paired-perturbation stochastic
  gradient estimator bounded by M1.1/M1.2 step limits in Java.
* **Settings:** `m18.kw.perturb_c` (default 0.05, limits 0.01 to 0.20),
  `m18.kw.step_a` (default 0.10, limits 0.01 to 0.50).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Enables
  black-box online fine-tuning of non-differentiable allocation thresholds.
* **Tests:** converges toward the peak of a noisy 1D concave objective within
  M1.1 bounds without requiring analytic gradients.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m18.<number>` (for example
  `methods.m18.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` duration (p50 and p95),
  SPRT early-stop counts, pacing utilization ratio, Whittle index dispersion,
  and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
