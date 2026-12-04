# Family L22: ecology and homeostasis (biology)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This biology-inspired family treats the forum's internal-link graph as a living
ecosystem that must stay diverse, resilient, and balanced under finite reader
attention. It prevents over-crowded link niches, respects page carrying
capacity, preserves keystone hub threads, rewards trophic flow from beginner
questions to deep guides, and suppresses spammy or anomalous link bursts using
artificial immune-network filtering.

All ten methods are paper-inspired from primary peer-reviewed literature and
implemented clean-room in Java using JGraphT and PostgreSQL aggregates. Under
the two-speed execution architecture (ADR-0091, Part 34), whole-graph stability
matrices, trophic levels, and ecological diversity indices pre-compute during
the nightly `Heavy-JVM` window into PostgreSQL and Caffeine lookup tables;
daytime candidate scoring reads those tables in parallel via
`StructuredTaskScope` inside the live latency budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L22 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L22.1 | Connectance stability margin | Paper-inspired (May 1972) | 0.12 | 0.04 | 0.22 | 0.26 |
| L22.2 | Cluster resilience and basin recovery | Paper-inspired (Holling 1973) | 0.12 | 0.04 | 0.22 | 0.26 |
| L22.3 | Mutualistic nestedness alignment | Paper-inspired (Bascompte et al. 2003) | 0.11 | 0.04 | 0.20 | 0.24 |
| L22.4 | Trophic coherence hierarchy flow | Paper-inspired (Johnson et al. 2014) | 0.11 | 0.04 | 0.20 | 0.24 |
| L22.5 | Keystone hub protection score | Paper-inspired (Paine 1966) | 0.10 | 0.03 | 0.18 | 0.22 |
| L22.6 | Metapopulation patch re-colonization | Paper-inspired (Hanski 1998) | 0.10 | 0.03 | 0.18 | 0.22 |
| L22.7 | Pathway redundancy diversity index | Paper-inspired (MacArthur 1955) | 0.09 | 0.03 | 0.17 | 0.21 |
| L22.8 | Inverse-Simpson target concentration guard | Paper-inspired (Simpson 1949) | 0.09 | 0.03 | 0.17 | 0.21 |
| L22.9 | Artificial immune anomaly suppression | Paper-inspired (de Castro & Timmis 2002) | 0.08 | 0.03 | 0.16 | 0.20 |
| L22.10 | Niche partitioning and carrying capacity | Paper-inspired (Tilman 1982) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L22.1 Connectance stability margin

* **Origin:** paper-inspired (May 1972).
* **What it does:** Tracks each topic cluster's edge connectance and weight
  variance against an ecological stability threshold, penalizing candidate
  links that push an already over-wired cluster into noisy all-to-all link
  spaghetti.
* **Sources:** Robert M. May, *Will a Large Complex System be Stable?*, Nature
  238, 1972, pages 413 to 414, DOI 10.1038/238413a0.
* **Clean-room note:** Uses the published complexity-stability trade-off
  between network size, connectance, and interaction variance, written
  independently in Java over cluster adjacency subgraphs.
* **Settings:** `l22.may.max_connectance` (default 0.35, limits 0.10 to 0.70),
  `l22.may.variance_penalty` (default 0.50, limits 0.10 to 1.50).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Keeps
  topic clusters structured instead of collapsing into dense meshes.
* **Tests:** a sparse cluster scores higher for a new link than an already
  near-clique cluster of the same size.
* **Verified:** 2026-12-03.

### L22.2 Cluster resilience and basin recovery

* **Origin:** paper-inspired (Holling 1973).
* **What it does:** Measures how well a topic cluster retains internal
  reachability if a top thread is archived, moved, or loses search rankings,
  boosting candidate links that establish a second independent route into
  single-entry subtopics.
* **Sources:** C. S. Holling, *Resilience and Stability of Ecological Systems*,
  Annual Review of Ecology and Systematics 4, 1973, pages 1 to 23, DOI
  10.1146/annurev.es.04.110173.000245.
* **Clean-room note:** Uses the published ecological resilience concept
  (persistence of function under shock), implemented in Java via node-removal
  reachability deltas during `Heavy-JVM`.
* **Settings:** `l22.holling.min_alt_paths` (default 2, limits 2 to 5),
  `l22.holling.shock_sample_size` (default 50, limits 10 to 200).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Protects
  traffic flow against deleted, merged, or seasonal forum threads.
* **Tests:** adding a second independent inbound path to a sub-tree behind a
  single articulation thread outscores adding a fourth link to a hub.
* **Verified:** 2026-12-03.

### L22.3 Mutualistic nestedness alignment

