# Family M16: convex and constrained solvers (meta-algorithm, M3 Search layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M3 Search (peer of M4 Allocation; gated by M2 Evidence; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This mathematical meta-algorithm family solves the continuous constrained
optimization subproblems that keep all 70 method families' weight vectors
strictly inside M1.1's bounded simplex (`sum = 1.0`, `floor > 0`, `ceiling`,
`share cap`) and M1.2's per-cycle step limits. Using Frank-Wolfe conditional
gradient, ADMM consensus splitting, Nesterov acceleration, FISTA proximal
updates, mirror descent, exact $O(n \log n)$ simplex projections, L-BFGS-B,
and interior-point barrier solvers, it finds clean optimal weight steps in
Java without ever violating a single guardrail constraint.

All ten methods are paper-inspired from foundational peer-reviewed convex-
optimization literature and implemented clean-room in Java (Hipparchus,
ADR-0018). Under the two-speed execution architecture (ADR-0091, Part 34),
multi-family constrained solves run during `Heavy-JVM` weekly search cycles
and execute exact bounded simplex projections in microseconds live.

## Weight balance (ADR-0017, ADR-0091)

Every method in M16 has a proposed starting weight, floor, ceiling, and share
cap inside the M16 solver ensemble. Starting weights sum to 1.00 across all
ten methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10). M1
guardrails always enforce hard feasibility over M16 proposals.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M16.1 | Exact bounded-simplex Euclidean projection | Paper-inspired (Duchi et al. 2008) | 0.12 | 0.04 | 0.22 | 0.26 |
| M16.2 | Frank-Wolfe projection-free simplex step | Paper-inspired (Frank & Wolfe 1956) | 0.12 | 0.04 | 0.22 | 0.26 |
| M16.3 | ADMM multi-family consensus splitting | Paper-inspired (Boyd et al. 2011) | 0.11 | 0.04 | 0.20 | 0.24 |
| M16.4 | Nesterov accelerated gradient descent | Paper-inspired (Nesterov 1983) | 0.11 | 0.04 | 0.20 | 0.24 |
| M16.5 | Fast iterative proximal shrinkage (FISTA) | Paper-inspired (Beck & Teboulle 2009) | 0.10 | 0.03 | 0.18 | 0.22 |
| M16.6 | Entropic mirror descent on the simplex | Paper-inspired (Nemirovski & Yudin 1983) | 0.10 | 0.03 | 0.18 | 0.22 |
| M16.7 | Bound-constrained L-BFGS-B quasi-Newton | Paper-inspired (Byrd et al. 1995) | 0.09 | 0.03 | 0.17 | 0.21 |
| M16.8 | Proximal-operator regularizer toolkit | Paper-inspired (Parikh & Boyd 2014) | 0.09 | 0.03 | 0.17 | 0.21 |
| M16.9 | Frank-Wolfe duality-gap stopping guard | Paper-inspired (Jaggi 2013) | 0.08 | 0.03 | 0.16 | 0.20 |
| M16.10 | Interior-point log-barrier safe solver | Paper-inspired (Karmarkar 1984) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M16.1 Exact bounded-simplex Euclidean projection

* **Origin:** paper-inspired (Duchi et al. 2008).
* **What it does:** Projects any proposed family weight vector onto the exact
  intersection of the unit simplex (`sum = 1.0`) and each method's positive
  box bounds `[floor, min(ceiling, share_cap)]` so every candidate weight set
  is mathematically guaranteed feasible.
* **Sources:** John Duchi, Shai Shalev-Shwartz, Yoram Singer, and Tushar
  Chandra, *Efficient Projections onto the l1-Ball for Learning in High
  Dimensions*, Proceedings of ICML 2008, pages 272 to 279, DOI
  10.1145/1390156.1390191.
* **Clean-room note:** Uses the published water-filling Lagrange-multiplier
  projection idea extended with box clamping `[l_i, u_i]` solved via bisection
  in Java.
* **Settings:** `m16.proj.tol` (default 0.00000001, limits 0.0000000001 to
  0.0001), `m16.proj.max_bisect_iters` (default 60, limits 20 to 120).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Fast,
  exact feasibility backbone used across all 70 families.
* **Tests:** projected vector always satisfies `sum = 1.0` within `m16.proj.tol`
  and `floor <= w_i <= min(ceiling, share_cap)` for every method.
* **Verified:** 2026-12-03.

### M16.2 Frank-Wolfe projection-free simplex step

* **Origin:** paper-inspired (Frank & Wolfe 1956).
* **What it does:** Optimizes smooth surrogate loss over the bounded weight
  polytope via linear minimization oracles and convex combinations, keeping
  every intermediate iterate strictly feasible inside M1.1 bounds without
  expensive projections.
* **Sources:** Marguerite Frank and Philip Wolfe, *An algorithm for quadratic
  programming*, Naval Research Logistics Quarterly 3(1-2), 1956, pages 95 to
  110, DOI 10.1002/nav.3800030109.
* **Clean-room note:** Uses the published conditional-gradient linear-oracle
  iteration over bounded box-simplex polytopes in Java.
