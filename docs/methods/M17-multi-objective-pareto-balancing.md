# Family M17: multi-objective Pareto balancing (meta-algorithm, M3 Search layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M3 Search (peer of M4 Allocation; gated by M2 Evidence; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This mathematical meta-algorithm family balances Meanders' four competing SEO
and editorial objectives simultaneously (owner accept rate, Search Console
clicks, Search Console impressions, and GA4 reader engagement) without
collapsing them into one fragile fixed linear sum. Using non-dominated Pareto
archiving, exact hypervolume indicators, Chebyshev decomposition (MOEA/D),
ParEGO multi-objective Bayesian scalarization, expected hypervolume
improvement, normal-boundary intersection, and reference-point NSGA-III, it
discovers the clean trade-off frontier and picks the knee point honoring the
owner's priority order.

All ten methods are paper-inspired from foundational peer-reviewed multi-
criteria optimization literature and implemented clean-room in Java (Hipparchus,
ADR-0018). Under the two-speed execution architecture (ADR-0091, Part 34),
Pareto archive updates, hypervolume computations, and surrogate scalarization
sweeps execute during `Heavy-JVM` weekly search cycles.

## Weight balance (ADR-0017, ADR-0091)

Every method in M17 has a proposed starting weight, floor, ceiling, and share
cap inside the M17 multi-objective ensemble. Starting weights sum to 1.00
across all ten methods; no method can be set to zero or switched off by an
agent or meta-algorithm (only the owner may disable a method for safety via
M1.10). M1 guardrails always veto any frontier candidate breaking hard limits.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M17.1 | Hypervolume Pareto-front quality metric | Paper-inspired (Zitzler & Thiele 1999) | 0.12 | 0.04 | 0.22 | 0.26 |
| M17.2 | Chebyshev decomposition scalarizer (MOEA/D) | Paper-inspired (Zhang & Li 2007) | 0.12 | 0.04 | 0.22 | 0.26 |
| M17.3 | Non-dominated crowding-distance sorting | Paper-inspired (Deb et al. 2002) | 0.11 | 0.04 | 0.20 | 0.24 |
| M17.4 | Surrogate-assisted ParEGO scalarization | Paper-inspired (Knowles 2006) | 0.11 | 0.04 | 0.20 | 0.24 |
| M17.5 | Expected hypervolume improvement (EHVI) | Paper-inspired (Emmerich et al. 2005) | 0.10 | 0.03 | 0.18 | 0.22 |
| M17.6 | Reference-point many-objective (NSGA-III) | Paper-inspired (Deb & Jain 2014) | 0.10 | 0.03 | 0.18 | 0.22 |
| M17.7 | Epsilon-constraint & lexicographic bounds | Paper-inspired (Ehrgott 2005) | 0.09 | 0.03 | 0.17 | 0.21 |
| M17.8 | Indicator-based dominance archive (IBEA) | Paper-inspired (Zitzler et al. 2007) | 0.09 | 0.03 | 0.17 | 0.21 |
| M17.9 | Normal-boundary intersection frontier sweep | Paper-inspired (Das & Dennis 1998) | 0.08 | 0.03 | 0.16 | 0.20 |
| M17.10 | Normalized knee-point compromise selector | Paper-inspired (Marler & Arora 2004) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M17.1 Hypervolume Pareto-front quality metric

* **Origin:** paper-inspired (Zitzler & Thiele 1999).
* **What it does:** Computes the dominated hypervolume enclosed between the
  current archive of non-dominated candidate configurations and a fixed nadir
  reference point so weekly tuning progress across all 4 objectives is tracked
  with a single strictly Pareto-monotone scalar.
* **Sources:** Eckart Zitzler and Lothar Thiele, *Multiobjective Evolutionary
  Algorithms: A Comparative Case Study and the Strength Pareto Approach*, IEEE
  Transactions on Evolutionary Computation 3(4), 1999, pages 257 to 271, DOI
  10.1109/4235.797969.
