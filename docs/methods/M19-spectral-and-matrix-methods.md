# Family M19: spectral and matrix methods (meta-algorithm, M3 Search layer)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Authority layer: M3 Search (peer of M4 Allocation; gated by M2 Evidence; vetoable by M1 Guardrails; timed by M5 Governance)
Verified: 2026-12-03

## Purpose

This mathematical meta-algorithm family analyzes the linear-algebraic structure,
collinearity, rank stability, and latent factor geometry across all 700
method outputs and feature matrices. Using truncated SVD, randomized SVD,
non-negative matrix factorization, Ledoit-Wolf covariance shrinkage, nuclear-
norm matrix completion, Marchenko-Pastur random-matrix noise filtering,
principal-component diagnostics, and normalized spectral clustering, it keeps
the autopilot's feature matrices well-conditioned, fills missing observational
blocks cleanly, and detects redundant signal collapse.

All ten methods are paper-inspired from foundational peer-reviewed numerical
linear algebra and multivariate statistics literature and implemented clean-
room in Java (Hipparchus and Java Vector API, ADR-0018). Under the two-speed
execution architecture (ADR-0091, Part 34), matrix decompositions, covariance
shrinkage, and spectral clusterings execute during `Heavy-JVM` inside bounded
matrix dimensions and persist compact factor tables in PostgreSQL.

## Weight balance (ADR-0017, ADR-0091)

Every method in M19 has a proposed starting weight, floor, ceiling, and share
cap inside the M19 spectral-diagnostics ensemble. Starting weights sum to 1.00
across all ten methods; no method can be set to zero or switched off by an
agent or meta-algorithm (only the owner may disable a method for safety via
M1.10). M1 guardrails always veto any downstream change exceeding hard bounds.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| M19.1 | Ledoit-Wolf covariance shrinkage guard | Paper-inspired (Ledoit & Wolf 2004) | 0.12 | 0.04 | 0.22 | 0.26 |
| M19.2 | Randomized low-rank SVD factorization | Paper-inspired (Halko et al. 2011) | 0.12 | 0.04 | 0.22 | 0.26 |
| M19.3 | Eckart-Young optimal low-rank projection | Paper-inspired (Eckart & Young 1936) | 0.11 | 0.04 | 0.20 | 0.24 |
| M19.4 | Non-negative matrix factor parts (NMF) | Paper-inspired (Lee & Seung 1999) | 0.11 | 0.04 | 0.20 | 0.24 |
| M19.5 | Marchenko-Pastur spectral noise filter | Paper-inspired (Marchenko & Pastur 1967) | 0.10 | 0.03 | 0.18 | 0.22 |
| M19.6 | Normalized Laplacian spectral grouping | Paper-inspired (Ng et al. 2001) | 0.10 | 0.03 | 0.18 | 0.22 |
| M19.7 | Spectral eigengap cluster-count selector | Paper-inspired (von Luxburg 2007) | 0.09 | 0.03 | 0.17 | 0.21 |
| M19.8 | Nuclear-norm sparse matrix completion | Paper-inspired (Candes & Recht 2009) | 0.09 | 0.03 | 0.17 | 0.21 |
| M19.9 | Golub-Reinsch condition-number audit | Paper-inspired (Golub & Reinsch 1970) | 0.08 | 0.03 | 0.16 | 0.20 |
| M19.10 | Principal-component variance diagnostics | Paper-inspired (Jolliffe 2002) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### M19.1 Ledoit-Wolf covariance shrinkage guard

* **Origin:** paper-inspired (Ledoit & Wolf 2004).
* **What it does:** Shrinks the sample covariance matrix of the 700 method
  scores toward a scaled identity target using the analytical optimal shrinkage
  intensity so contextual bandits, GLS regressions, and meta-optimizers never
  invert noisy singular covariance matrices when sample size is modest.
* **Sources:** Olivier Ledoit and Michael Wolf, *A well-conditioned estimator
  for large-dimensional covariance matrices*, Journal of Multivariate Analysis
  88(2), 2004, pages 365 to 411, DOI 10.1016/S0047-259X(03)00096-4.