* **Settings:** `m16.fw.max_iters` (default 100, limits 20 to 500),
  `m16.fw.line_search_steps` (default 20, limits 5 to 60).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Naturally
  produces sparse, interpretable adjustments inside complex linear constraints.
* **Tests:** every iterate stays feasible and objective value decreases
  monotonically on a convex quadratic benchmark.
* **Verified:** 2026-12-03.

### M16.3 ADMM multi-family consensus splitting

* **Origin:** paper-inspired (Boyd et al. 2011).
* **What it does:** Decomposes joint tuning across all 70 method families into
  parallel per-family subproblems coupled by global share-cap and latency-
  budget consensus constraints via Alternating Direction Method of Multipliers.
* **Sources:** Stephen Boyd, Neal Parikh, Eric Chu, Borja Peleato, and Jonathan
  Eckstein, *Distributed Optimization and Statistical Learning via the
  Alternating Direction Method of Multipliers*, Foundations and Trends in
  Machine Learning 3(1), 2011, pages 1 to 122, DOI 10.1561/2200000016.
* **Clean-room note:** Uses the published augmented-Lagrangian primal-dual
  splitting updates executed across virtual threads in Java during `Heavy-JVM`.
* **Settings:** `m16.admm.rho` (default 1.0, limits 0.05 to 20.0),
  `m16.admm.primal_tol` (default 0.001, limits 0.00001 to 0.05).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Scales
  constrained joint optimization cleanly across 700 methods inside `resources.cap_gb`.
* **Tests:** primal and dual residuals drop below `m16.admm.primal_tol` and
  match the centralized optimum on a multi-block quadratic problem.
* **Verified:** 2026-12-03.

### M16.4 Nesterov accelerated gradient descent

* **Origin:** paper-inspired (Nesterov 1983).
* **What it does:** Applies look-ahead momentum acceleration to projected
  gradient steps on smooth calibration and ranking-surrogate objectives,
  achieving optimal $O(1/k^2)$ convergence with adaptive restart whenever
  objective curvature spikes.
* **Sources:** Yurii Nesterov, *A method for solving the convex programming
  problem with convergence rate O(1/k^2)*, Doklady Akademii Nauk SSSR 269(3),
  1983, pages 543 to 547.
* **Clean-room note:** Uses the published extrapolated momentum sequence with
  gradient-alignment adaptive restart written independently in Java.
* **Settings:** `m16.nesterov.step_size` (default 0.05, limits 0.001 to 0.50),
  `m16.nesterov.max_iters` (default 150, limits 20 to 600).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Speeds up
  weekly `Heavy-JVM` optimization cycles significantly over plain gradient steps.
* **Tests:** reaches target accuracy in strictly fewer iterations than standard
  projected gradient descent on an ill-conditioned quadratic bowl.
* **Verified:** 2026-12-03.

### M16.5 Fast iterative proximal shrinkage (FISTA)

* **Origin:** paper-inspired (Beck & Teboulle 2009).
* **What it does:** Minimizes smooth held-out ranking loss plus non-smooth
  L1 deviation penalty from incumbent champion weights (`|w - w_0|`) so weekly
  tuning adjusts only the weights with clear lift rather than nudging all 700
  weights noisily (shrinking toward defaults/champion, never toward zero).
* **Sources:** Amir Beck and Marc Teboulle, *A Fast Iterative Shrinkage-
  Thresholding Algorithm for Linear Inverse Problems*, SIAM Journal on Imaging
  Sciences 2(1), 2009, pages 183 to 202, DOI 10.1137/080716542.
* **Clean-room note:** Uses the published accelerated proximal-gradient update
  with soft-thresholding centered around incumbent champion weights in Java.
* **Settings:** `m16.fista.l1_anchor_lambda` (default 0.02, limits 0.001 to
  0.30), `m16.fista.backtrack_beta` (default 0.50, limits 0.20 to 0.90).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Produces
  clean, sparse, auditable weight diffs centered on the current champion.
* **Tests:** irrelevant coordinates stay at champion weight while high-gradient
  coordinates move cleanly inside M1.1 bounds.
* **Verified:** 2026-12-03.

### M16.6 Entropic mirror descent on the simplex

* **Origin:** paper-inspired (Nemirovski & Yudin 1983).
* **What it does:** Performs multiplicative exponentiated-gradient updates
  (mirror descent with negative-entropy Bregman divergence) over bounded family
  weight simplexes, achieving logarithmic dimension dependence across 700
  methods while keeping weights strictly positive by construction.
* **Sources:** A. S. Nemirovski and D. B. Yudin, *Problem Complexity and Method
  Efficiency in Optimization*, John Wiley & Sons, 1983, ISBN 978-0471103455.
* **Clean-room note:** Uses the published exponentiated-gradient mirror step
  followed by M16.1 bounded simplex projection in Java.
* **Settings:** `m16.mirror.eta` (default 0.10, limits 0.01 to 0.50),
  `m16.mirror.max_iters` (default 100, limits 20 to 400).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Scales
  gracefully to high-dimensional simplexes where Euclidean steps slow down.
