# Family L21: foraging and pheromone trails (biology)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This biology-inspired family models reader navigation across the forum link
graph as collective foraging. Pages and internal link paths that consistently
guide readers to answers accumulate virtual pheromone reinforcement, while
stale or ignored trails evaporate over time. Slime-mold transport conductivity,
chemotaxis gradients, optimal patch-leaving thresholds, Levy-flight jumps, and
quorum-sensing triggers balance reliable main trails against structured
discovery of under-linked threads.

All ten methods are paper-inspired from primary peer-reviewed literature and
implemented clean-room in Java using JGraphT and the Java Vector API. Under the
two-speed execution architecture (ADR-0091, Part 34), whole-graph foraging
potentials and pheromone matrices pre-compute during the nightly `Heavy-JVM`
window into PostgreSQL and Caffeine lookup tables; daytime candidate scoring
reads those pre-computed tables in parallel via `StructuredTaskScope` inside
the live latency budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L21 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L21.1 | Ant-system pheromone trail reinforcement | Paper-inspired (Dorigo et al. 1996) | 0.12 | 0.04 | 0.22 | 0.26 |
| L21.2 | Ant-colony local trail evaporation | Paper-inspired (Dorigo & Gambardella 1997) | 0.12 | 0.04 | 0.22 | 0.26 |
| L21.3 | Bounded min-max pheromone clamping | Paper-inspired (Stutzle & Hoos 2000) | 0.11 | 0.04 | 0.20 | 0.24 |
| L21.4 | Slime-mold adaptive tube conductivity | Paper-inspired (Tero et al. 2010) | 0.11 | 0.04 | 0.20 | 0.24 |
| L21.5 | Physarum shortest-corridor pruning | Paper-inspired (Nakagaki et al. 2000) | 0.10 | 0.03 | 0.18 | 0.22 |
| L21.6 | Chemotaxis relevance-gradient ascent | Paper-inspired (Keller & Segel 1970) | 0.10 | 0.03 | 0.18 | 0.22 |
| L21.7 | Bacterial run-and-tumble exploration | Paper-inspired (Passino 2002) | 0.09 | 0.03 | 0.17 | 0.21 |
| L21.8 | Marginal-value patch-leaving exit score | Paper-inspired (Charnov 1976) | 0.09 | 0.03 | 0.17 | 0.21 |
| L21.9 | Levy-flight long-range topic jump | Paper-inspired (Viswanathan et al. 1999) | 0.08 | 0.03 | 0.16 | 0.20 |
| L21.10 | Quorum-sensing cluster promotion threshold | Paper-inspired (Fuqua et al. 1994) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L21.1 Ant-system pheromone trail reinforcement

* **Origin:** paper-inspired (Dorigo, Maniezzo & Colorni 1996).
* **What it does:** Maintains a virtual pheromone weight on every internal link
  edge and candidate pair, depositing reinforcement proportional to verified
  GA4 click-through and downstream session engagement so productive navigation
  paths stand out during candidate scoring.
* **Sources:** Marco Dorigo, Vittorio Maniezzo, and Alberto Colorni, *Ant
  System: Optimization by a Colony of Cooperating Agents*, IEEE Transactions on
  Systems, Man, and Cybernetics Part B 26(1), 1996, pages 29 to 41, DOI
  10.1109/3477.484436.
* **Clean-room note:** Uses the published concept of positive feedback via edge
  trail deposits, implemented independently in Java over Meanders' nightly link
  graph and first-party GA4 click-flow aggregates.
* **Settings:** `l21.ant.deposit_rate` (default 0.15, limits 0.05 to 0.40),
  `l21.ant.alpha_exponent` (default 1.0, limits 0.5 to 2.0).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Primary
  collective-navigation signal for reinforcing paths readers actually follow.
* **Tests:** candidate edges along paths with high GA4 click-through outscore
  unused edges with identical text similarity; deterministic output given a
  fixed snapshot and seed.
* **Verified:** 2026-12-03.

### L21.2 Ant-colony local trail evaporation

* **Origin:** paper-inspired (Dorigo & Gambardella 1997).
* **What it does:** Applies multiplicative trail evaporation each cycle to
  existing high-traffic edges whenever a link is placed or repeatedly served,
  preventing a handful of early popular threads from monopolizing all future
  link suggestions across a topic cluster.
* **Sources:** Marco Dorigo and Luca Maria Gambardella, *Ant Colony System: A
  Cooperative Learning Approach to the Traveling Salesman Problem*, IEEE
  Transactions on Evolutionary Computation 1(1), 1997, pages 53 to 66, DOI
  10.1109/4235.585892.
* **Clean-room note:** Uses the published local-update evaporation principle to
  diversify path selection, implemented independently in Java over Meanders'
  placement history tables.
* **Settings:** `l21.evap.decay_rho` (default 0.10, limits 0.02 to 0.35),
  `l21.evap.local_step` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Balances
  L21.1 so trails stay fresh and do not lock onto stale hubs.
* **Tests:** repeated placements to the same destination reduce its evaporation
  factor monotonically until untouched peer pages catch up.
