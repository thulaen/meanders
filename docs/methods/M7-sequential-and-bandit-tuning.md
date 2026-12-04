# Family M7: sequential and bandit tuning (meta-algorithm, M4 Allocation layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M4 Allocation (peer of M3 Search; gated by M2 Evidence; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This statistical meta-algorithm family expands Meanders' allocation engine with
contextual, non-stationary, adversarial-resistant, and information-directed
bandit policies. It continuously shifts placement traffic toward stronger
configurations while respecting positive minimum floor shares for every arm
(ADR-0017) so no arm is ever starved, and adapts cleanly when search-engine
seasonality shifts the best arm over time.

All ten methods are paper-inspired from primary peer-reviewed bandit and
sequential-decision literature and implemented clean-room in Java (Apache
Commons Statistics and Numbers for distributions/quantiles; Hipparchus strictly
for ridge matrices and solvers per ADR-0036, Gap 237 / ADR-0097). Under the
two-speed execution architecture (ADR-0091, Part 34),
contextual ridge covariance matrices and non-stationary arm posteriors update
during `Heavy-JVM` and on daily outcome ingest, while daytime allocation picks
run in microseconds inside `StructuredTaskScope`.

## Weight balance (ADR-0017, ADR-0091)

Every method in M7 has a proposed starting weight, floor, ceiling, and share
cap inside the M7 allocation ensemble. Starting weights sum to 1.00 across all
ten methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10). M1
guardrails can always veto or reverse M7 allocations.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M7.1 | Beta-Bernoulli Thompson posterior sampling | Paper-inspired (Thompson 1933) | 0.12 | 0.04 | 0.22 | 0.26 |
| M7.2 | Finite-time UCB1 optimistic allocation | Paper-inspired (Auer et al. 2002) | 0.12 | 0.04 | 0.22 | 0.26 |
| M7.3 | Disjoint linear contextual bandit (LinUCB) | Paper-inspired (Li et al. 2010) | 0.11 | 0.04 | 0.20 | 0.24 |
| M7.4 | Adversarial exponential-weight bandit (EXP3) | Paper-inspired (Auer et al. 2003) | 0.11 | 0.04 | 0.20 | 0.24 |
| M7.5 | Non-stationary discounted UCB allocation | Paper-inspired (Garivier & Moulines 2011) | 0.10 | 0.03 | 0.18 | 0.22 |
| M7.6 | Bayesian quantile upper confidence bound | Paper-inspired (Kaufmann et al. 2012) | 0.10 | 0.03 | 0.18 | 0.22 |
| M7.7 | Linear contextual Thompson sampling | Paper-inspired (Agrawal & Goyal 2013) | 0.09 | 0.03 | 0.17 | 0.21 |
| M7.8 | Empirical-prior regularized Thompson tuning | Paper-inspired (Chapelle & Li 2011) | 0.09 | 0.03 | 0.17 | 0.21 |
| M7.9 | Information-directed exploration sampling | Paper-inspired (Russo & Van Roy 2014/2018) | 0.08 | 0.03 | 0.16 | 0.20 |
| M7.10 | Fixed-budget best-arm identification | Paper-inspired (Audibert et al. 2010) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M7.1 Beta-Bernoulli Thompson posterior sampling

* **Origin:** paper-inspired (Thompson 1933).
* **What it does:** Draws conjugate Beta posterior samples over each active
  configuration's verified owner-acceptance rate and allocates placement share
  proportionally to posterior win probability while clamping every arm above
  its ADR-0017 positive minimum floor.
* **Sources:** William R. Thompson, *On the Likelihood That One Unknown
  Probability Exceeds Another in View of the Evidence of Two Samples*,
  Biometrika 25(3-4), 1933, pages 285 to 294, DOI 10.1093/biomet/25.3-4.285.
* **Clean-room note:** Uses the published posterior-probability allocation
  principle with deterministic seeded RNG (Part 26) and positive share clamping
  in Java.
