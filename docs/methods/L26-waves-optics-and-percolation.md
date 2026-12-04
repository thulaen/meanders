# Family L26: waves, optics and percolation (physics)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This physics-inspired family brings percolation phase transitions, graph signal
processing, spectral wavelets, coupled-oscillator synchronization, and optical
Fermat shortest-effort paths to internal linking. It identifies the exact edges
that connect fragmented components above the percolation threshold, filters
high-frequency topical noise via graph wavelets, prevents destructive
redundancy interference, and routes readers along least-effort topical geodesics.

All ten methods are paper-inspired from primary peer-reviewed literature and
implemented clean-room in Java using JGraphT and the Java Vector API. Under the
two-speed execution architecture (ADR-0091, Part 34), percolation thresholds,
$k$-core shells, spectral wavelet filters, and Fermat geodesic potentials
pre-compute during the nightly `Heavy-JVM` window into PostgreSQL and Caffeine
lookup tables; daytime candidate scoring reads those tables in parallel via
`StructuredTaskScope` inside the live latency budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L26 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L26.1 | Bond-percolation connectivity threshold | Paper-inspired (Broadbent & Hammersley 1957) | 0.12 | 0.04 | 0.22 | 0.26 |
| L26.2 | Union-find giant-component bridge gain | Paper-inspired (Newman & Ziff 2000) | 0.12 | 0.04 | 0.22 | 0.26 |
| L26.3 | k-core shell spreader centrality | Paper-inspired (Kitsak et al. 2010) | 0.11 | 0.04 | 0.20 | 0.24 |
| L26.4 | Explosive-percolation product-rule pacing | Paper-inspired (Achlioptas et al. 2009) | 0.11 | 0.04 | 0.20 | 0.24 |
| L26.5 | Spectral graph wavelet multi-scale match | Paper-inspired (Hammond et al. 2011) | 0.10 | 0.03 | 0.18 | 0.22 |
| L26.6 | Low-pass graph signal denoising | Paper-inspired (Shuman et al. 2013) | 0.10 | 0.03 | 0.18 | 0.22 |
| L26.7 | Error-and-attack percolation resilience | Paper-inspired (Albert et al. 2000) | 0.09 | 0.03 | 0.17 | 0.21 |
| L26.8 | Fermat density-weighted shortest effort | Paper-inspired (Groisman et al. 2022) | 0.09 | 0.03 | 0.17 | 0.21 |
| L26.9 | Kuramoto phase-locked topic resonance | Paper-inspired (Kuramoto 1975) | 0.08 | 0.03 | 0.16 | 0.20 |
| L26.10 | Wave-interference redundancy cancellation | Paper-inspired (Strogatz 2000) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L26.1 Bond-percolation connectivity threshold

* **Origin:** paper-inspired (Broadbent & Hammersley 1957).
* **What it does:** Evaluates each topic section's active link density against
  the critical bond-percolation threshold needed for a giant crawlable
  component, boosting links inside under-percolated sections until every
  valuable thread joins the connected backbone.
* **Sources:** S. R. Broadbent and J. M. Hammersley, *Percolation processes: I.
  Crystals and mazes*, Mathematical Proceedings of the Cambridge Philosophical
  Society 53(3), 1957, pages 629 to 641, DOI 10.1017/S0305004100032680.
* **Clean-room note:** Uses the published critical bond-occupancy connectivity
  concept, implemented independently in Java over section-level degree moments
  during `Heavy-JVM`.
* **Settings:** `l26.perc.min_giant_share` (default 0.90, limits 0.70 to
  0.99), `l26.perc.edge_survival_prob` (default 0.80, limits 0.50 to 0.95).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Ensures
  every topic section crosses into full connected navigability.
* **Tests:** a fragmented section with 40% giant-component share scores higher
  for bridging candidates than an already 98%-connected section.
* **Verified:** 2026-12-03.

### L26.2 Union-find giant-component bridge gain

* **Origin:** paper-inspired (Newman & Ziff 2000).
* **What it does:** Runs fast disjoint-set percolation trajectories over the
  forum link graph to measure how much each candidate link accelerates merging
  disconnected topic islands into the giant component.
* **Sources:** M. E. J. Newman and R. M. Ziff, *Efficient Monte Carlo Algorithm
  and High-Precision Results for Percolation*, Physical Review Letters 85(19),
  2000, pages 4104 to 4107, DOI 10.1103/PhysRevLett.85.4104.
* **Clean-room note:** Uses the published incremental union-find percolation
  sweep concept, written independently in Java with a fixed seeded permutation
  during `Heavy-JVM`.
* **Settings:** `l26.nz.sweep_trials` (default 20, limits 5 to 100),
  `l26.nz.min_island_size` (default 2, limits 1 to 10).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Targets
  exact bridge edges that absorb isolated thread islands.
* **Tests:** a candidate linking a 10-node island to the giant component
  outscores an internal edge inside the giant component.
* **Verified:** 2026-12-03.

### L26.3 k-core shell spreader centrality