* **Verified:** 2026-12-03.

### L21.3 Bounded min-max pheromone clamping

* **Origin:** paper-inspired (Stutzle & Hoos 2000).
* **What it does:** Clamps every edge's virtual trail strength inside explicit
  positive lower and upper bounds during `Heavy-JVM` iteration, guaranteeing
  that cold-start or older threads never decay to zero probability and no
  single hub saturates the score distribution.
* **Sources:** Thomas Stutzle and Holger H. Hoos, *MAX-MIN Ant System*, Future
  Generation Computer Systems 16(8), 2000, pages 889 to 914, DOI
  10.1016/S0167-739X(00)00043-1.
* **Clean-room note:** Uses the published idea of explicit min-max trail bounds
  to prevent premature stagnation, written independently in Java with bounds
  aligned to ADR-0017 balance principles.
* **Settings:** `l21.minmax.tau_min` (default 0.05, limits 0.01 to 0.20),
  `l21.minmax.tau_max` (default 0.95, limits 0.70 to 0.99).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Keeps
  collective trail scores numerically stable and non-degenerate.
* **Tests:** extreme simulated click counts never push any edge above
  `l21.minmax.tau_max` or below `l21.minmax.tau_min`.
* **Verified:** 2026-12-03.

### L21.4 Slime-mold adaptive tube conductivity

* **Origin:** paper-inspired (Tero et al. 2010).
* **What it does:** Models internal links as fluid-carrying tubes connecting
  high-impression entry threads to high-answer destination threads, updating
  edge conductivity iteratively so candidate links that improve total network
  transport efficiency per edge cost receive higher scores.
* **Sources:** Atsushi Tero, Seiji Takagi, Tetsu Saigusa, Kentaro Ito, Dan P.
  Bebber, Mark D. Fricker, Kenji Yumiki, Ryo Kobayashi, and Toshiyuki Nakagaki,
  *Rules for Biologically Inspired Adaptive Network Design*, Science 327(5964),
  2010, pages 439 to 442, DOI 10.1126/science.1177894.
* **Clean-room note:** Uses the published adaptive flow-conductivity feedback
  idea, implemented independently in Java using sparse linear-system iterations
  over the forum graph during `Heavy-JVM`.
* **Settings:** `l21.physarum.flow_gamma` (default 1.2, limits 0.8 to 1.8),
  `l21.physarum.iterations` (default 30, limits 10 to 100).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Rewards
  fault-tolerant, efficient link backbones between entry pages and guides.
* **Tests:** adding a shortcut edge connecting two disconnected high-demand
  subgraphs raises transport efficiency and scores higher than a redundant edge
  inside an already dense clique.
* **Verified:** 2026-12-03.

### L21.5 Physarum shortest-corridor pruning

* **Origin:** paper-inspired (Nakagaki, Yamada & Toth 2000).
* **What it does:** Evaluates whether a candidate link shortens multi-hop
  navigation dead-ends from orphan or deep forum threads to canonical topic
  hubs, penalizing meandering multi-hop detours when a clean direct corridor
  exists.
* **Sources:** Toshiyuki Nakagaki, Hiroyasu Yamada, and Agota Toth,
  *Intelligence: Maze-solving by an amoeboid organism*, Nature 407, 2000, page
  470, DOI 10.1038/35035159.
* **Clean-room note:** Uses the published maze-shortcutting concept, written
  independently in Java over shortest-path hop reductions in JGraphT.
* **Settings:** `l21.corridor.max_hops` (default 4, limits 2 to 8),
  `l21.corridor.min_gain_hops` (default 1, limits 1 to 3).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Cuts click
  depth for deep threads without creating redundant hub clutter.
* **Tests:** a candidate reducing hop distance from 5 to 2 outscores a
  candidate connecting nodes already 1 hop apart.
* **Verified:** 2026-12-03.

### L21.6 Chemotaxis relevance-gradient ascent

* **Origin:** paper-inspired (Keller & Segel 1970).
* **What it does:** Treats destination information gain and Search Console
  demand as a chemical attractant field across the topic embedding space,
  scoring candidates higher when moving from source to destination climbs a
  clear semantic and answer-completeness gradient.
* **Sources:** Evelyn F. Keller and Lee A. Segel, *Initiation of slime mold
  aggregation viewed as an instability*, Journal of Theoretical Biology 26(3),
  1970, pages 399 to 415, DOI 10.1016/0022-5193(70)90092-5.
* **Clean-room note:** Uses the published concept of directed movement up an
  attractant concentration gradient, implemented independently in Java using
  pre-computed C1 information-gain and embedding neighborhood differentials.
* **Settings:** `l21.chemo.gradient_scale` (default 1.0, limits 0.25 to 3.0),
  `l21.chemo.diffusivity` (default 0.20, limits 0.05 to 0.50).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Guides
  links from thin question threads toward richer authoritative answers.
* **Tests:** linking a thin question thread to a comprehensive guide yields a
  strictly positive gradient score; reversing the direction yields a lower
  score.