* **Clean-room note:** Uses the published dominated-volume indicator computed
  exactly in Java over 2-to-4 objective vectors.
* **Settings:** `m17.hv.nadir_margin` (default 0.05, limits 0.01 to 0.25),
  `m17.hv.archive_cap` (default 100, limits 20 to 500).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Gold-
  standard indicator proving that challenger archives strictly improve joint
  SEO and editorial trade-offs.
* **Tests:** adding a strictly dominating point strictly increases hypervolume;
  adding a dominated point leaves hypervolume unchanged.
* **Verified:** 2026-12-03.

### M17.2 Chebyshev decomposition scalarizer (MOEA/D)

* **Origin:** paper-inspired (Zhang & Li 2007).
* **What it does:** Decomposes multi-objective weight search into a grid of
  augmented Chebyshev scalar subproblems covering both convex and non-convex
  portions of the KPI frontier, sharing neighbor improvements cleanly across
  subproblems.
* **Sources:** Qingfu Zhang and Hui Li, *MOEA/D: A Multiobjective Evolutionary
  Algorithm Based on Decomposition*, IEEE Transactions on Evolutionary
  Computation 11(6), 2007, pages 712 to 731, DOI 10.1109/TEVC.2007.892759.
* **Clean-room note:** Uses the published augmented-Chebyshev weight-vector
  decomposition written independently in Java without copying external solver
  code.
* **Settings:** `m17.moead.num_vectors` (default 20, limits 6 to 60),
  `m17.moead.aug_rho` (default 0.05, limits 0.005 to 0.20).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Discovers
  non-convex trade-off points that simple weighted sums miss completely.
* **Tests:** recovers interior points on a synthetic non-convex Pareto front
  where linear weighted sums jump only to endpoints.
* **Verified:** 2026-12-03.

### M17.3 Non-dominated crowding-distance sorting

* **Origin:** paper-inspired (Deb et al. 2002).
* **What it does:** Ranks candidate tuning configurations into Pareto dominance
  fronts and breaks ties inside each front by crowding distance so the
  archived candidate set spans the full diversity of KPI trade-offs.
* **Sources:** Kalyanmoy Deb, Amrit Pratap, Sameer Agarwal, and T. Meyarivan,
  *A Fast and Elitist Multiobjective Genetic Algorithm: NSGA-II*, IEEE
  Transactions on Evolutionary Computation 6(2), 2002, pages 182 to 197, DOI
  10.1109/4235.996017.
* **Clean-room note:** Uses the published fast non-dominated sort and L1
  crowding-distance pruning over M3 candidate archives in Java (complementing
  M3.6 with archive-level bounded weighting).
* **Settings:** `m17.nsga2.max_fronts` (default 5, limits 2 to 20),
  `m17.nsga2.preserve_extremes` (default true).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Keeps
  archived challengers well-spread across clicks, engagement, and accept rate.
* **Tests:** all Front-1 points are mutually non-dominated and boundary extreme
  points receive maximum crowding priority.
* **Verified:** 2026-12-03.

### M17.4 Surrogate-assisted ParEGO scalarization

* **Origin:** paper-inspired (Knowles 2006).
* **What it does:** Samples a fresh Chebyshev scalarization vector each offline
  search iteration and fits a lightweight surrogate to propose the next
  expected-improvement configuration inside tight weekly evaluation budgets.
* **Sources:** Joshua Knowles, *ParEGO: A Hybrid Algorithm With On-Line
  Landscape Approximation for Expensive Multiobjective Optimization Problems*,
  IEEE Transactions on Evolutionary Computation 10(1), 2006, pages 50 to 66,
  DOI 10.1109/TEVC.2005.851274.
* **Clean-room note:** Uses the published randomized augmented-Chebyshev
  surrogate acquisition loop with deterministic seeded weights in Java during
  `Heavy-JVM`.
