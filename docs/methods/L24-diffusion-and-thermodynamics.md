# Family L24: diffusion and thermodynamics (physics)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This physics-inspired family models link-equity flow and topical proximity via
heat diffusion, electrical resistance distance, statistical-mechanics spin
models, and free-energy routing. It balances short-range local relevance
against multi-path redundancy, penalizes bottlenecks with high effective
resistance, and uses entropy regularization so link placement remains smooth
and resilient across tens of thousands of forum threads.

Nine methods are paper-inspired from primary peer-reviewed literature and one
(L24.10) is patent-inspired from an expired foundational graph-equilibrium
patent, all implemented clean-room in Java using JGraphT and the Java Vector
API. Under the two-speed execution architecture (ADR-0091, Part 34), heat
kernels, diffusion maps, effective-resistance estimates, and Potts spin states
pre-compute during the nightly `Heavy-JVM` window into PostgreSQL and Caffeine
lookup tables; daytime candidate scoring reads those tables in parallel via
`StructuredTaskScope` inside the live latency budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L24 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L24.1 | Heat-kernel PageRank diffusion | Paper-inspired (Chung 2007) | 0.12 | 0.04 | 0.22 | 0.26 |
| L24.2 | Multi-scale diffusion-map proximity | Paper-inspired (Coifman & Lafon 2006) | 0.12 | 0.04 | 0.22 | 0.26 |
| L24.3 | Effective-resistance bottleneck relief | Paper-inspired (Spielman & Srivastava 2011) | 0.11 | 0.04 | 0.20 | 0.24 |
| L24.4 | Kirchhoff total-resistance reduction | Paper-inspired (Klein & Randic 1993) | 0.11 | 0.04 | 0.20 | 0.24 |
| L24.5 | Free-energy randomized shortest path | Paper-inspired (Kivimaki et al. 2014) | 0.10 | 0.03 | 0.18 | 0.22 |
| L24.6 | Simulated-annealing layout energy | Paper-inspired (Kirkpatrick et al. 1983) | 0.10 | 0.03 | 0.18 | 0.22 |
| L24.7 | Potts spin-glass topic alignment | Paper-inspired (Reichardt & Bornholdt 2006) | 0.09 | 0.03 | 0.17 | 0.21 |
| L24.8 | Thermal subgraph communicability | Paper-inspired (Estrada & Hatano 2008) | 0.09 | 0.03 | 0.17 | 0.21 |
| L24.9 | Maximum-entropy flow regularization | Paper-inspired (Shannon 1948) | 0.08 | 0.03 | 0.16 | 0.20 |
| L24.10 | Directed-graph equilibrium rank transfer | Patent-inspired (US6285999B1, expired) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L24.1 Heat-kernel PageRank diffusion

* **Origin:** paper-inspired (Chung 2007).
* **What it does:** Simulates continuous-time heat diffusion from a source page
  across the normalized link-graph Laplacian for a tunable diffusion time,
  scoring candidates by how smoothly topical heat transfers between them
  across multiple short paths.
* **Sources:** Fan Chung, *The heat kernel as the pagerank of a graph*, PNAS
  104(50), 2007, pages 19735 to 19740, DOI 10.1073/pnas.0708838104.
* **Clean-room note:** Uses the published truncated Poisson-weighted random
  walk heat-kernel approximation, written independently in Java during
  `Heavy-JVM` with sparse matrix-vector steps.
* **Settings:** `l24.heat.time_t` (default 2.0, limits 0.5 to 6.0),
  `l24.heat.max_terms` (default 12, limits 5 to 30).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Smooth,
  multi-path topical proximity less brittle than single shortest paths.
* **Tests:** two nodes connected by three 2-hop paths score higher than two
  nodes connected by a single 2-hop path.
* **Verified:** 2026-12-03.

### L24.2 Multi-scale diffusion-map proximity

* **Origin:** paper-inspired (Coifman & Lafon 2006).
* **What it does:** Projects pages into a low-dimensional spectral diffusion
  coordinate space built from the top eigenvectors of the Markov transition
  matrix, scoring candidate link pairs by Euclidean diffusion distance across
  chosen time scales.
