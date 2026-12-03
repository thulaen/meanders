# Family L3: link-graph neighbors

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0096)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family generates and scores internal-link candidates from the forum's
existing internal-link graph using citation-graph and link-prediction
methods, including co-citation, bibliographic coupling, Adamic-Adar,
SimRank, and community structure.

All ten methods in this family are researched from primary peer-reviewed
papers (Appendix A step 4). Every method is implemented clean-room in Java
over Apache AGE (ADR-0010) and PostgreSQL from the published idea only.

## Weight balance (ADR-0017)

Every method in L3 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L3.1 | Co-citation similarity | Paper-inspired (Small 1973) | 0.14 | 0.04 | 0.24 | 0.28 |
| L3.2 | Bibliographic coupling similarity | Paper-inspired (Kessler 1963) | 0.12 | 0.04 | 0.22 | 0.26 |
| L3.3 | Adamic-Adar neighbor similarity | Paper-inspired (Adamic & Adar 2003) | 0.12 | 0.04 | 0.22 | 0.26 |
| L3.4 | Resource Allocation index | Paper-inspired (Zhou et al. 2009) | 0.10 | 0.03 | 0.18 | 0.22 |
| L3.5 | SimRank structural equivalence | Paper-inspired (Jeh & Widom 2002) | 0.09 | 0.03 | 0.18 | 0.22 |
| L3.6 | Personalized PageRank link-graph proximity | Paper-inspired (Haveliwala 2002) | 0.11 | 0.04 | 0.20 | 0.24 |
| L3.7 | Katz path-decay proximity | Paper-inspired (Katz 1953) | 0.08 | 0.03 | 0.16 | 0.20 |
| L3.8 | Degree-capped preferential affinity | Paper-inspired (Barabási & Albert 1999) | 0.06 | 0.02 | 0.12 | 0.16 |
| L3.9 | Community-aware link cohesion (Louvain) | Paper-inspired (Blondel et al. 2008) | 0.10 | 0.03 | 0.18 | 0.22 |
| L3.10 | Directed triangle closure | Paper-inspired (Liben-Nowell & Kleinberg 2007) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L3.1 Co-citation similarity

* **Origin:** paper-inspired (Small 1973).
* **What it does:** Scores candidate destination pages by how frequently
  they are linked together with the source page from the same referring
  forum threads, normalized by total in-links to avoid favoring hubs.
