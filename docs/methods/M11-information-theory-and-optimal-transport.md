# Family M11: information theory and optimal transport (meta-algorithm, M3 Search layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M3 Search (peer of M4 Allocation; gated by M2 Evidence; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This mathematical meta-algorithm family guides hyperparameter and weight
search using information geometry and optimal transport. It constrains step
sizes with KL and Jensen-Shannon trust regions, compares target vs. actual
link distributions via Sinkhorn optimal transport and Earth Mover's Distance,
prunes over-parameterized settings with Minimum Description Length and the
Information Bottleneck, detects subtle distribution shifts via kernel MMD, and
estimates non-linear feature dependence via k-NN mutual information.

All ten methods are paper-inspired from foundational peer-reviewed information-
theory and optimal-transport literature and implemented clean-room in Java
(Apache Commons Statistics and Numbers for distributions and special functions;
Hipparchus strictly for matrices/solvers; Java Vector API per ADR-0036, Gap 237
/ ADR-0097). Under the two-speed execution
architecture (ADR-0091, Part 34), Sinkhorn matrix scaling, MMD Gram kernels,
and k-NN mutual-information sweeps run during `Heavy-JVM` weekly search cycles.

## Weight balance (ADR-0017, ADR-0091)

Every method in M11 has a proposed starting weight, floor, ceiling, and share
cap inside the M11 information-search ensemble. Starting weights sum to 1.00
across all ten methods; no method can be set to zero or switched off by an
agent or meta-algorithm (only the owner may disable a method for safety via
M1.10). M1 guardrails can always veto or reverse M11 proposals.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M11.1 | KL-divergence trust-region weight step | Paper-inspired (Kullback & Leibler 1951) | 0.12 | 0.04 | 0.22 | 0.26 |
| M11.2 | Jensen-Shannon symmetric profile drift | Paper-inspired (Lin 1991) | 0.12 | 0.04 | 0.22 | 0.26 |
| M11.3 | Entropic Sinkhorn optimal transport | Paper-inspired (Cuturi 2013) | 0.11 | 0.04 | 0.20 | 0.24 |
| M11.4 | Regularized Wasserstein barycenter target | Paper-inspired (Peyre & Cuturi 2019) | 0.11 | 0.04 | 0.20 | 0.24 |
| M11.5 | Minimum Description Length complexity guard | Paper-inspired (Rissanen 1978) | 0.10 | 0.03 | 0.18 | 0.22 |
| M11.6 | Information Bottleneck feature compression | Paper-inspired (Tishby et al. 1999) | 0.10 | 0.03 | 0.18 | 0.22 |
| M11.7 | Maximum Mean Discrepancy kernel test | Paper-inspired (Gretton et al. 2012) | 0.09 | 0.03 | 0.17 | 0.21 |
| M11.8 | k-NN mutual information signal scorer | Paper-inspired (Kraskov et al. 2004) | 0.09 | 0.03 | 0.17 | 0.21 |
| M11.9 | Earth Mover's Distance link-flow match | Paper-inspired (Rubner et al. 2000) | 0.08 | 0.03 | 0.16 | 0.20 |
| M11.10 | Renyi alpha-entropy diversity regularizer | Paper-inspired (Renyi 1961) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M11.1 KL-divergence trust-region weight step

* **Origin:** paper-inspired (Kullback & Leibler 1951).
* **What it does:** Bounds each weekly weight-vector update inside a relative-
  entropy (KL) trust region around the incumbent champion weight simplex so
  small-weight families cannot suffer sudden extreme relative swings.
* **Sources:** S. Kullback and R. A. Leibler, *On Information and Sufficiency*,
  The Annals of Mathematical Statistics 22(1), 1951, pages 79 to 86, DOI
  10.1214/aoms/1177729694.
* **Clean-room note:** Uses the published KL relative-entropy divergence over
  strictly positive normalized weight simplexes in Java.
