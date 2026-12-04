# Family L25: fields, gravity and mechanics (physics)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This physics-inspired family models internal-link placement using classical
fields, gravitational attraction, electrostatic repulsion, elastic spring
networks, harmonic potentials, and spectral mechanics. High-authority pages
exert gravitational pull on semantically nearby threads, electrostatic
repulsion spaces links cleanly across paragraphs and targets to prevent
clutter, and spring-equilibrium models flag strained or missing connections in
the forum's semantic layout.

All ten methods are paper-inspired from primary peer-reviewed literature and
implemented clean-room in Java using JGraphT and the Java Vector API. Under the
two-speed execution architecture (ADR-0091, Part 34), harmonic potentials,
Laplacian eigenmaps, and force-equilibrium coordinates pre-compute during the
nightly `Heavy-JVM` window into PostgreSQL and Caffeine lookup tables; daytime
candidate scoring reads those tables in parallel via `StructuredTaskScope`
inside the live latency budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L25 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L25.1 | Gravitational page-attraction score | Paper-inspired (Zipf 1946) | 0.12 | 0.04 | 0.22 | 0.26 |
| L25.2 | Force-directed attraction-repulsion balance | Paper-inspired (Fruchterman & Reingold 1991) | 0.12 | 0.04 | 0.22 | 0.26 |
| L25.3 | Elastic spring-energy stress reduction | Paper-inspired (Kamada & Kawai 1989) | 0.11 | 0.04 | 0.20 | 0.24 |
| L25.4 | Harmonic electric-potential current flow | Paper-inspired (Doyle & Snell 1984) | 0.11 | 0.04 | 0.20 | 0.24 |
| L25.5 | Laplacian eigenmap geometric proximity | Paper-inspired (Belkin & Niyogi 2003) | 0.10 | 0.03 | 0.18 | 0.22 |
| L25.6 | Normalized spectral gap connectivity | Paper-inspired (Chung 1997) | 0.10 | 0.03 | 0.18 | 0.22 |
| L25.7 | Gravitational search mass-field weighting | Paper-inspired (Rashedi et al. 2009) | 0.09 | 0.03 | 0.17 | 0.21 |
| L25.8 | Inverse-square luminosity attraction | Paper-inspired (Yang 2009) | 0.09 | 0.03 | 0.17 | 0.21 |
| L25.9 | Inertial velocity-field momentum | Paper-inspired (Kennedy & Eberhart 1995) | 0.08 | 0.03 | 0.16 | 0.20 |
| L25.10 | Electrostatic link-clutter repulsion | Paper-inspired (Yang & Deb 2009) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L25.1 Gravitational page-attraction score

* **Origin:** paper-inspired (Zipf 1946).
* **What it does:** Scores each source-destination pair proportionally to the
  product of their normalized content-quality masses divided by a softened
  power of their semantic and structural distance, favoring strong links
  between substantial, closely related pages.
* **Sources:** George Kingsley Zipf, *The P1 P2 / D Hypothesis: On the
  Intercity Movement of Persons*, American Sociological Review 11(6), 1946,
  pages 677 to 686, DOI 10.2307/2087063.
* **Clean-room note:** Uses the published inverse-distance gravity interaction
  principle, implemented independently in Java using C8 quality mass and
  embedding-plus-hop distance with a positive softening radius.
* **Settings:** `l25.gravity.distance_power` (default 1.5, limits 1.0 to 2.5),
  `l25.gravity.softening_eps` (default 0.10, limits 0.02 to 0.50).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Clean
  physical baseline combining page mass with topical closeness.
* **Tests:** doubling semantic distance strictly lowers gravitational score;
  zero distance never causes divide-by-zero because of `l25.gravity.softening_eps`.
* **Verified:** 2026-12-03.

### L25.2 Force-directed attraction-repulsion balance

* **Origin:** paper-inspired (Fruchterman & Reingold 1991).
* **What it does:** Combines attractive spring force between semantically close
  pages with repulsive force between pages that already share dense link
  neighborhoods, surfacing clean missing links while pushing back against
  cluttered over-linked pairs.
* **Sources:** Thomas M. J. Fruchterman and Edward M. Reingold, *Graph Drawing
  by Force-directed Placement*, Software: Practice and Experience 21(11), 1991,
  pages 1129 to 1164, DOI 10.1002/spe.4380211102.
* **Clean-room note:** Uses the published attraction-versus-repulsion force
  equilibrium concept, implemented independently in Java over local 2-hop
  neighborhoods during `Heavy-JVM`.
* **Settings:** `l25.fr.ideal_distance` (default 1.0, limits 0.5 to 2.5),
  `l25.fr.repulsion_weight` (default 0.40, limits 0.10 to 0.90).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Naturally
  balances topical pull against link-neighborhood crowding.
* **Tests:** adding a link between two semantically close but graph-distant
  pages yields net attractive gain; adding an edge inside a saturated clique
  triggers net repulsion.
* **Verified:** 2026-12-03.