* **Sources:** Henry Small, *Co-citation in the scientific literature: A
  new measure of the relationship between two documents*, JASIS 1973
  (https://doi.org/10.1002/asi.4630240406).
* **Clean-room note:** Standard cosine-normalized co-citation count
  computed in Java over Apache AGE in-link adjacency lists.
* **Settings:** `linkgraph.cocitation_min_shared` (default 2, limits 1 to
  10).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Strong
  proven signal of topical relatedness in link graphs.
* **Tests:** two pages co-linked by 5 threads score higher than two pages
  co-linked by 1 thread.
* **Verified:** 2026-12-02.

### L3.2 Bibliographic coupling similarity

* **Origin:** paper-inspired (Kessler 1963).
* **What it does:** Scores candidate destination pages by the normalized
  overlap of their outgoing internal links with the source page's outgoing
  internal links, identifying peer pages that cite the same reference
  threads.
* **Sources:** M. M. Kessler, *Bibliographic coupling between scientific
  papers*, American Documentation 1963
  (https://doi.org/10.1002/asi.5090140103).
* **Clean-room note:** Standard Jaccard-normalized out-link overlap in Java
  over Apache AGE.
* **Settings:** `linkgraph.bibcoupling_min_shared` (default 2, limits 1 to
  10).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Works
  even on newer pages that have outgoing links but few incoming links yet.
* **Tests:** two guides linking to the same 4 reference threads score high.
* **Verified:** 2026-12-02.

### L3.3 Adamic-Adar neighbor similarity

* **Origin:** paper-inspired (Adamic & Adar 2003).
* **What it does:** Sums inverse-log-degree weights across shared link-graph
  neighbors between the source and destination pages so rare, focused bridge
  pages contribute far more than high-degree navigation hubs.
* **Sources:** Lada A. Adamic and Eytan Adar, *Friends and neighbors on the
  Web*, Social Networks 2003
  (https://doi.org/10.1016/S0378-8733(03)00009-1).
* **Clean-room note:** Standard Adamic-Adar local similarity computed in
  Java over undirected neighbor sets in Apache AGE.
* **Settings:** `linkgraph.aa_min_degree` (default 2, limits 2 to 5).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Classic
  high-precision local link predictor.
* **Tests:** a shared neighbor of degree 3 contributes more than a shared
  neighbor of degree 200.
* **Verified:** 2026-12-02.

### L3.4 Resource Allocation index

* **Origin:** paper-inspired (Zhou, Lü & Zhang 2009).
* **What it does:** Sums inverse-degree weights across common neighbors,
  applying a steeper hub penalty than L3.3 to surface tight, niche peer
  links inside dense forum categories.
* **Sources:** Tao Zhou, Linyuan Lü, and Yi-Cheng Zhang, *Predicting
  missing links via local information*, European Physical Journal B 2009
  (https://doi.org/10.1140/epjb/e2009-00335-8).
* **Clean-room note:** Standard inverse-degree common-neighbor sum in Java.
* **Settings:** `linkgraph.ra_max_neighbor_degree` (default 500, limits
  50 to 2000).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
  Complements L3.3 in dense sections of the forum.
* **Tests:** produces strictly higher relative weight for low-degree
  bridges than L3.3.
* **Verified:** 2026-12-02.

### L3.5 SimRank structural equivalence

* **Origin:** paper-inspired (Jeh & Widom 2002).
* **What it does:** Computes bounded-iteration SimRank over the local
  2-hop link neighborhood to score structural equivalence between pages that
  occupy analogous roles in the forum's link graph.
* **Sources:** Glen Jeh and Jennifer Widom, *SimRank: A Measure of
  Structural-Context Similarity*, ACM KDD 2002
  (https://doi.org/10.1145/775047.775126).
* **Clean-room note:** Bounded-radius Monte Carlo / iterative SimRank in
  Java run in overnight batch jobs to stay inside the 13 GB RAM cap.
* **Settings:** `linkgraph.simrank_decay` (default 0.80, limits 0.50 to
  0.90), `linkgraph.simrank_iterations` (default 5, limits 3 to 10).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22.
  Captures higher-order structural equivalence beyond 1-hop overlap.
* **Tests:** two pages linked from structurally similar parent guides score
  positively even with zero direct shared neighbors.
* **Verified:** 2026-12-02.

### L3.6 Personalized PageRank link-graph proximity

* **Origin:** paper-inspired (Haveliwala 2002).
* **What it does:** Runs bounded-iteration Personalized PageRank seeded at
  the source page over the existing internal-link graph to rank reachable
  destination pages by multi-path random-walk proximity.
* **Sources:** Taher H. Haveliwala, *Topic-Sensitive PageRank*, WWW 2002
  (https://doi.org/10.1145/511446.511513).
* **Clean-room note:** Standard power-iteration Personalized PageRank in
  Java over the link graph.
* **Settings:** `linkgraph.ppr_damping` (default 0.85, limits 0.70 to
  0.95), `linkgraph.ppr_iterations` (default 15, limits 5 to 30).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Smooth
  multi-hop neighborhood signal across the link graph.
* **Tests:** ranks 2-hop strongly connected pages above distant 5-hop pages.
* **Verified:** 2026-12-02.

### L3.7 Katz path-decay proximity

* **Origin:** paper-inspired (Katz 1953).
* **What it does:** Counts directed and undirected paths of length 2 and 3
  between the source and candidate destination, damping longer paths by an
  exponential decay factor `beta`.
* **Sources:** Leo Katz, *A new status index derived from sociometric
  analysis*, Psychometrika 1953 (https://doi.org/10.1007/BF02289026).
* **Clean-room note:** Bounded-length (2–3 hop) Katz path sum in Java over
  Apache AGE.
* **Settings:** `linkgraph.katz_beta` (default 0.10, limits 0.01 to 0.30),
  `linkgraph.katz_max_hops` (default 3, limits 2 to 4).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Rewards multiple independent short paths between pages.
* **Tests:** a pair connected by three 2-hop paths outscores a pair
  connected by one 3-hop path.
* **Verified:** 2026-12-02.

### L3.8 Degree-capped preferential affinity

* **Origin:** paper-inspired (Barabási & Albert 1999).
* **What it does:** Computes log-scaled degree affinity between source and
  destination pages while capping maximum degree contribution so established
  topical hubs are reachable without starving mid-degree pages.
* **Sources:** Albert-László Barabási and Réka Albert, *Emergence of
  Scaling in Random Networks*, Science 1999
  (https://doi.org/10.1126/science.286.5439.509).
* **Clean-room note:** Log-dampened degree-product score in Java with a
  configurable degree cap.
* **Settings:** `linkgraph.pa_degree_cap` (default 100, limits 20 to 500).
* **Weight:** start 0.06, floor 0.02, ceiling 0.12, share cap 0.16. Light
  structural prior kept low so orphan/underlinked pages (L5) are not
  crowded out.
* **Tests:** caps degree contribution at `pa_degree_cap` so a 500-link page
  does not dominate a 100-link page.
* **Verified:** 2026-12-02.

### L3.9 Community-aware link cohesion (Louvain)

* **Origin:** paper-inspired (Blondel et al. 2008).
* **What it does:** Partitions the forum link graph into modularity
  communities using the Louvain algorithm in overnight batches and scores
  candidates higher when they strengthen intra-community cohesion (or form
  a high-relevance bridge between two closely related communities).
* **Sources:** Vincent D. Blondel, Jean-Loup Guillaume, Renaud Lambiotte,
  and Etienne Lefebvre, *Fast unfolding of communities in large networks*,
  JSTAT 2008 (https://doi.org/10.1088/1742-5468/2008/10/P10008).
* **Clean-room note:** Standard Louvain modularity clustering implemented
  in Java over the link graph.
* **Settings:** `linkgraph.louvain_resolution` (default 1.0, limits 0.5 to
  2.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  link suggestions aligned with natural topical clusters.
* **Tests:** assigns a dense cluster of related threads to one community
  and boosts intra-community candidates.
* **Verified:** 2026-12-02.

### L3.10 Directed triangle closure

* **Origin:** paper-inspired (Liben-Nowell & Kleinberg 2007).
* **What it does:** Identifies unlinked pairs `(A, C)` where `A` already
  links to `B` and `B` links to `C` (transitivity / directed triangle
  closure), surfacing natural shortcut links when `A` and `C` also pass
  relevance checks, while penalizing unnatural small closed link loops
  (`A -> B -> A` or tight 3-to-4-node mutually linking cliques; ADR-0096,
  Gap 145) so internal links avoid link-ring footprints.
* **Sources:** David Liben-Nowell and Jon Kleinberg, *The Link-Prediction
  Problem for Social Networks*, JASIST 2007
  (https://doi.org/10.1002/asi.20591).
* **Clean-room note:** Direct 2-hop directed-path query in Apache AGE
  scored by intermediate-node count and inverse degree.
* **Settings:** `linkgraph.triangle_min_intermediates` (default 1, limits
  1 to 5), `linkgraph.small_loop_max_cycle` (default 4, limits 2 to 5),
  `linkgraph.small_loop_penalty` (default 0.60, limits 0.20 to 0.95).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Shortens click depth across related forum guides.
* **Tests:** given `A -> B -> C` with no `A -> C` link, surfaces `C` as a
  candidate for `A`; closing a reciprocal 2-to-4-node closed link ring up to
  `linkgraph.small_loop_max_cycle` applies `linkgraph.small_loop_penalty`.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l3.<number>` (for example `methods.l3.1`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), candidate counts returned, and community/degree statistics.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for L3.1 to L3.10? Recommendation:
   approve them as starting points for the autotuner.