* **Sources:** Ronald R. Coifman and Stephane Lafon, *Diffusion maps*, Applied
  and Computational Harmonic Analysis 21(1), 2006, pages 5 to 30, DOI
  10.1016/j.acha.2006.04.006.
* **Clean-room note:** Uses the published Markov-operator diffusion-coordinate
  distance concept, computed independently in Java using truncated Lanczos
  eigenvectors during `Heavy-JVM` and SIMD Vector API lookups live.
* **Settings:** `l24.diffmap.dimensions` (default 32, limits 8 to 64),
  `l24.diffmap.scale_steps` (default 3, limits 1 to 8).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Captures
  coarse-to-fine manifold proximity across large forum graphs.
* **Tests:** pages in the same manifold branch have smaller diffusion distance
  than pages separated by a sparse bridge.
* **Verified:** 2026-12-03.

### L24.3 Effective-resistance bottleneck relief

* **Origin:** paper-inspired (Spielman & Srivastava 2011).
* **What it does:** Estimates electrical effective resistance between candidate
  source and destination pairs using Johnson-Lindenstrauss random projections
  on the graph Laplacian, rewarding links that relieve high-resistance
  bottlenecks between related subtopics.
* **Sources:** Daniel A. Spielman and Nikhil Srivastava, *Graph Sparsification
  by Effective Resistances*, SIAM Journal on Computing 40(6), 2011, pages 1913
  to 1926, DOI 10.1137/080734029.
* **Clean-room note:** Uses the published approximate effective-resistance
  embedding concept, implemented independently in Java with a seeded
  conjugate-gradient Laplacian solver during `Heavy-JVM`; disconnected pairs
  or zero-degree nodes use an explicit zero-denominator guard returning a
  capped finite score (never `NaN`/`Infinity`, Gap 260 / ADR-0097).
* **Settings:** `l24.resist.jl_projections` (default 24, limits 8 to 64),
  `l24.resist.cg_tolerance` (default 0.001, limits 0.0001 to 0.01).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Targets
  structural link bottlenecks directly.
* **Tests:** a pair connected only by a single bridge edge exhibits higher
  effective resistance (and higher relief gain) than a pair inside a clique;
  disconnected or zero-degree inputs return bounded finite scores with zero
  `NaN`.
* **Verified:** 2026-12-04.

### L24.4 Kirchhoff total-resistance reduction

* **Origin:** paper-inspired (Klein & Randic 1993).
* **What it does:** Computes the marginal drop in a topic cluster's Kirchhoff
  resistance index when a candidate edge is added, preferring links that reduce
  overall average electrical distance across the entire cluster rather than
  only helping one node. To eliminate `O(V^3)` compute bombs inside `Heavy-JVM`
  (Gap 260 / ADR-0097), dense Laplacian pseudoinverse with Sherman-Morrison
  updates runs strictly on induced cluster subgraphs of `<= 500` nodes
  (`l24.kirchhoff.max_cluster_nodes` hard cap `500`); any cluster above `500`
  nodes switches automatically to sparse iterative conjugate-gradient /
  Hutchinson stochastic trace estimation under `M5.4`'s nightly CPU budget.
* **Sources:** D. J. Klein and M. Randic, *Resistance distance*, Journal of
  Mathematical Chemistry 12(1), 1993, pages 81 to 95, DOI 10.1007/BF01164627.
* **Clean-room note:** Uses the published resistance-distance sum concept,
  computed independently in Java via rank-one Sherman-Morrison updates on
  cluster-level Laplacian pseudoinverses for `<= 500` nodes and sparse
  iterative CG / Hutchinson trace estimation above `500` nodes during
  `Heavy-JVM` with explicit zero-denominator guards.
* **Settings:** `l24.kirchhoff.max_cluster_nodes` (default 500, limits 100 to
  500; dense pseudoinverse cap per Gap 260 / ADR-0097),
  `l24.kirchhoff.norm_floor` (default 0.01, limits 0.001 to 0.10).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Optimizes
  whole-cluster crawl and reader flow efficiency.
