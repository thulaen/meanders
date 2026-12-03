# Family L29: cooperative and auction allocation (game theory)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This game-theory family treats limited link slots inside forum posts as scarce
resources allocated across competing destination pages. Using cooperative
value attribution (Shapley, Myerson, Banzhaf, nucleolus), truthful slot
auctions (Vickrey, VCG, generalized second price), stable two-sided matching,
bargaining solutions, and proportional-fairness shadow pricing, it guarantees
that every link slot goes to the highest social-welfare target while giving
every worthy topic cluster a fair share of internal link budgets.

All ten methods are paper-inspired from foundational peer-reviewed game-theory
and mechanism-design literature and implemented clean-room in Java. Under the
two-speed execution architecture (ADR-0091, Part 34), Monte Carlo Shapley
coalition values, Myerson graph shares, stable matchings, and shadow prices
pre-compute during the nightly `Heavy-JVM` window into PostgreSQL and Caffeine
lookup tables; daytime candidate scoring reads those tables in parallel via
`StructuredTaskScope` inside the live latency budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L29 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L29.1 | Shapley marginal link-value attribution | Paper-inspired (Shapley 1953) | 0.12 | 0.04 | 0.22 | 0.26 |
| L29.2 | Myerson graph-restricted coalition share | Paper-inspired (Myerson 1977) | 0.12 | 0.04 | 0.22 | 0.26 |
| L29.3 | VCG externality-adjusted slot allocation | Paper-inspired (Clarke 1971; Groves 1973) | 0.11 | 0.04 | 0.20 | 0.24 |
| L29.4 | Vickrey second-price margin confidence | Paper-inspired (Vickrey 1961) | 0.11 | 0.04 | 0.20 | 0.24 |
| L29.5 | Generalized second-price multi-slot ordering | Paper-inspired (Edelman et al. 2007) | 0.10 | 0.03 | 0.18 | 0.22 |
| L29.6 | Stable source-destination deferred acceptance | Paper-inspired (Gale & Shapley 1962) | 0.10 | 0.03 | 0.18 | 0.22 |
| L29.7 | Proportional-fairness shadow-price routing | Paper-inspired (Kelly et al. 1998) | 0.09 | 0.03 | 0.17 | 0.21 |
| L29.8 | Nash-Kalai bargaining balance across hubs | Paper-inspired (Nash 1950; Kalai & Smorodinsky 1975) | 0.09 | 0.03 | 0.17 | 0.21 |
| L29.9 | Nucleolus worst-coalition deficit relief | Paper-inspired (Schmeidler 1969) | 0.08 | 0.03 | 0.16 | 0.20 |
| L29.10 | Banzhaf pivotal-bridge swing index | Paper-inspired (Banzhaf 1965) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L29.1 Shapley marginal link-value attribution

* **Origin:** paper-inspired (Shapley 1953).
* **What it does:** Estimates each candidate link's average marginal
  contribution to cluster-level search visibility and reader completion across
  seeded coalition permutations so links that genuinely amplify a whole topic
  group beat links riding on an already dominant hub.
* **Sources:** Lloyd S. Shapley, *A Value for n-Person Games*, Contributions to
  the Theory of Games Vol. II, Annals of Mathematics Studies 28, Princeton
  University Press, 1953, pages 307 to 317, DOI 10.1515/9781400881970-018.
* **Clean-room note:** Uses the published permutation-average Shapley value
  concept, approximated cleanly in Java via seeded Monte Carlo sampling over
  cluster candidate sets during `Heavy-JVM`.
* **Settings:** `l29.shapley.mc_permutations` (default 200, limits 50 to 1000),
  `l29.shapley.coalition_cap` (default 25, limits 10 to 60).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Fairly
  attributes true incremental value rather than raw correlation.
* **Tests:** two symmetric candidates in a symmetric test graph receive equal
  Shapley attribution within sampling tolerance; fixed seed is deterministic.
* **Verified:** 2026-12-03.

### L29.2 Myerson graph-restricted coalition share

* **Origin:** paper-inspired (Myerson 1977).
* **What it does:** Restricts Shapley coalition formation to connected
  subgraphs of the actual forum link graph so candidate edges that unlock
  disconnected high-value topical neighborhoods receive higher coalition credit
  than redundant edges inside already fully connected neighborhoods.
* **Sources:** Roger B. Myerson, *Graphs and Cooperation in Games*, Mathematics
  of Operations Research 2(3), 1977, pages 225 to 229, DOI 10.1287/moor.2.3.225.
* **Clean-room note:** Uses the published graph-restricted cooperation value
  concept, implemented independently in Java over JGraphT connected-component
  decompositions during `Heavy-JVM`.
* **Settings:** `l29.myerson.sample_subgraphs` (default 150, limits 40 to
  600), `l29.myerson.bridge_multiplier` (default 1.25, limits 1.00 to 2.00).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Rewards
  edges that create genuine cooperative connectivity between topic groups.
* **Tests:** a single bridge edge linking two dense subgraphs gets a higher
  Myerson value than an interior redundant edge.