* **Settings:** `m17.parego.aug_rho` (default 0.05, limits 0.01 to 0.20),
  `m17.parego.surrogate_candidates` (default 64, limits 16 to 256).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Ideal for
  expensive held-out evaluations where only dozens of trials run per week.
* **Tests:** beats random search on hypervolume achieved within 30 evaluations
  on a synthetic 2-objective benchmark.
* **Verified:** 2026-12-03.

### M17.5 Expected hypervolume improvement (EHVI)

* **Origin:** paper-inspired (Emmerich, Beume & Naujoks 2005).
* **What it does:** Evaluates candidate settings by the expected gain in
  dominated hypervolume under posterior surrogate uncertainty so every new
  weekly trial targets unexplored gaps along the KPI frontier.
* **Sources:** Michael Emmerich, Nicola Beume, and Boris Naujoks, *An EMO
  Algorithm Using the Hypervolume Measure as Selection Criterion*, Evolutionary
  Multi-Criterion Optimization (EMO 2005), LNCS 3410, Springer, pages 62 to 76,
  DOI 10.1007/978-3-540-31880-4_5.
* **Clean-room note:** Uses the published hypervolume-improvement acquisition
  criterion approximated cleanly via seeded Quasi-Monte Carlo samples in Java.
* **Settings:** `m17.ehvi.mc_samples` (default 128, limits 32 to 512),
  `m17.ehvi.min_gain_eps` (default 0.0001, limits 0.00001 to 0.01).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Targets
  exact frontier gaps with maximum sample efficiency.
* **Tests:** a point falling inside an unexplored frontier gap receives higher
  EHVI than an already-dominated candidate with higher variance.
* **Verified:** 2026-12-03.

### M17.6 Reference-point many-objective (NSGA-III)

* **Origin:** paper-inspired (Deb & Jain 2014).
* **What it does:** Uses Das-Dennis structured reference directions across 4+
  simultaneous objectives (clicks, impressions, engagement, accept rate, and
  tail-risk stability) so archive selection does not collapse when more than
  three objectives are tracked.
* **Sources:** Kalyanmoy Deb and Himanshu Jain, *An Evolutionary Many-Objective
  Optimization Algorithm Using Reference-Point-Based Nondominated Sorting
  Approach, Part I: Solving Problems With Box Constraints*, IEEE Transactions on
  Evolutionary Computation 18(4), 2014, pages 577 to 601, DOI
  10.1109/TEVC.2013.2281535.
* **Clean-room note:** Uses the published reference-line niche-preservation
  selection rule written independently in Java over normalized objective space.
* **Settings:** `m17.nsga3.divisions_p` (default 4, limits 2 to 8),
  `m17.nsga3.max_objectives` (default 6, limits 3 to 8).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  many-objective archiving crisp as Meanders tracks clicks, engagement, accept
  rate, and latency together.
* **Tests:** preserves uniform niche coverage across all 4 objective axes on a
  synthetic 4D simplex frontier.
* **Verified:** 2026-12-03.

### M17.7 Epsilon-constraint & lexicographic bounds

* **Origin:** paper-inspired (Ehrgott 2005).
* **What it does:** Enforces explicit hard floor constraints on secondary
  objectives (for example, never letting owner accept rate drop below target
  floor to chase marginal impressions) while optimizing the primary objective
  lexicographically.
* **Sources:** Matthias Ehrgott, *Multicriteria Optimization*, 2nd edition,
  Springer, 2005, DOI 10.1007/3-540-27659-9 (ISBN 978-3-540-21398-7).
* **Clean-room note:** Uses the published epsilon-constraint and lexicographic
  tie-breaking formulation implemented in Java over M3.6 goal priorities.
* **Settings:** `m17.eps.accept_rate_floor` (default 0.70, limits 0.50 to
  0.95), `m17.eps.lex_tie_tol` (default 0.005, limits 0.001 to 0.05).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Encodes
  the owner's editorial-quality-first discipline mathematically.
