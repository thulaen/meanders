# Family L16: hub and cluster structure

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0096)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family looks at the forum's link graph as a whole. It finds topic
clusters, picks the hub page of each cluster (a pillar or best guide), finds
the spokes that should link to it, and finds bridge pages that connect two
clusters. A candidate link is then scored by how much it improves the
structure: a spoke that links up to its hub, a hub that links down to a
spoke that lacks inbound links, or a bridge between two related clusters.

Nine methods are paper-inspired. One (L16.10) is an owner-designed rule that
ports the plugin's pillar-link requirement. Every researched method is
implemented clean-room in Java from the published idea, using JGraphT
(ADR-0018 lists it) for graph structures.

## Weight balance (ADR-0017)

L16.10 is a rule (`Weight: none (rule)`). The nine scoring methods have
proposed starting weights that sum to 1.00, each with a floor above zero, a
ceiling and a share cap. No method can be set to zero or switched off by an
agent or meta-algorithm; only the owner can, for safety (M1.10). Starting
weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L16.1 | Modularity community detection | Paper-inspired (Blondel et al. 2008) | 0.14 | 0.04 | 0.24 | 0.28 |
| L16.2 | Well-connected community refinement | Paper-inspired (Traag et al. 2019) | 0.14 | 0.04 | 0.24 | 0.28 |
| L16.3 | Modularity quality check | Paper-inspired (Newman 2006) | 0.10 | 0.03 | 0.18 | 0.22 |
| L16.4 | Flow-based community boundary | Paper-inspired (Flake et al. 2000) | 0.11 | 0.04 | 0.19 | 0.22 |
| L16.5 | Dense hub-and-spoke cores | Paper-inspired (Kumar et al. 1999) | 0.11 | 0.04 | 0.19 | 0.22 |
| L16.6 | Link-based hub importance | Paper-inspired (Brin & Page 1998) | 0.12 | 0.04 | 0.20 | 0.24 |
| L16.7 | Bridge page detection | Paper-inspired (Brandes 2001) | 0.10 | 0.03 | 0.18 | 0.22 |
| L16.8 | Topic neighborhood distillation | Paper-inspired (Bharat & Henzinger 1998) | 0.10 | 0.03 | 0.18 | 0.22 |
| L16.9 | Cluster stability check | Paper-inspired (Fortunato 2010) | 0.08 | 0.03 | 0.14 | 0.18 |
| L16.10 | Pillar link requirement | Owner-designed (plugin pillar rule) | none (rule) | — | — | — |

## Methods

### L16.1 Modularity community detection

* **Origin:** paper-inspired.
* **What it does:** Groups pages into clusters by moving pages between groups
  to raise the share of links that stay inside groups, then merging groups
  and repeating. The result is a first set of topic clusters.