* **Tests:** preserves strictly positive weights at every step and converges
  faster than Euclidean gradient on high-dimensional simplex benchmarks.
* **Verified:** 2026-12-03.

### M16.7 Bound-constrained L-BFGS-B quasi-Newton

* **Origin:** paper-inspired (Byrd et al. 1995).
* **What it does:** Uses limited-memory quasi-Newton curvature approximations
  over active box bounds `[floor, ceiling]` to calibrate continuous non-simplex
  thresholds (such as temperature scalars, decay half-lives, and snippet caps)
  rapidly during `Heavy-JVM`.
* **Sources:** Richard H. Byrd, Peihuang Lu, Jorge Nocedal, and Ciyou Zhu, *A
  Limited Memory Algorithm for Bound Constrained Optimization*, SIAM Journal on
  Scientific Computing 16(5), 1995, pages 1190 to 1208, DOI 10.1137/0916069.
* **Clean-room note:** Uses the published two-loop limited-memory BFGS update
  with generalized Cauchy point box projection implemented in Java.
* **Settings:** `m16.lbfgsb.history_m` (default 10, limits 3 to 25),
  `m16.lbfgsb.grad_tol` (default 0.0001, limits 0.000001 to 0.01).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. High-
  precision continuous optimizer for smooth box-bounded calibration settings.
* **Tests:** solves the box-constrained Rosenbrock benchmark within tight
  gradient tolerance without ever stepping outside `[l, u]`.
* **Verified:** 2026-12-03.

### M16.8 Proximal-operator regularizer toolkit

* **Origin:** paper-inspired (Parikh & Boyd 2014).
* **What it does:** Provides modular Moreau-envelope proximal operators (L2
  default pull, L1 sparse diff, group-lasso family dampening, and M1.2 step-cap
  box indicators) that compose cleanly inside M16.3/M16.5 solves.
* **Sources:** Neal Parikh and Stephen Boyd, *Proximal Algorithms*, Foundations
  and Trends in Optimization 1(3), 2014, pages 127 to 239, DOI
  10.1561/2400000003.
* **Clean-room note:** Uses the published closed-form proximal operator
  identities (Moreau decomposition) written cleanly as reusable Java records.
* **Settings:** `m16.prox.step_gamma` (default 0.25, limits 0.01 to 2.00),
  `m16.prox.group_penalty` (default 0.05, limits 0.005 to 0.50).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Keeps
  composite regularizers modular, testable, and bug-free.
* **Tests:** satisfies the Moreau identity $x = \text{prox}_f(x) + \text{prox}_{f^*}(x)$
  to machine precision across all registered operators.
* **Verified:** 2026-12-03.

### M16.9 Frank-Wolfe duality-gap stopping guard

* **Origin:** paper-inspired (Jaggi 2013).
* **What it does:** Computes the exact certificate duality gap during every
  M16.2/M16.3 solve so optimization stops immediately once guaranteed within
  epsilon of the true constrained optimum, saving `Heavy-JVM` CPU time cleanly.
* **Sources:** Martin Jaggi, *Revisiting Frank-Wolfe: Projection-Free Sparse
  Convex Optimization*, Proceedings of ICML 2013, PMLR 28(1), pages 427 to 435
  (https://proceedings.mlr.press/v28/jaggi13.html).
* **Clean-room note:** Uses the published affine-invariant Frank-Wolfe
  linearization duality gap certificate implemented independently in Java.
* **Settings:** `m16.gap.epsilon_stop` (default 0.001, limits 0.00001 to
  0.05), `m16.gap.check_interval` (default 5, limits 1 to 25).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Gives
  mathematically certified early stopping instead of arbitrary fixed loops.
* **Tests:** duality gap is always non-negative on convex objectives and halts
  iteration once below `m16.gap.epsilon_stop`.
* **Verified:** 2026-12-03.

### M16.10 Interior-point log-barrier safe solver

* **Origin:** paper-inspired (Karmarkar 1984).
* **What it does:** Applies a strictly interior logarithmic barrier around
  every M1.1 floor, ceiling, and share-cap boundary so search iterates remain
  smoothly cushioned inside the safe interior unless strong gradient pressure
  justifies approaching a limit.
* **Sources:** Narendra Karmarkar, *A new polynomial-time algorithm for linear
  programming*, Combinatorica 4(4), 1984, pages 373 to 395, DOI
  10.1007/BF02579150.
* **Clean-room note:** Uses the published central-path interior-point barrier
  concept implemented independently in Java via damped Newton barrier steps.
* **Settings:** `m16.ipm.barrier_mu_start` (default 0.10, limits 0.01 to
  1.00), `m16.ipm.barrier_shrink` (default 0.50, limits 0.10 to 0.90).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  method weights from habitually slamming against floor or ceiling boundaries.
* **Tests:** barrier iterates stay strictly inside `(floor, ceiling)` at every
  step and converge cleanly as `barrier_mu` shrinks.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m16.<number>` (for example
  `methods.m16.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, solve duration (p50 and p95),
  iterations to convergence, final duality gap, feasibility residual, and
  memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