* **Tests:** rejects a high-click candidate whose accept rate falls below
  `m17.eps.accept_rate_floor` in favor of a compliant candidate.
* **Verified:** 2026-12-03.

### M17.8 Indicator-based dominance archive (IBEA)

* **Origin:** paper-inspired (Zitzler, Brockhoff & Thiele 2007).
* **What it does:** Ranks archived Pareto solutions by each candidate's
  marginal hypervolume contribution so pruning a full archive always discards
  the most redundant neighbor and retains high-leverage trade-off points.
* **Sources:** Eckart Zitzler, Dimo Brockhoff, and Lothar Thiele, *The
  Hypervolume Indicator Revisited: On the Design of Pareto-compliant Indicators
  Via Weighted Integration*, Evolutionary Multi-Criterion Optimization (EMO
  2007), LNCS 4403, Springer, pages 862 to 876, DOI
  10.1007/978-3-540-70928-2_64.
* **Clean-room note:** Uses the published exclusive hypervolume-contribution
  pruning metric implemented independently in Java.
* **Settings:** `m17.ibea.kappa_scale` (default 0.05, limits 0.01 to 0.50),
  `m17.ibea.min_contrib_eps` (default 0.0001, limits 0.00001 to 0.01).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Maintains
  high-information compact Pareto archives across months of tuning history.
* **Tests:** given two nearly identical points on a front, IBEA prunes one of
  them before touching isolated high-contribution points.
* **Verified:** 2026-12-03.

### M17.9 Normal-boundary intersection frontier sweep

* **Origin:** paper-inspired (Das & Dennis 1998).
* **What it does:** Generates evenly spaced target rays normal to the convex
  hull of individual objective maxima so frontier exploration remains uniform
  even when clicks, engagement, and accept rate live on vastly different
  numerical scales.
* **Sources:** Indraneel Das and J. E. Dennis, *Normal-Boundary Intersection: A
  New Method for Generating the Pareto Surface in Nonlinear Multicriteria
  Optimization Problems*, SIAM Journal on Optimization 8(3), 1998, pages 631 to
  657, DOI 10.1137/S1052623496307510.
* **Clean-room note:** Uses the published CHIM normal-ray construction over
  normalized objective payoff tables in Java.
* **Settings:** `m17.nbi.ray_count` (default 15, limits 5 to 50),
  `m17.nbi.scale_floor` (default 0.0001, limits 0.000001 to 0.01).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  scale mismatch between raw impressions and 0-1 acceptance rates from skewing
  frontier search.
* **Tests:** scaling one objective by 1,000x produces the exact same normalized
  Pareto frontier selection.
* **Verified:** 2026-12-03.

### M17.10 Normalized knee-point compromise selector

* **Origin:** paper-inspired (Marler & Arora 2004).
* **What it does:** Selects the final recommended challenger from the Pareto
  frontier by finding the normalized "knee" point closest to the ideal utopia
  vector (where further gain in one metric would require a steep sacrifice in
  another), subject to M17.7 priority floors.
* **Sources:** R. T. Marler and J. S. Arora, *Survey of multi-objective
  optimization methods for engineering*, Structural and Multidisciplinary
  Optimization 26(6), 2004, pages 369 to 395, DOI 10.1007/s00158-003-0368-6.
* **Clean-room note:** Uses the published utopia-normalized min-distance
  compromise criterion implemented independently in Java.
* **Settings:** `m17.knee.lp_norm` (default 2.0, limits 1.0 to 4.0),
  `m17.knee.priority_weight_accept` (default 1.5, limits 1.0 to 3.0).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Turns a
  multi-point Pareto frontier into one principled, explainable champion pick.
* **Tests:** picks the balanced knee point on a convex bow frontier rather than
  an extreme single-metric corner.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m17.<number>` (for example
  `methods.m17.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` duration (p50 and p95),
  archive hypervolume trend, Pareto front size, epsilon-constraint rejections,
  and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