* **Clean-room note:** Uses the published analytical optimal linear-shrinkage
  formula implemented cleanly in Java with Hipparchus.
* **Settings:** `m19.lw.min_shrinkage` (default 0.05, limits 0.01 to 0.50),
  `m19.lw.max_dim` (default 700, limits 50 to 1000).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Essential
  numerical stability foundation across 700 correlated scoring methods.
* **Tests:** shrunk covariance matrix is strictly positive definite even when
  sample rows $n < p$ columns.
* **Verified:** 2026-12-03.

### M19.2 Randomized low-rank SVD factorization

* **Origin:** paper-inspired (Halko, Martinsson & Tropp 2011).
* **What it does:** Computes fast approximate rank-$k$ singular value
  decompositions of large page-by-method score matrices via seeded Gaussian
  sketching and subspace power iterations during `Heavy-JVM` inside tight RAM.
* **Sources:** N. Halko, P. G. Martinsson, and J. A. Tropp, *Finding Structure
  with Randomness: Probabilistic Algorithms for Constructing Approximate Matrix
  Decompositions*, SIAM Review 53(2), 2011, pages 217 to 288, DOI
  10.1137/090771806.
* **Clean-room note:** Uses the published randomized range-finder with power
  iterations and seeded RNG implemented independently in Java over sparse
  matrix-vector products bounded by `M5.4`'s nightly wall-clock cap (never
  materializing dense page-by-page matrices; Gap 260 / ADR-0097).
* **Settings:** `m19.rsvd.rank_k` (default 32, limits 8 to 128),
  `m19.rsvd.power_iters` (default 2, limits 1 to 5).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Makes
  whole-forum matrix diagnostics fast enough for nightly `Heavy-JVM` runs.
* **Tests:** approximation error matches exact rank-$k$ SVD closely on a
  synthetic low-rank-plus-noise matrix and is deterministic for a fixed seed.
* **Verified:** 2026-12-03.

### M19.3 Eckart-Young optimal low-rank projection

* **Origin:** paper-inspired (Eckart & Young 1936).
* **What it does:** Measures how much variance across candidate method-family
  score tables is captured by the top-$k$ singular subspace, quantifying
  effective signal dimensionality and detecting degenerate feature collapse.
* **Sources:** Carl Eckart and Gale Young, *The approximation of one matrix by
  another of lower rank*, Psychometrika 1(3), 1936, pages 211 to 218, DOI
  10.1007/BF02288367.
* **Clean-room note:** Uses the published best Frobenius/spectral rank-$k$
  truncation residual check computed in Java.
* **Settings:** `m19.ey.target_energy_ratio` (default 0.90, limits 0.70 to
  0.99), `m19.ey.min_effective_rank` (default 5, limits 2 to 30).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Verifies
  that the 70 families maintain genuine multi-dimensional signal diversity.
* **Tests:** rank-3 noiseless matrix hits 100% energy at $k = 3$ and flags
  effective rank collapse below `m19.ey.min_effective_rank`.
* **Verified:** 2026-12-03.

### M19.4 Non-negative matrix factor parts (NMF)

* **Origin:** paper-inspired (Lee & Seung 1999).
* **What it does:** Factorizes non-negative page-by-family score matrices into
  additive, human-interpretable latent themes ("parts") so Aegis and MCP
  diagnostic summaries can explain which families drive link picks in plain
  terms.
* **Sources:** Daniel D. Lee and H. Sebastian Seung, *Learning the parts of
  objects by non-negative matrix factorization*, Nature 401(6755), 1999, pages
  788 to 791, DOI 10.1038/44565.
* **Clean-room note:** Uses the published multiplicative non-negative update
  rules with fixed seeded initialization in Java during `Heavy-JVM`.
* **Settings:** `m19.nmf.components` (default 12, limits 4 to 40),
  `m19.nmf.max_iters` (default 100, limits 20 to 400).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Produces
  clean additive decompositions for tuning explainability.