* **Verified:** 2026-12-03.

### L29.3 VCG externality-adjusted slot allocation

* **Origin:** paper-inspired (Clarke 1971; Groves 1973).
* **What it does:** Charges each candidate destination for the opportunity cost
  (externality) it imposes by occupying one of a source post's limited link
  slots, favoring targets whose net surplus above the displaced runner-up is
  largest.
* **Sources:** Edward H. Clarke, *Multipart Pricing of Public Goods*, Public
  Choice 11(1), 1971, pages 17 to 33, DOI 10.1007/BF01726210; Theodore Groves,
  *Incentives in Teams*, Econometrica 41(4), 1973, pages 617 to 631, DOI
  10.2307/1914085.
* **Clean-room note:** Uses the published Vickrey-Clarke-Groves externality
  surplus principle, implemented independently in Java over each source post's
  slot capacity (capped by L10).
* **Settings:** `l29.vcg.externality_weight` (default 0.40, limits 0.10 to
  0.80), `l29.vcg.slot_reserve_floor` (default 0.20, limits 0.05 to 0.50).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Prevents
  weak destinations from crowding out scarce high-value link slots.
* **Tests:** when two targets tie on raw relevance, the target imposing lower
  opportunity cost on alternative source pages wins the slot.
* **Verified:** 2026-12-03.

### L29.4 Vickrey second-price margin confidence

* **Origin:** paper-inspired (Vickrey 1961).
* **What it does:** Scores each winning candidate by its clean separation
  margin over the second-best competing target for the same anchor span,
  boosting unambiguous winners and flagging razor-thin ties for L14 diversity
  or owner inspection.
* **Sources:** William Vickrey, *Counterspeculation, Auctions, and Competitive
  Sealed Tenders*, Journal of Finance 16(1), 1961, pages 8 to 37, DOI
  10.1111/j.1540-6261.1961.tb02789.x.
* **Clean-room note:** Uses the published second-highest bid benchmark concept,
  computed independently in Java over the sorted candidate valuation list for
  each anchor slot.
* **Settings:** `l29.vickrey.min_margin` (default 0.05, limits 0.01 to 0.25),
  `l29.vickrey.margin_gain_cap` (default 0.40, limits 0.15 to 0.80).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Raises
  precision by favoring clear-cut link matches over noisy coin flips.
* **Tests:** a winner beating second place by 0.25 receives a higher margin
  confidence score than a winner ahead by 0.01.
* **Verified:** 2026-12-03.

### L29.5 Generalized second-price multi-slot ordering

* **Origin:** paper-inspired (Edelman, Ostrovsky & Schwarz 2007).
* **What it does:** When a long guide has two permitted link slots (per L10) at
  different scroll depths with unequal reader click-through rates, orders
  chosen destinations by quality-weighted marginal click yield so the highest-
  impact link sits in the higher-visibility earlier slot.
* **Sources:** Benjamin Edelman, Michael Ostrovsky, and Michael Schwarz,
  *Internet Advertising and the Generalized Second-Price Auction: Selling
  Billions of Dollars Worth of Keywords*, American Economic Review 97(1), 2007,
  pages 242 to 259, DOI 10.1257/aer.97.1.242.
* **Clean-room note:** Uses the published position-weighted multi-slot click-
  yield matching model, applied cleanly in Java strictly to internal organic
  content link slots (never paid ads).