* **Settings:** `m7.ts.prior_alpha` (default 2.0, limits 1.0 to 20.0),
  `m7.ts.min_arm_share` (default 0.05, limits 0.02 to 0.20).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Clean
  conjugate foundation for stochastic configuration allocation.
* **Tests:** an arm with 80% accept rate gets more placements than a 40% arm,
  while the weaker arm never drops below `m7.ts.min_arm_share`.
* **Verified:** 2026-12-03.

### M7.2 Finite-time UCB1 optimistic allocation

* **Origin:** paper-inspired (Auer, Cesa-Bianchi & Fischer 2002).
* **What it does:** Computes deterministic upper confidence bounds combining
  observed mean reward with a logarithmic exploration bonus for rarely tried
  arms, producing repeatable auditable placement shares.
* **Sources:** Peter Auer, Nicolo Cesa-Bianchi, and Paul Fischer, *Finite-time
  Analysis of the Multiarmed Bandit Problem*, Machine Learning 47(2-3), 2002,
  pages 235 to 256, DOI 10.1023/A:1013689704352.
* **Clean-room note:** Uses the published UCB1 optimism bonus adapted in Java
  to produce bounded continuous allocation shares above a positive floor.
* **Settings:** `m7.ucb1.exploration_c` (default 1.0, limits 0.2 to 3.0),
  `m7.ucb1.reward_cap` (default 1.0, limits 0.5 to 2.0).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26.
  Deterministic, zero-variance exploration benchmark.
* **Tests:** identical history always returns the exact same arm ranking; an
  under-sampled arm gets boosted until its confidence width narrows.
* **Verified:** 2026-12-03.

### M7.3 Disjoint linear contextual bandit (LinUCB)

* **Origin:** paper-inspired (Li et al. 2010).
* **What it does:** Uses page-level context features (forum section, post
  length tier, query intent class, page age) to pick the best-fitting tuning
  configuration per context rather than forcing one global setting across all
  sections.
* **Sources:** Lihong Li, Wei Chu, John Langford, and Robert E. Schapire, *A
  Contextual-Bandit Approach to Personalized News Article Recommendation*,
  Proceedings of WWW 2010, pages 661 to 670, DOI 10.1145/1772690.1772758.
* **Clean-room note:** Uses the published ridge-regression contextual UCB
  ellipsoid bound, implemented independently in Java using Hipparchus matrix
  updates on low-dimensional page context vectors.
* **Settings:** `m7.linucb.alpha` (default 0.50, limits 0.10 to 2.00),
  `m7.linucb.ridge_lambda` (default 1.0, limits 0.1 to 10.0).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Captures
  section-specific differences between guides, Q&A, and discussion threads.
* **Tests:** when Arm A wins on long guides and Arm B wins on short replies,
  LinUCB routes each context to its stronger arm while keeping floor shares.
* **Verified:** 2026-12-03.

### M7.4 Adversarial exponential-weight bandit (EXP3)

* **Origin:** paper-inspired (Auer et al. 2003).
* **What it does:** Updates multiplicative arm weights using importance-
  weighted reward estimates mixed with uniform exploration so allocation stays
  regret-bounded even during non-i.i.d. search-engine ranking shocks or
  seasonal bursts.
* **Sources:** Peter Auer, Nicolo Cesa-Bianchi, Yoav Freund, and Robert E.
  Schapire, *The Nonstochastic Multiarmed Bandit Problem*, SIAM Journal on
  Computing 32(1), 2003, pages 48 to 77, DOI 10.1137/S0097539701398375.
* **Clean-room note:** Uses the published importance-weighted exponential
  mixing update, written independently in Java with explicit floor share
  guarantee `gamma`.
* **Settings:** `m7.exp3.gamma_explore` (default 0.10, limits 0.04 to 0.30),
  `m7.exp3.eta_scale` (default 0.50, limits 0.10 to 1.50).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Protects
  allocation when stationary stochastic assumptions break down.