* **Origin:** paper-inspired (Bascompte et al. 2003).
* **What it does:** Evaluates the bipartite structure between broad generalist
  hubs and narrow specialist threads, rewarding links that pair specialist
  threads with their natural generalist hub rather than isolating specialists
  in disconnected pairs.
* **Sources:** Jordi Bascompte, Pedro Jordano, Carlos J. Melian, and Jens M.
  Olesen, *The nested assembly of plant-animal mutualistic networks*, PNAS
  100(16), 2003, pages 9383 to 9387, DOI 10.1073/pnas.1633576100.
* **Clean-room note:** Uses the published nestedness metric on bipartite
  generalist-specialist graphs, computed independently in Java from C4 cluster
  specificity tiers.
* **Settings:** `l22.nested.specialist_degree_cap` (default 5, limits 2 to 15),
  `l22.nested.generalist_min_degree` (default 15, limits 5 to 50).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Encourages
  clean core-periphery cohesion across broad guides and narrow threads.
* **Tests:** linking a narrow specialist thread to a relevant generalist hub
  raises nestedness more than linking two unrelated leaf threads.
* **Verified:** 2026-12-03.

### L22.4 Trophic coherence hierarchy flow

* **Origin:** paper-inspired (Johnson et al. 2014).
* **What it does:** Assigns every page a directed trophic level from raw
  entry questions (basal level) up to synthesized pillar guides (apex level)
  and rewards candidates whose directed step stays coherent with the cluster's
  knowledge hierarchy rather than creating tangled cycles.
* **Sources:** Samuel Johnson, Virginia Dominguez-Garcia, Luca Donetti, and
  Miguel A. Munoz, *Trophic coherence determines food-web stability*, PNAS
  111(50), 2014, pages 17923 to 17928, DOI 10.1073/pnas.1409077111.
* **Clean-room note:** Uses the published trophic-level incoherence parameter,
  computed independently in Java over directed internal-link adjacency matrices
  with basal entry pages defined from Search Console landing queries; returns
  `"not run"` during Day 1–60 cold start when zero basal entry pages or zero
  directed edges exist (zero `NaN`/0-div, Gap 260 / ADR-0097).
* **Settings:** `l22.trophic.target_step` (default 1.0, limits 0.5 to 1.5),
  `l22.trophic.cycle_penalty` (default 0.40, limits 0.10 to 0.90).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Keeps
  link hierarchies clean and avoids confusing circular cross-linking.
* **Tests:** a directed link from a level-1 question to a level-2 guide
  reduces trophic incoherence compared to a backward loop.
* **Verified:** 2026-12-03.

### L22.5 Keystone hub protection score

* **Origin:** paper-inspired (Paine 1966).
* **What it does:** Identifies keystone threads whose removal would fragment
  reader journeys across several subtopics, boosting supportive links to and
  from under-reinforced keystones while preventing over-reliance on any single
  fragile thread.
* **Sources:** Robert T. Paine, *Food Web Complexity and Species Diversity*,
  The American Naturalist 100(910), 1966, pages 65 to 75, DOI 10.1086/282400.
* **Clean-room note:** Uses the published keystone-species structural-impact
  concept, computed independently in Java via centrality-weighted reachability
  sensitivity during `Heavy-JVM`.
* **Settings:** `l22.keystone.min_impact_ratio` (default 0.05, limits 0.01 to
  0.20), `l22.keystone.redundancy_target` (default 3, limits 2 to 8).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  critical cross-topic threads healthy and well-supported.
* **Tests:** a bridge thread connecting three subtopics scores higher as a
  keystone target than a leaf thread with equal raw traffic.
* **Verified:** 2026-12-03.

### L22.6 Metapopulation patch re-colonization

* **Origin:** paper-inspired (Hanski 1998).
* **What it does:** Models dormant or freshly updated forum subtopics as
  habitat patches subject to link extinction and re-colonization, boosting
  candidate links from active traffic patches into isolated high-quality
  threads whose inbound flow has dried up.
* **Sources:** Ilkka Hanski, *Metapopulation dynamics*, Nature 396, 1998, pages
  41 to 49, DOI 10.1038/23876.
* **Clean-room note:** Uses the published patch-occupancy colonization versus
  extinction balance concept, implemented independently in Java using rolling
  GA4 session arrival counts and semantic patch distance; returns `"not run"`
  during Day 1–60 cold start when observed GA4 history is shorter than
  `l22.meta.dormant_days` or patch denominator is zero (Gap 260 / ADR-0097).