* **Settings:** `l29.gsp.top_slot_ctr_ratio` (default 1.40, limits 1.05 to
  2.50), `l29.gsp.quality_exponent` (default 1.0, limits 0.5 to 2.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Puts the
  most helpful internal link where readers actually notice it.
* **Tests:** given two approved targets for one long post, the higher expected
  value target is assigned to the earlier, higher-CTR paragraph slot.
* **Verified:** 2026-12-03.

### L29.6 Stable source-destination deferred acceptance

* **Origin:** paper-inspired (Gale & Shapley 1962).
* **What it does:** Runs deterministic two-sided deferred acceptance during
  `Heavy-JVM` matching source-post link quotas against destination-page inbound
  pacing quotas (L11) so no unlinked source-destination pair mutually prefers
  each other over their assigned matches.
* **Sources:** David Gale and Lloyd S. Shapley, *College Admissions and the
  Stability of Marriage*, American Mathematical Monthly 69(1), 1962, pages 9 to
  15, DOI 10.1080/00029890.1962.11989827.
* **Clean-room note:** Uses the published many-to-many deferred-acceptance
  matching algorithm, implemented independently in Java over bounded per-cycle
  source and destination quotas.
* **Settings:** `l29.gs.source_quota_cap` (default 2, limits 1 to 4),
  `l29.gs.dest_weekly_quota` (default 5, limits 2 to 20).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Eliminates
  greedy mismatch across a full weekly batch of link suggestions.
* **Tests:** output matching contains zero blocking pairs where both source and
  destination strictly prefer each other over their assigned partners.
* **Verified:** 2026-12-03.

### L29.7 Proportional-fairness shadow-price routing

* **Origin:** paper-inspired (Kelly, Maulloo & Tan 1998).
* **What it does:** Maximizes summed logarithmic link utility across all
  deserving topic destinations subject to site-wide pacing limits, computing
  congestion shadow prices that automatically throttle over-fed targets and
  lift underserved guides.
* **Sources:** Frank P. Kelly, Aman K. Maulloo, and David K. H. Tan, *Rate
  Control for Communication Networks: Shadow Prices, Proportional Fairness and
  Stability*, Journal of the Operational Research Society 49(3), 1998, pages
  237 to 252, DOI 10.1057/palgrave.jors.2600523.
* **Clean-room note:** Uses the published log-utility proportional-fairness and
  dual shadow-price update concept, implemented independently in Java during
  `Heavy-JVM`.
* **Settings:** `l29.kelly.step_size` (default 0.05, limits 0.01 to 0.25),
  `l29.kelly.shadow_cap` (default 2.0, limits 0.5 to 5.0).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Achieves
  smooth, starvation-free allocation of link equity across all categories.
* **Tests:** an underserved target with 1 inbound link yields higher marginal
  log-utility than an identical-quality target with 20 inbound links.
* **Verified:** 2026-12-03.

### L29.8 Nash-Kalai bargaining balance across hubs

* **Origin:** paper-inspired (Nash 1950; Kalai & Smorodinsky 1975).
* **What it does:** Balances link-budget allocation between competing topic
  clusters relative to each cluster's realistic demand utopia point, ensuring
  proportional progress across all active topic hubs rather than letting one
  high-volume topic starve quieter evergreen sections.
* **Sources:** John F. Nash Jr., *The Bargaining Problem*, Econometrica 18(2),
  1950, pages 155 to 162, DOI 10.2307/1907266; Ehud Kalai and Meir Smorodinsky,
  *Other Solutions to Nash's Bargaining Problem*, Econometrica 43(3), 1975,
  pages 513 to 518, DOI 10.2307/1914280.
* **Clean-room note:** Uses the published Nash-product and Kalai-Smorodinsky
  utopia-ratio bargaining principles, computed independently in Java across C19
  topic groups.
* **Settings:** `l29.bargain.utopia_blend` (default 0.50, limits 0.00 to 1.00),
  `l29.bargain.disagreement_floor` (default 0.05, limits 0.01 to 0.20).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Guarantees
  fair cross-topic link growth across the whole forum.
* **Tests:** a cluster further behind its proportional utopia ratio scores
  higher than a cluster already near saturation.
* **Verified:** 2026-12-03.

### L29.9 Nucleolus worst-coalition deficit relief

* **Origin:** paper-inspired (Schmeidler 1969).
* **What it does:** Lexicographically identifies the most link-starved topic
  sub-clusters (highest unmet demand excess) and grants priority relief to
  candidate links that reduce that worst-case deficit first.
* **Sources:** David Schmeidler, *The Nucleolus of a Characteristic Function
  Game*, SIAM Journal on Applied Mathematics 17(6), 1969, pages 1163 to 1170,
  DOI 10.1137/0117107.
* **Clean-room note:** Uses the published lexicographic min-max coalition
  excess concept, approximated cleanly in Java over C4/C19 topic cluster
  link-deficit rankings during `Heavy-JVM`.
* **Settings:** `l29.nucleolus.deficit_power` (default 2.0, limits 1.0 to 4.0),
  `l29.nucleolus.top_k_clusters` (default 20, limits 5 to 100).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  chronic orphan pockets from ever being left behind.
* **Tests:** a candidate serving the cluster with the highest unmet link
  deficit receives the highest nucleolus relief score.
* **Verified:** 2026-12-03.

### L29.10 Banzhaf pivotal-bridge swing index

* **Origin:** paper-inspired (Banzhaf 1965).
* **What it does:** Counts how often a candidate link is the decisive swing
  edge that brings a thin or under-linked destination above its minimum healthy
  inbound-link threshold, prioritizing links that make a real structural
  difference.
* **Sources:** John F. Banzhaf III, *Weighted Voting Doesn't Work: A
  Mathematical Analysis*, Rutgers Law Review 19(2), 1965, pages 317 to 343.
* **Clean-room note:** Uses the published pivotal-swing counting index,
  implemented independently in Java over per-destination healthy-inbound
  thresholds during `Heavy-JVM`.
* **Settings:** `l29.banzhaf.healthy_inbound_quota` (default 3, limits 2 to
  10), `l29.banzhaf.swing_samples` (default 100, limits 30 to 500).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Focuses
  effort on pivotal links that lift pages over critical visibility thresholds.
* **Tests:** a link bringing a destination from 2 to 3 inbound links (quota 3)
  gets a strictly higher swing index than one taking a page from 20 to 21.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l29.<number>` (for example
  `methods.l29.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, matching stability count, shadow-price
  dispersion, cache hit ratio, and memory usage under `resources.cap_gb`
  (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