* **Tests:** adversarial arm-reversal mid-run triggers rapid recovery without
  any arm dropping below `m7.exp3.gamma_explore / K`.
* **Verified:** 2026-12-03.

### M7.5 Non-stationary discounted UCB allocation

* **Origin:** paper-inspired (Garivier & Moulines 2011).
* **What it does:** Applies an exponential discount factor to older arm
  outcomes so recent search-console and acceptance performance outweighs
  year-old history after forum topic shifts or search updates.
* **Sources:** Aurelien Garivier and Eric Moulines, *On Upper-Confidence Bound
  Policies for Switching Bandit Problems*, Algorithmic Learning Theory (ALT
  2011), LNCS 6925, pages 174 to 188, DOI 10.1007/978-3-642-24412-4_16.
* **Clean-room note:** Uses the published exponentially discounted sample count
  and reward average, implemented independently in Java over rolling daily
  aggregates.
* **Settings:** `m7.ducb.discount_gamma` (default 0.97, limits 0.85 to 0.999),
  `m7.ducb.bonus_scale` (default 0.80, limits 0.20 to 2.00).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Adapts
  smoothly to gradual or abrupt non-stationary shifts in reader behavior.
* **Tests:** after Arm B overtakes Arm A following a breakpoint, discounted UCB
  switches preference faster than undiscounted UCB1.
* **Verified:** 2026-12-03.

### M7.6 Bayesian quantile upper confidence bound

* **Origin:** paper-inspired (Kaufmann, Cappe & Garivier 2012).
* **What it does:** Uses exact upper quantiles of each arm's posterior
  distribution (scaled by horizon) as deterministic optimism indices, combining
  Bayesian prior information with tight finite-time regret guarantees.