* **Settings:** `m11.kl.max_step_nats` (default 0.08, limits 0.01 to 0.30),
  `m11.kl.smoothing_eps` (default 0.0001, limits 0.00001 to 0.01).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Smooth,
  geometry-aware guard against erratic simplex jumps.
* **Tests:** a proposal exceeding `m11.kl.max_step_nats` is projected onto the
  KL ball boundary; zero-change update yields KL = 0.0.
* **Verified:** 2026-12-03.

### M11.2 Jensen-Shannon symmetric profile drift

* **Origin:** paper-inspired (Lin 1991).
* **What it does:** Compares proposed versus historical link-target topic
  distributions with bounded symmetric Jensen-Shannon divergence so search
  proposals cannot silently shift link output onto a narrow subset of topics.
* **Sources:** Jianhua Lin, *Divergence Measures Based on the Shannon Entropy*,
  IEEE Transactions on Information Theory 37(1), 1991, pages 145 to 151, DOI
  10.1109/18.61115.
* **Clean-room note:** Uses the published square-root JSD metric over normalized
  topic-group placement histograms in Java.
* **Settings:** `m11.jsd.max_shift` (default 0.15, limits 0.03 to 0.40),
  `m11.jsd.min_bins` (default 5, limits 2 to 100).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Clean,
  always-finite symmetric divergence metric for search proposals.
* **Tests:** identical distributions yield JSD = 0.0; disjoint distributions
  yield bounded maximum $\ln 2$ and trigger the drift penalty.
* **Verified:** 2026-12-03.

### M11.3 Entropic Sinkhorn optimal transport

* **Origin:** paper-inspired (Cuturi 2013).
* **What it does:** Computes fast entropic-regularized optimal transport plans
  between candidate source-post supply and desired destination-page link demand
  across semantic ground costs, guiding weight search toward globally coherent
  link flows.
* **Sources:** Marco Cuturi, *Sinkhorn Distances: Lightspeed Computation of
  Optimal Transport*, Advances in Neural Information Processing Systems 26
  (NeurIPS 2013), pages 2292 to 2300
  (https://proceedings.neurips.cc/paper/2013/hash/af21d0c97db2e27e13572cbf59eb343d-Abstract.html).
* **Clean-room note:** Uses the published log-domain stabilized Sinkhorn-Knopp
  matrix scaling loop implemented independently in Java with Vector API kernels
  during `Heavy-JVM`.
* **Settings:** `m11.sinkhorn.epsilon` (default 0.05, limits 0.01 to 0.50),
  `m11.sinkhorn.max_iters` (default 100, limits 20 to 500).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Evaluates
  whether a weight vector produces geometrically efficient link routing.
* **Tests:** Sinkhorn marginals match target supply and demand within tolerance
  and cost decreases when semantically matched targets replace random ones.
* **Verified:** 2026-12-03.

### M11.4 Regularized Wasserstein barycenter target

* **Origin:** paper-inspired (Peyre & Cuturi 2019).
* **What it does:** Computes a smooth Wasserstein barycenter consensus target
  distribution across the forum's multiple objectives (clicks, engagement,
  owner accept rate, and cluster equity) so M3 search interpolates smoothly
  instead of oscillating between extreme corners.
* **Sources:** Gabriel Peyre and Marco Cuturi, *Computational Optimal
  Transport*, Foundations and Trends in Machine Learning 11(5-6), 2019, pages
  355 to 607, DOI 10.1561/2200000073.
* **Clean-room note:** Uses the published iterative Bregman projection
  barycenter algorithm over low-dimensional topic histograms in Java during
  `Heavy-JVM`.
* **Settings:** `m11.bary.reg_lambda` (default 0.05, limits 0.01 to 0.30),
  `m11.bary.max_iters` (default 60, limits 15 to 200).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Synthesizes
  balanced geometric compromise targets across competing KPIs.
* **Tests:** barycenter of two shifted unimodal distributions sits cleanly at
  the midpoint rather than forming a noisy bimodal mixture.