* **Tests:** adding a chord across a long path graph reduces the Kirchhoff
  index strictly more than adding a parallel edge at one endpoint; a 501-node
  cluster switches cleanly to iterative CG / Hutchinson estimation without
  dense inversion or OOM.
* **Verified:** 2026-12-04.

### L24.5 Free-energy randomized shortest path

* **Origin:** paper-inspired (Kivimaki, Shimbo & Saerens 2014).
* **What it does:** Interpolates smoothly via inverse temperature between pure
  shortest-path navigation and unbiased random-walk exploration, scoring
  candidates that reduce expected reader navigation free energy across the
  forum graph.
* **Sources:** Ilkka Kivimaki, Masashi Shimbo, and Marco Saerens, *Developments
  in the theory of randomized shortest paths with a comparison of graph node
  distances*, Physica A 393, 2014, pages 600 to 616, DOI
  10.1016/j.physa.2013.09.016.
* **Clean-room note:** Uses the published Helmholtz free-energy graph distance
  concept, written independently in Java with bounded inverse-temperature
  matrix iterations during `Heavy-JVM`.
* **Settings:** `l24.freeenergy.beta` (default 1.5, limits 0.2 to 5.0),
  `l24.freeenergy.max_hops` (default 6, limits 3 to 12).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Bridges
  strict shortest-path routing and multi-path random-walk intuition.
* **Tests:** at low `l24.freeenergy.beta` scores track multi-path density; at
  high `l24.freeenergy.beta` scores converge toward shortest-path distance.
* **Verified:** 2026-12-03.

### L24.6 Simulated-annealing layout energy

* **Origin:** paper-inspired (Kirkpatrick, Gelatt & Vecchi 1983).
* **What it does:** Evaluates a batch of candidate placements for a topic group
  against a global link-layout energy function (combining topical relevance,
  depth balance, and anchor spread), using a deterministic cooled annealing
  pass during `Heavy-JVM` to escape greedy local optima.
* **Sources:** S. Kirkpatrick, C. D. Gelatt Jr., and M. P. Vecchi,
  *Optimization by Simulated Annealing*, Science 220(4598), 1983, pages 671 to
  680, DOI 10.1126/science.220.4598.671.
* **Clean-room note:** Uses the published Metropolis cooling schedule concept,
  implemented independently in Java with an injected seeded RNG (Part 26) and
  deterministic iteration cap.
* **Settings:** `l24.anneal.initial_temp` (default 1.0, limits 0.2 to 5.0),
  `l24.anneal.cooling_rate` (default 0.92, limits 0.80 to 0.99).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Improves
  joint batch link selections beyond one-link-at-a-time greedy picks.
* **Tests:** same seed and input batch always produce identical layout energy
  scores; final layout energy is less than or equal to initial greedy layout.
* **Verified:** 2026-12-03.

### L24.7 Potts spin-glass topic alignment

* **Origin:** paper-inspired (Reichardt & Bornholdt 2006).
* **What it does:** Represents each topic cluster as a Potts spin state and
  computes the Hamiltonian coupling energy of placing a link between source and
  destination, favoring ferromagnetic intra-topic cohesion while allowing
  controlled bridge couplings where semantic affinity overcomes the penalty.
* **Sources:** Jorg Reichardt and Stefan Bornholdt, *Statistical mechanics of
  community detection*, Physical Review E 74(1), 2006, 016110, DOI
  10.1103/PhysRevE.74.016110.
* **Clean-room note:** Uses the published Potts-model community Hamiltonian
  concept, implemented independently in Java over C4/L16 cluster assignments.
* **Settings:** `l24.potts.resolution_gamma` (default 1.0, limits 0.4 to 2.5),
  `l24.potts.bridge_coupling` (default 0.25, limits 0.05 to 0.60).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Enforces
  physically grounded topical cohesion across the link graph.
* **Tests:** intra-cluster links yield lower Hamiltonian energy (higher score)
  than random cross-cluster edges with equal degree.