### L25.3 Elastic spring-energy stress reduction

* **Origin:** paper-inspired (Kamada & Kawai 1989).
* **What it does:** Compares the graph shortest-path distance between two pages
  against their ideal semantic distance, treating large mismatches (semantically
  close yet many clicks apart) as high elastic spring stress that a candidate
  internal link relieves.
* **Sources:** Tomihisa Kamada and Satoru Kawai, *An algorithm for drawing
  general undirected graphs*, Information Processing Letters 31(1), 1989, pages
  7 to 15, DOI 10.1016/0020-0190(89)90102-6.
* **Clean-room note:** Uses the published spring-stress energy between ideal
  and actual pairwise distances, computed independently in Java over sampled
  cluster pairs during `Heavy-JVM`.
* **Settings:** `l25.spring.stiffness_k` (default 1.0, limits 0.25 to 3.0),
  `l25.spring.max_hop_cap` (default 8, limits 4 to 15).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Directly
  pinpoints semantically close pages stranded far apart in the link graph.
* **Tests:** a pair with high semantic similarity and 6-hop graph distance
  yields higher stress relief than a pair already 1 hop apart.
* **Verified:** 2026-12-03.

### L25.4 Harmonic electric-potential current flow

* **Origin:** paper-inspired (Doyle & Snell 1984).
* **What it does:** Solves a harmonic electric-network potential from high-
  impression search landing pages (high voltage) to target conversion/answer
  guides (sink potential), rewarding candidates aligned with positive net
  current flow down the potential gradient.
* **Sources:** Peter G. Doyle and J. Laurie Snell, *Random Walks and Electric
  Networks*, Carus Mathematical Monographs 22, Mathematical Association of
  America, 1984, ISBN 9780883850244.
* **Clean-room note:** Uses the published harmonic-function and electric
  current-flow analogy for random walks, written independently in Java via
  iterative relaxation over the internal link graph during `Heavy-JVM`.
* **Settings:** `l25.harmonic.relax_iters` (default 50, limits 15 to 150),
  `l25.harmonic.min_voltage_drop` (default 0.02, limits 0.005 to 0.20).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Aligns
  internal links with natural authority flow from entry pages to target guides.
* **Tests:** edges oriented from higher-potential landing threads to lower-
  potential answer hubs score strictly higher than flat equipotential edges.
* **Verified:** 2026-12-03.

### L25.5 Laplacian eigenmap geometric proximity

* **Origin:** paper-inspired (Belkin & Niyogi 2003).
* **What it does:** Embeds forum pages onto the low-frequency eigenvectors of
  the combined semantic-plus-link graph Laplacian so candidates that lie close
  on the intrinsic manifold score high even when raw keywords differ.
* **Sources:** Mikhail Belkin and Partha Niyogi, *Laplacian Eigenmaps for
  Dimensionality Reduction and Data Representation*, Neural Computation 15(6),
  2003, pages 1373 to 1396, DOI 10.1162/089976603321780317.
* **Clean-room note:** Uses the published graph-Laplacian manifold embedding
  concept, computed independently in Java using sparse iterative Lanczos /
  Arnoldi top-`k` eigensolvers bounded by `M5.4`'s per-family wall-clock cap
  during `Heavy-JVM` (never dense `O(V^3)` eigendecomposition; Gap 260 /
  ADR-0097) and scored live with Vector API SIMD distance kernels.
* **Settings:** `l25.eigenmap.components` (default 24, limits 8 to 64),
  `l25.eigenmap.knn_neighbors` (default 15, limits 5 to 40).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Preserves
  local topic geometry across multi-hop forum discussions.
* **Tests:** pages belonging to the same local topic manifold have strictly
  smaller eigenmap distance than unrelated pages.
* **Verified:** 2026-12-03.

### L25.6 Normalized spectral gap connectivity

* **Origin:** paper-inspired (Chung 1997).
* **What it does:** Evaluates how much a candidate link improves the algebraic
  connectivity (second-smallest normalized Laplacian eigenvalue, Cheeger
  bottleneck indicator) of a topic cluster, boosting links that heal weak
  cuts inside a cluster.
* **Sources:** Fan R. K. Chung, *Spectral Graph Theory*, CBMS Regional
  Conference Series in Mathematics 92, American Mathematical Society, 1997,
  DOI 10.1090/cbms/092.
* **Clean-room note:** Uses the published normalized Laplacian Fiedler-vector
  sensitivity estimate (squared difference across the Fiedler vector entries),
  computed independently in Java per topic cluster during `Heavy-JVM`.
* **Settings:** `l25.spectral.fiedler_iters` (default 40, limits 10 to 120),
  `l25.spectral.min_cluster_size` (default 6, limits 4 to 20).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Heals
  structural choke points inside large topic clusters.
* **Tests:** an edge bridging the two halves of a barbell graph yields the
  highest Fiedler sensitivity score among all missing edges.
* **Verified:** 2026-12-03.