* **Verified:** 2026-12-03.

### M11.5 Minimum Description Length complexity guard

* **Origin:** paper-inspired (Rissanen 1978).
* **What it does:** Scores each candidate tuning configuration by total
  description length (model parameter bits plus residual log-loss bits) so the
  search engine prefers simpler, more stable weight shifts when two candidates
  deliver similar held-out nDCG@10.
* **Sources:** Jorma Rissanen, *Modeling by Shortest Data Description*,
  Automatica 14(5), 1978, pages 465 to 471, DOI 10.1016/0005-1098(78)90005-5.
* **Clean-room note:** Uses the published two-part MDL coding trade-off
  implemented independently in Java over quantized setting changes.
* **Settings:** `m11.mdl.bits_per_param` (default 8.0, limits 2.0 to 16.0),
  `m11.mdl.min_gain_bits` (default 4.0, limits 1.0 to 30.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Prevents
  bloating configurations with dozens of noisy micro-tweaks.
* **Tests:** changing 20 weights for a 0.0001 gain loses on MDL to changing 2
  weights for the same gain.
* **Verified:** 2026-12-03.

### M11.6 Information Bottleneck feature compression

* **Origin:** paper-inspired (Tishby, Pereira & Bialek 1999).
* **What it does:** Evaluates feature subsets inside L13 and search-model
  candidates by maximizing mutual information with verified owner acceptance
  and click lift while minimizing redundant information carried from noisy raw
  metadata.
* **Sources:** Naftali Tishby, Fernando C. Pereira, and William Bialek, *The
  Information Bottleneck Method*, Proceedings of the 37th Annual Allerton
  Conference on Communication, Control, and Computing, 1999, pages 368 to 377,
  DOI 10.48550/arXiv.physics/0004057.
* **Clean-room note:** Uses the published compression-versus-relevance trade-off
  parameter $\beta$ over binned discrete feature-outcome tables in Java.
* **Settings:** `m11.ib.beta_relevance` (default 4.0, limits 1.0 to 20.0),
  `m11.ib.quantile_bins` (default 10, limits 4 to 25).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Strips
  redundant collinear signals from ranker feature proposals without turning off
  any method.
* **Tests:** redundant duplicate features are compressed while predictive
  features retain high IB score.
* **Verified:** 2026-12-03.

### M11.7 Maximum Mean Discrepancy kernel test

* **Origin:** paper-inspired (Gretton et al. 2012).
* **What it does:** Measures non-parametric multi-dimensional distribution shift
  between training embeddings/features and current live candidate batches using
  unbiased RBF-kernel MMD so search knows when historical offline tuning grids
  have gone stale.
* **Sources:** Arthur Gretton, Karsten M. Borgwardt, Malte J. Rasch, Bernhard
  Scholkopf, and Alexander Smola, *A Kernel Two-Sample Test*, Journal of
  Machine Learning Research 13(25), 2012, pages 723 to 773
  (https://jmlr.org/papers/v13/gretton12a.html).
* **Clean-room note:** Uses the published unbiased U-statistic RBF-kernel MMD
  with median-heuristic bandwidth and seeded permutation p-values in Java.
* **Settings:** `m11.mmd.sample_cap` (default 500, limits 100 to 2000),
  `m11.mmd.perm_trials` (default 200, limits 50 to 1000).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Catches
  subtle multivariate covariate shifts invisible to 1D histograms.
* **Tests:** samples from the same multivariate distribution yield non-
  significant MMD; shifted covariance or mean triggers detection cleanly.
* **Verified:** 2026-12-03.

### M11.8 k-NN mutual information signal scorer

* **Origin:** paper-inspired (Kraskov, Stogbauer & Grassberger 2004).
* **What it does:** Estimates continuous nonlinear mutual information between
  each method family's raw scores and downstream clicks/accepts using k-nearest
  neighbor digamma spacing so M3 search focuses trials on high-signal families.
* **Sources:** Alexander Kraskov, Harald Stogbauer, and Peter Grassberger,
  *Estimating mutual information*, Physical Review E 69(6), 2004, 066138, DOI
  10.1103/PhysRevE.69.066138.
* **Clean-room note:** Uses the published Chebyshev-norm k-NN digamma mutual
  information estimator implemented independently in Java (Apache Commons
  Numbers digamma per ADR-0036) during `Heavy-JVM`; returns `"not run"` during
  Day 1–60 cold start when sample count `n <= m11.ksg.k_neighbors + 1` or zero
  spread occurs (Gap 260 / ADR-0097).
* **Settings:** `m11.ksg.k_neighbors` (default 5, limits 3 to 15),
  `m11.ksg.jitter_eps` (default 0.000001, limits 0.0000001 to 0.0001).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Spots
  nonlinear relationships that Pearson correlation misses completely.
* **Tests:** detects strong quadratic $Y = X^2$ dependence (where linear
  correlation is 0) while returning near-0 for independent variables.
* **Verified:** 2026-12-03.

### M11.9 Earth Mover's Distance link-flow match

* **Origin:** paper-inspired (Rubner, Tomasi & Guibas 2000).
* **What it does:** Measures the exact 1D/histogram Wasserstein Earth Mover's
  Distance between a challenger's resulting link-depth/inbound-link histogram
  and the ideal balanced link-graph target profile.
* **Sources:** Yossi Rubner, Carlo Tomasi, and Leonidas J. Guibas, *The Earth
  Mover's Distance as a Metric for Image Retrieval*, International Journal of
  Computer Vision 40(2), 2000, pages 99 to 121, DOI 10.1023/A:1026543900054.
* **Clean-room note:** Uses the published minimum transport work concept,
  computed in closed form over sorted 1D cumulative link-depth histograms in
  Java.
* **Settings:** `m11.emd.max_depth_bins` (default 10, limits 5 to 25),
  `m11.emd.penalty_weight` (default 0.25, limits 0.05 to 0.80).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Guides
  weight search directly toward healthy site-wide click-depth shapes.
* **Tests:** shifting link mass from depth 5 to depth 2 reduces EMD toward the
  ideal profile strictly more than shifting from depth 5 to depth 4.
* **Verified:** 2026-12-03.

### M11.10 Renyi alpha-entropy diversity regularizer

* **Origin:** paper-inspired (Renyi 1961).
* **What it does:** Applies parametric Renyi $\alpha$-entropy regularization
  ($\alpha \neq 1$) to candidate weight vectors during M3 search, offering
  tunable sensitivity against either top-heavy dominant weights ($\alpha > 1$)
  or starved near-floor weights ($\alpha < 1$).
* **Sources:** Alfred Renyi, *On Measures of Entropy and Information*,
  Proceedings of the Fourth Berkeley Symposium on Mathematical Statistics and
  Probability Vol. 1, University of California Press, 1961, pages 547 to 561
  (https://projecteuclid.org/ebooks/berkeley-symposium-on-mathematical-statistics-and-probability/Proceedings-of-the-Fourth-Berkeley-Symposium-on-Mathematical-Statistics-and/chapter/On-Measures-of-Entropy-and-Information/bsmsp/1200512181).
* **Clean-room note:** Uses the published generalized $\alpha$-order entropy
  functional over strictly positive bounded weight vectors in Java.
* **Settings:** `m11.renyi.alpha_order` (default 2.0, limits 0.5 to 5.0),
  `m11.renyi.reg_strength` (default 0.10, limits 0.01 to 0.50).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Reinforces
  ADR-0017 weight balance across all 70 families cleanly.
* **Tests:** uniform weight vector maximizes Renyi entropy; concentrated single-
  peak vector receives strictly stronger penalty as `m11.renyi.alpha_order`
  rises.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m11.<number>` (for example
  `methods.m11.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` duration (p50 and p95),
  KL/JSD clamp counts, Sinkhorn convergence iterations, MMD shift alerts, and
  memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