* **Verified:** 2026-12-03.

### L24.8 Thermal subgraph communicability

* **Origin:** paper-inspired (Estrada & Hatano 2008).
* **What it does:** Sums factorial-weighted walk counts of all lengths via the
  matrix exponential of the adjacency matrix at inverse thermal bath
  temperature, measuring how richly two pages communicate through both direct
  and indirect shared neighborhoods.
* **Sources:** Ernesto Estrada and Naomichi Hatano, *Communicability in complex
  networks*, Physical Review E 77(3), 2008, 036111, DOI
  10.1103/PhysRevE.77.036111.
* **Clean-room note:** Uses the published spectral matrix-exponential
  communicability concept, approximated cleanly in Java via truncated Chebyshev
  polynomial expansion during `Heavy-JVM`.
* **Settings:** `l24.comm.inverse_temp` (default 0.50, limits 0.10 to 1.50),
  `l24.comm.poly_degree` (default 10, limits 4 to 20).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Distinguishes
  tightly woven topic peers from weakly touching neighbors.
* **Tests:** nodes sharing multiple 2-hop and 3-hop paths score higher on
  communicability than nodes sharing a single 3-hop path.
* **Verified:** 2026-12-03.

### L24.9 Maximum-entropy flow regularization

* **Origin:** paper-inspired (Shannon 1948).
* **What it does:** Applies an entropy-regularized target flow distribution
  across outgoing link slots so candidate weights stay smooth and avoid
  collapsing onto a single deterministic target when multiple good guides exist.
* **Sources:** Claude E. Shannon, *A Mathematical Theory of Communication*, Bell
  System Technical Journal 27(3), 1948, pages 379 to 423, DOI
  10.1002/j.1538-7305.1948.tb01338.x.
* **Clean-room note:** Uses the published maximum-entropy distribution
  principle, implemented independently in Java as an entropic regularization
  term over candidate score distributions.
* **Settings:** `l24.entropy.temperature` (default 0.30, limits 0.05 to 1.00),
  `l24.entropy.min_bits` (default 1.0, limits 0.2 to 3.0).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Keeps
  outgoing link equity evenly diffused across deserving targets.
* **Tests:** increasing `l24.entropy.temperature` raises the Shannon entropy of
  the normalized candidate probability distribution monotonically.
* **Verified:** 2026-12-03.

### L24.10 Directed-graph equilibrium rank transfer

* **Origin:** patent-inspired (`US6285999B1`).
* **What it does:** Computes the marginal change in stationary random-walk
  equilibrium rank on a target page and its cluster when a candidate directed
  edge is added, rewarding links from high-equilibrium sources to deserving
  under-ranked destinations without over-draining the source.
* **Sources:** Patent `US6285999B1`, *Method for node ranking in a linked
  database*, inventor Lawrence Page, assignee The Board of Trustees of the
  Leland Stanford Junior University, filed 1998-01-09 (priority 1997-01-10),
  granted 2001-09-04, status on 2026-12-03: Expired - Lifetime. Independent
  claims cover assigning a rank score to each node in a linked database by
  iteratively combining the ranks of linking nodes divided by their outbound
  link counts with a damping factor. (Reviewed independent claim 1 and patent
  abstract on Google Patents; did not copy specification formulas or wording.)
* **Clean-room note:** Inspired by the published stationary random-walk
  equilibrium concept on directed graphs; Meanders writes its own damped power
  iteration and marginal rank-transfer delta in Java over the forum's internal
  link graph only, without copying any claims, wording, or external web
  crawler logic. Meanders never claims how any search engine ranks pages.
* **Settings:** `l24.eqrank.damping` (default 0.85, limits 0.70 to 0.95),
  `l24.eqrank.power_iters` (default 40, limits 15 to 100).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Quantifies
  internal link-equity flow directly from source to destination.
* **Tests:** linking from a high-rank pillar to an orphan page yields a larger
  marginal equilibrium gain than linking from a zero-inbound leaf.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l24.<number>` (for example
  `methods.l24.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, Laplacian solver iteration counts, cache
  hit ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