* **Sources:** Vincent D. Blondel, Jean-Loup Guillaume, Renaud Lambiotte and
  Etienne Lefebvre, *Fast unfolding of communities in large networks*,
  Journal of Statistical Mechanics 2008, P10008, DOI
  10.1088/1742-5468/2008/10/P10008
  ([arXiv](https://arxiv.org/abs/0803.0476)).
* **Clean-room note:** The published idea is a two-phase local move and merge.
  Meanders writes its own version over the forum graph with its own tie rules
  and a fixed random seed.
* **Settings:** `cluster.louvain.resolution` (default 1.0, limits 0.5 to 2.0),
  `cluster.seed` (default fixed in settings).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28.
* **Tests:** two dense groups joined by one link split into two clusters; the
  same seed gives the same clusters twice.
* **Verified:** 2026-12-02.

### L16.2 Well-connected community refinement

* **Origin:** paper-inspired.
* **What it does:** Refines the clusters from L16.1 so that no cluster is
  internally disconnected or held together by a single page. It adds a
  refinement step and a faster update.
* **Sources:** V. A. Traag, L. Waltman and N. J. van Eck, *From Louvain to
  Leiden: guaranteeing well-connected communities*, Scientific Reports 9,
  article 5233, 2019, DOI 10.1038/s41598-019-41695-z
  ([article](https://www.nature.com/articles/s41598-019-41695-z)).
* **Clean-room note:** The published idea is a refinement phase that keeps
  communities connected. Meanders writes its own refinement and checks
  connectivity with its own tests.
* **Settings:** `cluster.leiden.iterations` (default 5, limits 1 to 20).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28.
* **Tests:** a cluster with a cut vertex is split into connected parts; every
  output cluster is connected.
* **Verified:** 2026-12-02.

### L16.3 Modularity quality check

* **Origin:** paper-inspired.
* **What it does:** Scores how much better the clustering is than a random
  graph with the same page degrees. A low score means the clusters are weak,
  and the structure scores of the other methods are discounted.
* **Sources:** M. E. J. Newman, *Modularity and community structure in
  networks*, Proceedings of the National Academy of Sciences 103(23), 2006,
  pages 8577 to 8582, DOI 10.1073/pnas.0601602103
  ([article](https://doi.org/10.1073/pnas.0601602103)).
* **Clean-room note:** The published idea is a quality measure against a
  degree-matched random graph. Meanders computes its own value and uses it
  only as a discount.
* **Settings:** `cluster.q.min` (default 0.3, limits 0.1 to 0.6).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** a graph of two cliques gives a value near its known optimum; a
  random graph gives a value near zero.
* **Verified:** 2026-12-02.

### L16.4 Flow-based community boundary

* **Origin:** paper-inspired.
* **What it does:** Starts from a few pages known to belong together and
  finds the boundary where the link flow between inside and outside is
  smallest. It finds the members of a topic from the seeds, even when the
  rest of the graph is noisy.
* **Sources:** Gary William Flake, Steve Lawrence and C. Lee Giles, *Efficient
  identification of Web communities*, KDD 2000, pages 150 to 160, DOI
  10.1145/347090.347121
  ([record](https://doi.org/10.1145/347090.347121)).
* **Clean-room note:** The published idea is a minimum cut around seed pages.
  Meanders uses its own seeds (C19 topic groups and their pillars) and its own
  flow code.
* **Settings:** `cluster.flow.max_size` (default 500, limits 50 to 5,000).
* **Weight:** start 0.11, floor 0.04, ceiling 0.19, share cap 0.22.
* **Tests:** seeds in a dense group return that group; seeds in two groups
  joined by one link return both only when the link is not a bottleneck.
* **Verified:** 2026-12-02.

### L16.5 Dense hub-and-spoke cores

* **Origin:** paper-inspired.
* **What it does:** Finds small, tightly linked directed bipartite sets
  (spokes pointing into a shared set of hub pages, without reciprocal closure
  back across the same small subset) to identify natural cluster hubs, and
  pairs that analysis with a small-loop / reciprocal-clique detector (ADR-0096,
  Gap 145) that flags unnatural 2-to-4-node closed directed link cycles (such
  as `A <-> B` or `A -> B -> C -> A`) so healthy one-way hub-and-spoke cores
  are rewarded while closed link rings are penalized.
* **Sources:** Ravi Kumar, Prabhakar Raghavan, Sridhar Rajagopalan and Andrew
  Tomkins, *Trawling the Web for emerging cyber-communities*, Computer
  Networks 31(11-16), 1999, pages 1481 to 1493, DOI
  10.1016/S1389-1286(99)00040-7
  ([record](https://doi.org/10.1016/S1389-1286(99)00040-7)).
* **Clean-room note:** The published idea is dense bipartite cores as the seeds
  of communities. Meanders searches small cores on its own graph with its own
  size limits.
* **Settings:** `cluster.core.min_fans` (default 3, limits 2 to 10),
  `cluster.core.min_centers` (default 3, limits 2 to 10),
  `cluster.core.max_ring_size` (default 4, limits 2 to 5).
* **Weight:** start 0.11, floor 0.04, ceiling 0.19, share cap 0.22.
* **Tests:** a planted 3 by 3 directed bipartite core is found without loop
  penalty; a synthetic 3-node closed directed link ring (`A -> B -> C -> A`)
  within `cluster.core.max_ring_size` is flagged; a graph with no core returns
  an empty set.
* **Verified:** 2026-12-03.

### L16.6 Link-based hub importance

* **Origin:** paper-inspired.
* **What it does:** Scores each page by the importance of the pages that link
  to it, then picks the most important page in each cluster as its hub. A hub
  that most spokes already reach needs fewer new links.
* **Sources:** Sergey Brin and Lawrence Page, *The anatomy of a large-scale
  hypertextual Web search engine*, Computer Networks and ISDN Systems 30(1-7),
  1998, pages 107 to 117, DOI 10.1016/S0169-7552(98)00110-X
  ([record](https://doi.org/10.1016/S0169-7552(98)00110-X)).
* **Clean-room note:** The published idea is importance from incoming links.
  Meanders computes its own scores on the forum graph, inside each cluster,
  with its own damping setting. It never claims to know what a search engine
  does with them.
* **Settings:** `cluster.rank.damping` (default 0.85, limits 0.5 to 0.95).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** a page that all others link to is chosen as hub; a cycle of equal
  pages gives equal scores.
* **Verified:** 2026-12-02.

### L16.7 Bridge page detection

* **Origin:** paper-inspired.
* **What it does:** Finds pages that sit on many shortest paths between
  clusters. A link that connects two such bridges, or a bridge that links the
  two clusters it joins, helps readers move between related topics.
* **Sources:** Ulrik Brandes, *A faster algorithm for betweenness centrality*,
  Journal of Mathematical Sociology 25(2), 2001, pages 163 to 177, DOI
  10.1080/0022250X.2001.9990249
  ([record](https://doi.org/10.1080/0022250X.2001.9990249)).
* **Clean-room note:** The published idea is an efficient count of shortest
  paths through each page. Meanders writes its own sampled version to stay
  inside the 13 GB budget and reports its sample size.
* **Settings:** `cluster.bridge.sample` (default 500 source pages, limits 50
  to 5,000).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** the middle page of a path graph scores highest; sampling returns
  stable ranks over repeated runs with the same seed.
* **Verified:** 2026-12-02.

### L16.8 Topic neighborhood distillation

* **Origin:** paper-inspired.
* **What it does:** Builds a topic neighborhood around a hub, drops links that
  only exist between pages of the same author or thread, and rescores the
  rest so that a few thread-internal links don't create false hubs.
* **Sources:** Krishna Bharat and Monika R. Henzinger, *Improved algorithms
  for topic distillation in a hyperlinked environment*, SIGIR 1998, pages 104
  to 111, DOI 10.1145/290941.290972
  ([record](https://doi.org/10.1145/290941.290972)).
* **Clean-room note:** The published idea is to discount mutually reinforcing
  links between related pages and to use content to prune the neighborhood.
  Meanders applies it to thread and author relations on a forum, with its own
  discounts.
* **Settings:** `cluster.distill.same_thread_discount` (default 0.2, limits 0
  to 0.5, never below zero in use).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** ten links inside one thread count less than ten links from ten
  threads.
* **Verified:** 2026-12-02.

### L16.9 Cluster stability check

* **Origin:** paper-inspired.
* **What it does:** Compares the clusters from several runs and several
  methods, and reports how much they agree. A page that keeps changing cluster
  is marked unstable, and structure scores for it are discounted.
* **Sources:** Santo Fortunato, *Community detection in graphs*, Physics
  Reports 486(3-5), 2010, pages 75 to 174, DOI
  10.1016/j.physrep.2009.11.002
  ([arXiv](https://arxiv.org/abs/0906.0612)).
* **Clean-room note:** The published idea is a survey of detection methods and
  their comparison. Meanders writes its own agreement measure and thresholds.
* **Settings:** `cluster.stable.runs` (default 5, limits 3 to 20),
  `cluster.stable.min_agree` (default 0.7, limits 0.4 to 0.95).
* **Weight:** start 0.08, floor 0.03, ceiling 0.14, share cap 0.18.
* **Tests:** a graph with an obvious split gives agreement near 1; a random
  graph gives low agreement.
* **Verified:** 2026-12-02.

### L16.10 Pillar link requirement

* **Origin:** owner-designed (port of the plugin's pillar rule in
  `v3-prompt.md`; the brief's pillar mode; L10 cluster-planning count).
* **What it does:** In cluster-planning mode, requires exactly one internal
  link that points to the cluster's pillar page, in the place L10 allows. It
  tells the other methods which page is the hub for that run, whatever L16.6
  would have picked.
* **Sources:** the handoff brief (pillar mode); `v3-prompt.md`; L10.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `cluster.pillar.required_links` (default 1, limits 1 to 1);
  `cluster.sibling.required_links` (default 0, limits 0 to 1): the optional
  plugin rule that a published article links one article of the same topic
  group so none is left unlinked (ADR-0035).
* **Weight:** none (rule).
* **Tests:** a plan with no pillar link fails; a plan with two pillar links
  fails; a plan with one passes.
* **Sibling-link setting (ADR-0035).** `cluster.sibling.required_links` is a
  minimum, and `ledger.link.sibling_max` (part 9) and L10 stay the maximum
  (at most 1). With the default 0 nothing changes. With 1, a plan needs one link
  to a `Published` article of the same topic group. Edge cases: if
  `sibling_max` is 0 the setting is refused as inconsistent; if the group has no
  published sibling the rule is skipped and logged, never filled with a
  placeholder; a single-article group skips it. Tests: required 1 with a
  published sibling passes; required 1 with none is skipped and logged; required
  1 with `sibling_max` 0 is refused.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l16.<number>` (for example
  `methods.l16.2`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the graph size it ran on, the number of clusters and unstable
  pages, and the memory it used.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights, floors,
   ceilings and share caps for L16.1 to L16.9? Recommendation: approve them as
   starting points for the autotuner.
2. **Cluster source.** Should computed clusters override the topic groups you
   plan in C19? Recommendation: no. Computed clusters inform link scores, and
   your topic groups stay the plan.
3. **Run schedule.** How often should clusters be recomputed?
   Recommendation: weekly, with M5.4's schedule, and after any large batch of
   placements.
4. **Sibling-link mesh.** Closed by ADR-0035: it is a setting of L16.10.