* **Tests:** every entry in factors $W$ and $H$ stays strictly non-negative
  and Frobenius reconstruction error drops monotonically.
* **Verified:** 2026-12-03.

### M19.5 Marchenko-Pastur spectral noise filter

* **Origin:** paper-inspired (Marchenko & Pastur 1967).
* **What it does:** Compares empirical eigenvalues of the family-score
  correlation matrix against the analytical Marchenko-Pastur random-matrix
  upper bulk edge so pure sampling noise eigenvalues are cleaned before M3
  search uses cross-family correlations.
* **Sources:** V. A. Marchenko and L. A. Pastur, *Distribution of eigenvalues
  for some sets of random matrices*, Mathematics of the USSR-Sbornik 1(4),
  1967, pages 457 to 483, DOI 10.1070/SM1967v001n04ABEH001994.
* **Clean-room note:** Uses the published random-matrix upper bulk edge
  eigenvalue clipping rule derived from the aspect ratio of dimension to
  sample count, implemented independently in Java; returns `"not run"` during
  Day 1–60 cold start whenever observations fall below `m19.mp.min_obs_ratio`
  times the matrix dimension or zero variance occurs (Gap 260 / ADR-0097).
* **Settings:** `m19.mp.edge_margin` (default 1.05, limits 1.00 to 1.30),
  `m19.mp.min_obs_ratio` (default 2.0, limits 1.2 to 10.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Separates
  genuine cross-family correlation structure from finite-sample noise.
* **Tests:** pure i.i.d. Gaussian noise matrix leaves zero eigenvalues above
  the Marchenko-Pastur edge; 3 planted factor spikes rise cleanly above it.
* **Verified:** 2026-12-03.

### M19.6 Normalized Laplacian spectral grouping

* **Origin:** paper-inspired (Ng, Jordan & Weiss 2001).
* **What it does:** Clusters the 70 method families (or topic cohorts) using
  row-normalized eigenvectors of the symmetric normalized affinity Laplacian
  so coordinate search (M3.5) groups strongly correlated families together
  without fighting itself, and publishes the resulting correlation-cluster
  memberships to `M1.1` so `guard.bounds.max_cluster_share` prevents 5 to 8
  collinear families from summing together to drown out orthogonal signals
  (Part 7, Part 8, Gap 261 / ADR-0097).
* **Sources:** Andrew Y. Ng, Michael I. Jordan, and Yair Weiss, *On Spectral
  Clustering: Analysis and an algorithm*, Advances in Neural Information
  Processing Systems 14 (NeurIPS 2001), MIT Press, pages 849 to 856.
* **Clean-room note:** Uses the published normalized Laplacian eigenvector
  row-normalization plus seeded k-means grouping implemented in Java.
* **Settings:** `m19.spec.num_groups` (default 8, limits 3 to 20),
  `m19.spec.kmeans_restarts` (default 10, limits 3 to 30).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Organizes
  70 families into coherent coordinate-search blocks automatically.
* **Tests:** recovers two concentric or block-diagonal affinity groups
  deterministically with a fixed seed.
* **Verified:** 2026-12-03.

### M19.7 Spectral eigengap cluster-count selector

* **Origin:** paper-inspired (von Luxburg 2007).
* **What it does:** Inspects the ordered normalized Laplacian eigenvalue
  spectrum and chooses the natural number of correlation blocks where the
  largest spectral gap occurs, avoiding arbitrary hardcoded group counts.
* **Sources:** Ulrike von Luxburg, *A tutorial on spectral clustering*,
  Statistics and Computing 17(4), 2007, pages 395 to 416, DOI
  10.1007/s11222-007-9033-z.
* **Clean-room note:** Uses the published eigengap heuristic over bounded
  candidate cluster counts `[k_min, k_max]` in Java.
* **Settings:** `m19.eigengap.k_min` (default 3, limits 2 to 10),
  `m19.eigengap.k_max` (default 15, limits 5 to 30).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Automates
  block-count selection for M19.6 cleanly.
* **Tests:** identifies $k = 4$ exactly on a graph composed of 4 weakly linked
  dense blocks.
* **Verified:** 2026-12-03.

### M19.8 Nuclear-norm sparse matrix completion

* **Origin:** paper-inspired (Candes & Recht 2009).
* **What it does:** Imputes missing entries in sparse page-by-section outcome
  evaluation matrices (where not every configuration was tested on every forum
  section yet) via singular-value soft thresholding so warm-start meta-models
  can transfer strength cleanly.
* **Sources:** Emmanuel J. Candes and Benjamin Recht, *Exact Matrix Completion
  via Convex Optimization*, Foundations of Computational Mathematics 9(6),
  2009, pages 717 to 772, DOI 10.1007/s10208-009-9045-5.
* **Clean-room note:** Uses the published nuclear-norm soft-thresholding SVD
  completion loop written independently in Java via sparse randomized SVD
  bounded by `M5.4`'s nightly wall-clock cap during `Heavy-JVM` (Gap 260 /
  ADR-0097).