* **Settings:** `l22.meta.dormant_days` (default 45, limits 14 to 180),
  `l22.meta.dispersal_alpha` (default 0.25, limits 0.05 to 1.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Revives
  high-value evergreen threads that slipped into link isolation.
* **Tests:** a high-quality thread with zero recent internal clicks receives a
  higher colonization score than an already heavily clicked peer.
* **Verified:** 2026-12-03.

### L22.7 Pathway redundancy diversity index

* **Origin:** paper-inspired (MacArthur 1955).
* **What it does:** Computes the Shannon entropy of distinct multi-hop reader
  pathways reaching a destination cluster, rewarding candidates that add
  genuinely different thematic entry points rather than duplicating an existing
  link corridor.
* **Sources:** Robert MacArthur, *Fluctuations of Animal Populations and a
  Measure of Community Stability*, Ecology 36(3), 1955, pages 533 to 536, DOI
  10.2307/1929601.
* **Clean-room note:** Uses the published pathway-entropy stability measure,
  written independently in Java over sampled 2-hop and 3-hop paths into each
  destination cluster.
* **Settings:** `l22.macarthur.max_hop_depth` (default 3, limits 2 to 5),
  `l22.macarthur.min_entropy_gain` (default 0.02, limits 0.005 to 0.15).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Rewards
  diverse entry routes into important guides.
* **Tests:** linking from a new source subtopic yields a strictly higher
  pathway entropy delta than adding a fifth link from the same source section.
* **Verified:** 2026-12-03.

### L22.8 Inverse-Simpson target concentration guard

* **Origin:** paper-inspired (Simpson 1949).
* **What it does:** Measures the concentration of a source page's and section's
  outgoing links across destinations using the inverse Simpson diversity index,
  dampening candidates that would over-concentrate outgoing links onto one or
  two repeated targets.
* **Sources:** E. H. Simpson, *Measurement of Diversity*, Nature 163, 1949,
  page 688, DOI 10.1038/163688a0.
* **Clean-room note:** Uses the published Simpson concentration statistic,
  computed independently in Java over section-level out-link target frequency
  histograms.
* **Settings:** `l22.simpson.window_days` (default 90, limits 30 to 365),
  `l22.simpson.min_effective_targets` (default 4.0, limits 2.0 to 15.0).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Spreads
  link equity across worthy guides instead of over-feeding one URL.
* **Tests:** a destination already holding 70% of recent section placements
  receives a lower diversity delta than an under-linked target in the same
  section.
* **Verified:** 2026-12-03.

### L22.9 Artificial immune anomaly suppression

* **Origin:** paper-inspired (de Castro & Timmis 2002).
* **What it does:** Maintains a compact memory repertoire of normal accepted
  link feature signatures and suppresses candidates whose sudden burst pattern,
  anchor-to-topic mismatch, or unnatural degree spike resembles previously
  rejected "non-self" patterns.
* **Sources:** Leandro N. de Castro and Jon Timmis, *An Artificial Immune
  Network for Multimodal Function Optimization*, Proceedings of the 2002 IEEE
  Congress on Evolutionary Computation (CEC 2002), pages 699 to 704, DOI
  10.1109/CEC.2002.1007011.
* **Clean-room note:** Uses the published clonal-suppression and affinity
  threshold concept for anomaly memory cells, implemented independently in Java
  over owner accept/reject feature vectors.
* **Settings:** `l22.immune.suppression_radius` (default 0.20, limits 0.05 to
  0.50), `l22.immune.memory_cap` (default 500, limits 100 to 2000).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Adds an
  adaptive ecological defense against repetitive low-quality link bursts.
* **Tests:** a candidate closely matching a cluster of rejected spammy patterns
  is suppressed relative to an accepted-profile candidate.
* **Verified:** 2026-12-03.

### L22.10 Niche partitioning and carrying capacity

* **Origin:** paper-inspired (Tilman 1982).
* **What it does:** Assigns each source page and topic niche a soft carrying
  capacity based on post length, reader scroll depth, and existing outbound
  link density, penalizing links into niches that already compete for the same
  limited reader clicks.
* **Sources:** David Tilman, *Resource Competition and Community Structure*,
  Princeton University Press, 1982, ISBN 9780691083018.
* **Clean-room note:** Uses the published resource-ratio niche partitioning and
  carrying-capacity concept, implemented independently in Java over C20 post
  word counts and existing outbound link counts.
* **Settings:** `l22.niche.words_per_link_capacity` (default 250, limits 100 to
  600), `l22.niche.overlap_penalty` (default 0.35, limits 0.10 to 0.80).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  link crowding on short posts and separates overlapping destination niches.
* **Tests:** a 1,200-word guide with 1 existing link scores higher on carrying
  capacity than a 220-word reply already carrying 2 links.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l22.<number>` (for example
  `methods.l22.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, ecosystem stability summary gauges, cache
  hit ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