* **Sources:** Emilie Kaufmann, Olivier Cappe, and Aurelien Garivier, *On
  Bayesian Upper Confidence Bounds for Bandit Problems*, Proceedings of AISTATS
  2012, PMLR 22, pages 592 to 600
  (https://proceedings.mlr.press/v22/kaufmann12.html).
* **Clean-room note:** Uses the published posterior-quantile index over
  conjugate Beta/Normal-Gamma posteriors computed in Java with Apache Commons
  Statistics inverse CDF routines (ADR-0036).
* **Settings:** `m7.bayesucb.quantile_c` (default 0.0, limits 0.0 to 2.0),
  `m7.bayesucb.horizon_floor` (default 20, limits 10 to 200).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Bridges
  informative Bayesian priors with deterministic UCB explainability.
* **Tests:** posterior quantile narrows monotonically as sample size increases
  and matches deterministic output for fixed inputs.
* **Verified:** 2026-12-03.

### M7.7 Linear contextual Thompson sampling

* **Origin:** paper-inspired (Agrawal & Goyal 2013).
* **What it does:** Samples multivariate Gaussian weight vectors from each
  arm's Bayesian linear-regression posterior over page context features so
  batched weekly allocations explore smoothly without requiring immediate
  per-placement feedback.
* **Sources:** Shipra Agrawal and Navin Goyal, *Thompson Sampling for
  Contextual Bandits with Linear Payoffs*, Proceedings of ICML 2013, PMLR
  28(3), pages 127 to 135, DOI 10.48550/arXiv.1209.3352.
* **Clean-room note:** Uses the published ridge-posterior Gaussian sampling
  step, written independently in Java with Cholesky decomposition and seeded
  RNG during `Heavy-JVM`.
* **Settings:** `m7.lints.noise_v` (default 0.25, limits 0.05 to 1.00),
  `m7.lints.prior_precision` (default 1.0, limits 0.1 to 10.0).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Ideal for
  delayed-feedback SEO batches where deterministic UCB can over-commit.
* **Tests:** handles delayed weekly batch rewards with lower regret than
  non-contextual sampling on a synthetic contextual benchmark.
* **Verified:** 2026-12-03.

### M7.8 Empirical-prior regularized Thompson tuning

* **Origin:** paper-inspired (Chapelle & Li 2011).
* **What it does:** Applies temperature-damped posterior sampling with
  Laplace-regularized logistic link rewards to guard against delayed Search
  Console lag while maintaining crisp separation between strong and weak arms.
* **Sources:** Olivier Chapelle and Lihong Li, *An Empirical Evaluation of
  Thompson Sampling*, Advances in Neural Information Processing Systems 24
  (NeurIPS 2011), pages 2249 to 2257
  (https://proceedings.neurips.cc/paper/2011/hash/e57c6b956a6521b28495f2886ca0977a-Abstract.html).
* **Clean-room note:** Uses the published empirical variance-scaling and
  delayed-feedback damping insights, written independently in Java over
  logistic outcome models.
* **Settings:** `m7.empts.posterior_temp` (default 0.80, limits 0.25 to 1.50),
  `m7.empts.l2_reg` (default 1.0, limits 0.1 to 10.0).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Tuneable
  exploration-exploitation sharpness under GSC/GA4 reporting lag.
* **Tests:** lowering `m7.empts.posterior_temp` concentrates share onto the
  leading arm while still preserving minimum floor share.
* **Verified:** 2026-12-03.

### M7.9 Information-directed exploration sampling

* **Origin:** paper-inspired (Russo & Van Roy 2014/2018).
* **What it does:** Balances immediate expected regret squared against expected
  information gain about the true optimal configuration, preferring informative
  safe tests when two candidate settings carry similar immediate risk.
* **Sources:** Daniel Russo and Benjamin Van Roy, *Learning to Optimize via
  Information-Directed Sampling*, Operations Research 66(1), 2018 (preliminary
  NeurIPS 2014), pages 230 to 252, DOI 10.1287/opre.2017.1663.
* **Clean-room note:** Uses the published squared-regret-over-information-gain
  ratio minimization across discrete arm pairs, computed independently in Java
  via posterior Monte Carlo particles during `Heavy-JVM`.
* **Settings:** `m7.ids.mc_particles` (default 200, limits 50 to 1000),
  `m7.ids.info_floor` (default 0.001, limits 0.0001 to 0.05).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Maximizes
  learning per scarce forum placement slot.
* **Tests:** given two equal-regret arms, IDS allocates more exploration to the
  arm whose outcome reduces optimal-arm entropy more.
* **Verified:** 2026-12-03.

### M7.10 Fixed-budget best-arm identification

* **Origin:** paper-inspired (Audibert, Bubeck & Munos 2010).
* **What it does:** Uses successive-rejects style budget scheduling inside a
  finite weekly challenger cycle to identify the single best candidate arm
  with minimum simple regret before M4.7 promotion checks run.
* **Sources:** Jean-Yves Audibert, Sebastien Bubeck, and Remi Munos, *Best Arm
  Identification in Multi-Armed Bandits*, Proceedings of COLT 2010, Omnipress,
  pages 41 to 53 (ISBN 978-0-9822529-2-5).
* **Clean-room note:** Uses the published fixed-budget multi-phase sample
  allocation rule, adapted in Java so eliminated arms revert to their minimum
  ADR-0017 floor share rather than zero.
* **Settings:** `m7.bai.cycle_budget` (default 100, limits 20 to 1000),
  `m7.bai.min_phase_samples` (default 5, limits 2 to 50).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Accelerates
  clean challenger selection inside fixed weekly placement budgets.
* **Tests:** with one arm clearly superior on synthetic trials, M7.10 identifies
  it by budget end while keeping every tested arm above its positive floor.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m7.<number>` (for example
  `methods.m7.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, allocation runtime (p50 and p95),
  per-arm share distribution, floor-clamp intervention counts, cumulative
  pseudo-regret estimates, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