* **Origin:** paper-inspired (Kitsak et al. 2010).
* **What it does:** Computes each page's $k$-core decomposition shell index to
  identify structurally embedded core spreaders rather than mere high-degree
  peripheral directories, boosting links that connect outer shells to genuine
  inner topic cores.
* **Sources:** Maksim Kitsak, Lazaros K. Gallos, Shlomo Havlin, Fredrik
  Liljeros, Lev Muchnik, H. Eugene Stanley, and Hernan A. Makse,
  *Identification of influential spreaders in complex networks*, Nature Physics
  6(11), 2010, pages 888 to 893, DOI 10.1038/nphys1746.
* **Clean-room note:** Uses the published $k$-shell peeling decomposition
  concept, written independently in linear time in Java over JGraphT adjacency
  lists.
* **Settings:** `l26.kcore.target_shell_gap` (default 2, limits 1 to 5),
  `l26.kcore.max_shell_cap` (default 25, limits 5 to 100).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Surfaces
  truly central reference guides over noisy high-outlink lists.
* **Tests:** a core node in shell 5 outscores a peripheral star-center node of
  equal raw degree sitting in shell 1.
* **Verified:** 2026-12-03.

### L26.4 Explosive-percolation product-rule pacing

* **Origin:** paper-inspired (Achlioptas, D'Souza & Spencer 2009).
* **What it does:** Compares candidate links using a product-rule component-size
  regularizer so early placements prefer growing balanced medium-sized topic
  clusters rather than prematurely swallowing everything into one megahub.
* **Sources:** Dimitris Achlioptas, Raissa M. D'Souza, and Joel Spencer,
  *Explosive Percolation in Random Networks*, Science 323(5920), 2009, pages
  1453 to 1455, DOI 10.1126/science.1167782.
* **Clean-room note:** Uses the published Achlioptas product-rule component-size
  comparison, implemented independently in Java over C4/L16 subcluster sizes.
* **Settings:** `l26.explosive.balance_weight` (default 0.30, limits 0.05 to
  0.80), `l26.explosive.max_product_norm` (default 10000, limits 500 to 100000).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Encourages
  even, healthy growth of all topic clusters before cross-merging them.
* **Tests:** given two equally relevant candidates, the one joining two smaller
  components scores higher on balance than one attaching to the largest hub.
* **Verified:** 2026-12-03.

### L26.5 Spectral graph wavelet multi-scale match

* **Origin:** paper-inspired (Hammond, Vandergheynst & Gribonval 2011).
* **What it does:** Computes localized spectral graph wavelet coefficients at
  fine, medium, and coarse scales via Chebyshev polynomial approximation so
  candidates match both narrow thread context and broader parent-section context.
* **Sources:** David K. Hammond, Pierre Vandergheynst, and Remi Gribonval,
  *Wavelets on graphs via spectral graph theory*, Applied and Computational
  Harmonic Analysis 30(2), 2011, pages 129 to 150, DOI
  10.1016/j.acha.2010.04.005.
* **Clean-room note:** Uses the published Chebyshev-polynomial spectral graph
  wavelet localization concept, implemented independently in Java during
  `Heavy-JVM` with Vector API dot-product lookups live.
* **Settings:** `l26.wavelet.num_scales` (default 3, limits 2 to 5),
  `l26.wavelet.chebyshev_order` (default 8, limits 4 to 16).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Captures
  multi-resolution structural context around each thread.
* **Tests:** pages with similar local and regional wavelet signatures score
  higher than pages matching only at global coarse scale.
* **Verified:** 2026-12-03.

### L26.6 Low-pass graph signal denoising

* **Origin:** paper-inspired (Shuman et al. 2013).
* **What it does:** Applies a spectral low-pass graph filter to noisy page-level
  GSC/GA4 performance signals across the topic neighborhood so links do not
  chase single-week statistical spikes on isolated pages.
* **Sources:** David I. Shuman, Sunil K. Narang, Pascal Frossard, Antonio
  Ortega, and Pierre Vandergheynst, *The Emerging Field of Signal Processing on
  Graphs: Extending High-Dimensional Data Analysis to Networks and Other
  Irregular Domains*, IEEE Signal Processing Magazine 30(3), 2013, pages 83 to
  98, DOI 10.1109/MSP.2012.2235192.
* **Clean-room note:** Uses the published graph-Laplacian smoothness and
  low-pass frequency filtering concept, implemented independently in Java over
  first-party page engagement signals.
* **Settings:** `l26.gsp.cutoff_lambda` (default 0.40, limits 0.10 to 1.00),
  `l26.gsp.filter_steps` (default 3, limits 1 to 8).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Smooths
  noisy forum metrics across topic peers without erasing true local winners.
* **Tests:** a one-day outlier spike on a single node is attenuated while a
  sustained neighborhood-wide trend is preserved.
* **Verified:** 2026-12-03.

### L26.7 Error-and-attack percolation resilience

* **Origin:** paper-inspired (Albert, Jeong & Barabasi 2000).
* **What it does:** Tests topic-cluster resilience against targeted removal of
  top-degree threads (such as a locked mega-thread or archived pinned post),
  rewarding candidate links that create bypass paths around over-concentrated
  single-point-of-failure hubs.
* **Sources:** Reka Albert, Hawoong Jeong, and Albert-Laszlo Barabasi, *Error
  and attack tolerance of complex networks*, Nature 406(6794), 2000, pages 378
  to 382, DOI 10.1038/35019019.
* **Clean-room note:** Uses the published hub-attack percolation fragility
  measure, computed independently in Java by simulating top-k hub removal on
  each topic cluster during `Heavy-JVM`.
* **Settings:** `l26.attack.top_hub_fraction` (default 0.05, limits 0.01 to
  0.15), `l26.attack.bypass_bonus` (default 0.30, limits 0.05 to 0.80).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Prevents
  hub-and-spoke clusters from collapsing when one big thread goes stale.
* **Tests:** a bypass edge connecting two spokes that would disconnect if their
  shared hub were removed scores higher than another edge into the hub.
* **Verified:** 2026-12-03.

### L26.8 Fermat density-weighted shortest effort

* **Origin:** paper-inspired (Groisman, Jonckheere & Sapienza 2022).
* **What it does:** Applies an optical-refraction Fermat distance metric over
  embedding space where dense, well-supported topic regions act like high-speed
  media and sparse off-topic gaps act like slow refractive barriers, favoring
  links that stay on natural dense topical geodesics.
* **Sources:** Pablo Groisman, Matthieu Jonckheere, and Facundo Sapienza,
  *Nonhomogeneous Euclidean first-passage percolation and distance learning*,
  Bernoulli 28(1), 2022, pages 255 to 276, DOI 10.3150/21-BEJ1341.
* **Clean-room note:** Uses the published density-powered Fermat shortest-path
  distance concept, computed independently in Java over k-NN embedding graphs
  with power exponent $p > 1$ during `Heavy-JVM`.
* **Settings:** `l26.fermat.power_p` (default 2.0, limits 1.2 to 4.0),
  `l26.fermat.knn_k` (default 12, limits 5 to 30).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Prefers
  links along continuous reader-understood topical manifolds over jarring leaps.
* **Tests:** two pages joined by a dense chain of intermediate threads have
  smaller Fermat distance than two pages at equal Euclidean distance across an
  empty topical gap.
* **Verified:** 2026-12-03.

### L26.9 Kuramoto phase-locked topic resonance

* **Origin:** paper-inspired (Kuramoto 1975).
* **What it does:** Assigns each thread a seasonal and discussion-cadence phase
  from its rolling weekly search-impression cycle, rewarding links between
  pages that peak in phase (synchronized seasonal guides) rather than linking a
  winter maintenance thread to an out-of-season summer topic.
* **Sources:** Yoshiki Kuramoto, *Self-entrainment of a population of coupled
  non-linear oscillators*, International Symposium on Mathematical Problems in
  Theoretical Physics, Lecture Notes in Physics 39, Springer, 1975, pages 420
  to 422, DOI 10.1007/BFb0013365.
* **Clean-room note:** Uses the published phase-coherence order parameter
  concept, computed independently in Java from 52-week Search Console cyclical
  phase angles; returns `"not run"` during Day 1–60 cold start whenever history
  is shorter than `l26.kuramoto.min_history_weeks` or total impressions are
  zero (zero `NaN`/0-div, Gap 260 / ADR-0097).
* **Settings:** `l26.kuramoto.coupling_k` (default 0.50, limits 0.10 to 1.50),
  `l26.kuramoto.min_history_weeks` (default 26, limits 12 to 52).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Aligns
  seasonal and cyclical internal links with active reader demand waves.
* **Tests:** two threads with synchronized 52-week impression peaks score
  higher phase coherence than two threads six months out of phase.
* **Verified:** 2026-12-03.

### L26.10 Wave-interference redundancy cancellation

* **Origin:** paper-inspired (Strogatz 2000).
* **What it does:** Models candidate anchor-destination vectors in a source
  post as superposed waves; candidates carrying distinct complementary
  subtopic phases interfere constructively, while near-duplicate candidates in
  the same slot undergo destructive interference suppression.
* **Sources:** Steven H. Strogatz, *From Kuramoto to Crawford: exploring the
  onset of synchronization in populations of coupled oscillators*, Physica D
  143(1-4), 2000, pages 1 to 20, DOI 10.1016/S0167-2789(00)00094-4.
* **Clean-room note:** Uses the published phase-superposition coherence
  analysis concept, adapted independently in Java as an orthogonal-phase bonus
  and duplicate-phase damping score across candidate sets on one source post.
* **Settings:** `l26.wave.interference_alpha` (default 0.40, limits 0.10 to
  0.80), `l26.wave.redundancy_cosine` (default 0.85, limits 0.65 to 0.95).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  two links in the same post from competing for the exact same reader intent.
* **Tests:** adding a second link with cosine similarity 0.95 to an existing
  link on the same post receives destructive damping compared to an orthogonal
  companion guide.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l26.<number>` (for example
  `methods.l26.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, giant-component percolation ratio, cache
  hit ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