### L25.7 Gravitational search mass-field weighting

* **Origin:** paper-inspired (Rashedi, Nezamabadi-pour & Saryazdi 2009).
* **What it does:** Converts multi-metric page fitness (impressions, click
  potential, C8 quality, and freshness) into inertial versus active
  gravitational masses so strong authoritative targets pull incoming links
  proportionally without letting stale legacy pages dominate forever.
* **Sources:** Esmat Rashedi, Hossein Nezamabadi-pour, and Saeid Saryazdi,
  *GSA: A Gravitational Search Algorithm*, Information Sciences 179(13), 2009,
  pages 2232 to 2248, DOI 10.1016/j.ins.2009.03.004.
* **Clean-room note:** Uses the published fitness-to-gravitational-mass mapping
  with time-decaying gravitational constant, implemented independently in Java
  over normalized C8/C13/C12 page scores.
* **Settings:** `l25.gsa.g0_scale` (default 1.0, limits 0.2 to 3.0),
  `l25.gsa.decay_alpha` (default 0.15, limits 0.02 to 0.50).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Integrates
  multi-dimensional page quality cleanly into field-based link scoring.
* **Tests:** a page with higher composite fitness gets strictly higher active
  mass; all-equal pages produce uniform mass without divide-by-zero.
* **Verified:** 2026-12-03.

### L25.8 Inverse-square luminosity attraction

* **Origin:** paper-inspired (Yang 2009).
* **What it does:** Models a destination page's perceived brightness as its
  answer clarity attenuated exponentially by topical absorption distance, so
  clear guides shine brightly to nearby threads while fading naturally across
  unrelated forum categories.
* **Sources:** Xin-She Yang, *Firefly Algorithms for Multimodal Optimization*,
  Stochastic Algorithms: Foundations and Applications (SAGA 2009), LNCS 5792,
  pages 169 to 178, DOI 10.1007/978-3-642-04944-6_14.
* **Clean-room note:** Uses the published light-intensity attenuation with
  absorption coefficient concept, written independently in Java over cosine
  distance and C11 answer-clarity scores.
* **Settings:** `l25.firefly.absorption_gamma` (default 1.2, limits 0.2 to
  4.0), `l25.firefly.min_luminosity` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Rewards
  clear, direct answer pages within tight topical radii.
* **Tests:** increasing `l25.firefly.absorption_gamma` sharpens preference for
  near-distance guides over distant broad hubs.
* **Verified:** 2026-12-03.

### L25.9 Inertial velocity-field momentum

* **Origin:** paper-inspired (Kennedy & Eberhart 1995).
* **What it does:** Tracks the directional momentum of a page's rising Search
  Console impressions and reader engagement across recent weeks alongside
  cluster-best targets, boosting links toward guides gaining real upward
  traction rather than lagging behind old static totals.
* **Sources:** James Kennedy and Russell Eberhart, *Particle Swarm
  Optimization*, Proceedings of IEEE International Conference on Neural
  Networks (ICNN 1995), volume 4, pages 1942 to 1948, DOI
  10.1109/ICNN.1995.488968.
* **Clean-room note:** Uses the published inertial velocity update blending
  personal-best and neighborhood-best trajectories, implemented independently
  in Java over rolling 28-day vs. 90-day first-party metric deltas.
* **Settings:** `l25.pso.inertia_w` (default 0.60, limits 0.20 to 0.90),
  `l25.pso.social_weight` (default 0.40, limits 0.10 to 0.80).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Gives
  timely support to rising guides entering top search tiers.
* **Tests:** a page with rising 28-day impressions outscores a declining page
  with equal lifetime total impressions.
* **Verified:** 2026-12-03.

### L25.10 Electrostatic link-clutter repulsion

* **Origin:** paper-inspired (Yang & Deb 2009).
* **What it does:** Treats existing links inside a source post and nearby
  paragraphs as like-charged particles that repel new candidate placements in
  the same paragraph, while using heavy-tailed step eviction to propose a fresh
  uncluttered anchor span or destination slot.
* **Sources:** Xin-She Yang and Suash Deb, *Cuckoo Search via Levy Flights*,
  Proceedings of the 2009 World Congress on Nature & Biologically Inspired
  Computing (NaBIC 2009), pages 210 to 214, DOI 10.1109/NABIC.2009.5393690.
* **Clean-room note:** Uses the published nest-replacement and spacing-escape
  heuristic combined with inverse-distance paragraph repulsion, implemented
  independently in Java over C20 paragraph offsets.
* **Settings:** `l25.repulse.min_paragraph_gap` (default 2, limits 1 to 5),
  `l25.repulse.charge_decay` (default 0.50, limits 0.15 to 0.90).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Keeps
  links visually spaced and natural across long forum posts.
* **Tests:** a candidate placed 3 paragraphs away from an existing link scores
  higher than one placed inside the same sentence or adjacent line.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l25.<number>` (for example
  `methods.l25.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, spectral/harmonic convergence iterations,
  cache hit ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