* **Verified:** 2026-12-03.

### L21.7 Bacterial run-and-tumble exploration

* **Origin:** paper-inspired (Passino 2002).
* **What it does:** Keeps following a profitable destination neighborhood while
  historical accept rates improve ("run"), and triggers controlled directional
  re-orientation ("tumble") toward neighboring subtopics when marginal link
  utility flattens out.
* **Sources:** Kevin M. Passino, *Biomimicry of bacterial foraging for
  distributed optimization and control*, IEEE Control Systems Magazine 22(3),
  2002, pages 52 to 67, DOI 10.1109/MCS.2002.1004010.
* **Clean-room note:** Uses the published chemotactic run-and-tumble heuristic,
  written independently in Java with deterministic seeded tie-breaking and
  first-party accept-rate deltas.
* **Settings:** `l21.bfo.max_run_steps` (default 4, limits 2 to 10),
  `l21.bfo.tumble_penalty_floor` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Prevents
  link suggestions from getting stuck in locally saturated sub-clusters.
* **Tests:** when a sub-cluster's rolling accept rate drops below threshold,
  the tumble term shifts score preference to adjacent untested subtopics.
* **Verified:** 2026-12-03.

### L21.8 Marginal-value patch-leaving exit score

* **Origin:** paper-inspired (Charnov 1976).
* **What it does:** Compares the expected remaining answer gain of staying
  inside the source page's immediate topic patch against the site-wide average
  return rate, boosting outward links to a deeper complementary guide once the
  source thread's local detail is exhausted.
* **Sources:** Eric L. Charnov, *Optimal foraging, the marginal value theorem*,
  Theoretical Population Biology 9(2), 1976, pages 129 to 136, DOI
  10.1016/0040-5809(76)90040-X.
* **Clean-room note:** Uses the published marginal-value patch-departure rule,
  implemented independently in Java from C20 segment-depth curves and GA4 exit
  scroll/engagement metrics.
* **Settings:** `l21.mvt.travel_cost_weight` (default 0.30, limits 0.10 to 0.70),
  `l21.mvt.min_patch_ratio` (default 0.85, limits 0.50 to 1.20).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Times
  outbound links for natural reader transitions out of short or partial posts.
* **Tests:** a short thread whose local gain falls below the site mean receives
  a higher patch-exit score toward a deep guide than a self-contained handbook.
* **Verified:** 2026-12-03.

### L21.9 Levy-flight long-range topic jump

* **Origin:** paper-inspired (Viswanathan et al. 1999).
* **What it does:** Combines frequent short-range intra-cluster links with rare
  power-law long-range semantic bridges across related forum sections so
  cross-cutting topics stay discoverable without polluting tight clusters.
* **Sources:** G. M. Viswanathan, Sergey V. Buldyrev, Shlomo Havlin, M. G. E.
  da Luz, E. P. Raposo, and H. Eugene Stanley, *Optimizing the success of
  random searches*, Nature 401, 1999, pages 911 to 914, DOI 10.1038/44831.
* **Clean-room note:** Uses the published heavy-tailed step-length search
  distribution concept, implemented deterministically in Java over embedding
  distance percentiles with strict topical relevance floor enforcement.
* **Settings:** `l21.levy.mu_exponent` (default 2.0, limits 1.5 to 2.8),
  `l21.levy.max_cross_cluster_share` (default 0.15, limits 0.05 to 0.30).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  echo-chamber silos while keeping cross-topic jumps sparse and relevant.
* **Tests:** with `l21.levy.mu_exponent` set to 2.0, long-range candidates pass
  only when semantic similarity exceeds floor and share stays within cap.
* **Verified:** 2026-12-03.

### L21.10 Quorum-sensing cluster promotion threshold

* **Origin:** paper-inspired (Fuqua, Winans & Greenberg 1994).
* **What it does:** Tracks how many independent forum threads discuss an
  emerging subtopic entity and boosts links toward the designated canonical
  thread once independent mention density crosses a quorum threshold, turning
  scattered replies into a structured hub.
* **Sources:** W. Claiborne Fuqua, Stephen C. Winans, and E. Peter Greenberg,
  *Quorum sensing in bacteria: the LuxR-LuxI family of cell density-responsive
  transcriptional regulators*, Journal of Bacteriology 176(2), 1994, pages 269
  to 275, DOI 10.1128/jb.176.2.269-275.1994.
* **Clean-room note:** Uses the published density-dependent collective switch
  concept, implemented independently in Java over C3 entity mention counts per
  distinct thread.
* **Settings:** `l21.quorum.min_distinct_threads` (default 5, limits 3 to 20),
  `l21.quorum.sigmoid_slope` (default 1.5, limits 0.5 to 4.0).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Coordinates
  linking around newly emerging forum topics once enough discussion exists.
* **Tests:** a target topic mentioned in 8 distinct threads triggers a strictly
  higher quorum score than a one-off topic mentioned in 2 threads.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l21.<number>` (for example
  `methods.l21.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, pre-computed lookup table row count, cache
  hit ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