* **Settings:** `m19.mc.svt_tau` (default 0.50, limits 0.05 to 5.00),
  `m19.mc.max_iters` (default 80, limits 20 to 300).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Fills
  sparse historical configuration-by-section performance matrices cleanly.
* **Tests:** recovers 40% randomly masked entries of a synthetic rank-2 matrix
  within tight RMSE tolerance.
* **Verified:** 2026-12-03.

### M19.9 Golub-Reinsch condition-number audit

* **Origin:** paper-inspired (Golub & Reinsch 1970).
* **What it does:** Computes exact singular-value condition numbers
  ($\sigma_{\max} / \sigma_{\min}$) of design and Hessian matrices before
  regression or quasi-Newton updates run, triggering ridge stabilization before
  ill-conditioned solves produce wild weights.
* **Sources:** G. H. Golub and C. Reinsch, *Singular value decomposition and
  least squares solutions*, Numerische Mathematik 14(5), 1970, pages 403 to
  420, DOI 10.1007/BF02163027.
* **Clean-room note:** Uses the published SVD-based condition-number audit
  implemented via Hipparchus SVD in Java, with explicit zero-denominator guard
  when $\sigma_{\min} = 0$ (triggering immediate ridge stabilization or
  `"not run"` on empty Day 1–60 matrices without `Inf`/`NaN`; Gap 260 /
  ADR-0097).
* **Settings:** `m19.cond.max_kappa` (default 1000.0, limits 50.0 to
  100000.0), `m19.cond.auto_ridge_scale` (default 0.01, limits 0.0001 to 0.50).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  numerical blow-up when two features become nearly collinear.
* **Tests:** near-singular matrix exceeding `m19.cond.max_kappa` triggers
  automatic ridge stabilization; well-conditioned matrix passes untouched.
* **Verified:** 2026-12-03.

### M19.10 Principal-component variance diagnostics

* **Origin:** paper-inspired (Jolliffe 2002).
* **What it does:** Tracks loading shifts and explained-variance drift of the
  leading principal components across weekly candidate feature snapshots,
  alerting M3 and M2.9 when the dominant axes of forum content shift.
* **Sources:** I. T. Jolliffe, *Principal Component Analysis*, 2nd edition,
  Springer Series in Statistics, 2002, DOI 10.1007/b98835.
* **Clean-room note:** Uses the published principal-component subspace angle
  and variance-explained diagnostics computed in Java.
* **Settings:** `m19.pca.top_k` (default 10, limits 3 to 30),
  `m19.pca.subspace_angle_warn_deg` (default 25.0, limits 5.0 to 60.0).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Detects
  structural rotation in the forum's feature space early.
* **Tests:** rotating the top principal axis by 45 degrees triggers the
  subspace-angle warning; identical snapshots yield 0.0 degrees.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m19.<number>` (for example
  `methods.m19.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, `Heavy-JVM` decomposition runtime
  (p50 and p95), matrix condition numbers, effective rank counts, shrinkage
  intensity, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
