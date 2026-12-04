# Family L23: neuro-vascular morphogenesis (biology)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This biology-inspired family adapts neuroscience plasticity and vascular
branching laws to internal-link architecture. Pages frequently co-visited in
the right sequence strengthen like Hebbian synapses, over-active hubs undergo
homeostatic scaling and lateral inhibition, weak noisy edges are pruned, and
topic trees branch proportionally to flow demand like vascular vessels obeying
Murray's law and allometric scaling while preserving small-world reachability.

All ten methods are paper-inspired from primary peer-reviewed literature and
implemented clean-room in Java using JGraphT and the Java Vector API. Under the
two-speed execution architecture (ADR-0091, Part 34), synaptic plasticity
weights, vascular branching ratios, and small-world connectome statistics
pre-compute during the nightly `Heavy-JVM` window into PostgreSQL and Caffeine
lookup tables; daytime candidate scoring reads those tables in parallel via
`StructuredTaskScope` inside the live latency budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L23 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L23.1 | Oja-normalized Hebbian co-activation | Paper-inspired (Oja 1982) | 0.12 | 0.04 | 0.22 | 0.26 |
| L23.2 | Spike-timing directional link plasticity | Paper-inspired (Bi & Poo 1998) | 0.12 | 0.04 | 0.22 | 0.26 |
| L23.3 | Sliding-threshold metaplasticity (BCM) | Paper-inspired (Bienenstock et al. 1982) | 0.11 | 0.04 | 0.20 | 0.24 |
| L23.4 | Homeostatic synaptic scaling | Paper-inspired (Turrigiano 2008) | 0.11 | 0.04 | 0.20 | 0.24 |
| L23.5 | Activity-dependent synaptic pruning guard | Paper-inspired (Chechik et al. 1998) | 0.10 | 0.03 | 0.18 | 0.22 |
| L23.6 | Lateral inhibition between close rivals | Paper-inspired (Hartline et al. 1956) | 0.10 | 0.03 | 0.18 | 0.22 |
| L23.7 | Murray-law vascular branching proportion | Paper-inspired (Murray 1926) | 0.09 | 0.03 | 0.17 | 0.21 |
| L23.8 | Allometric fractal subtopic scaling | Paper-inspired (West et al. 1997) | 0.09 | 0.03 | 0.17 | 0.21 |
| L23.9 | Reaction-diffusion hub spacing | Paper-inspired (Turing 1952) | 0.08 | 0.03 | 0.16 | 0.20 |
| L23.10 | Small-world wiring-efficiency index | Paper-inspired (Watts & Strogatz 1998) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L23.1 Oja-normalized Hebbian co-activation

* **Origin:** paper-inspired (Oja 1982).
* **What it does:** Strengthens candidate links between pairs of threads that
  consistently co-activate in reader sessions and Search Console query overlap,
  applying unit-norm Oja stabilization so weights converge cleanly instead of
  growing without bound on high-traffic pages.
* **Sources:** Erkki Oja, *Simplified neuron model as a principal component
  analyzer*, Journal of Mathematical Biology 15(3), 1982, pages 267 to 273, DOI
  10.1007/BF00275687.
* **Clean-room note:** Uses the published normalized Hebbian weight-update
  rule, written independently in Java over GA4 co-visitation and query-overlap
  vectors during `Heavy-JVM`.
* **Settings:** `l23.oja.learning_rate` (default 0.05, limits 0.01 to 0.20),
  `l23.oja.window_days` (default 60, limits 14 to 180).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Captures
  natural reader co-activation without runaway popularity bias.
* **Tests:** repeated co-activation increases pair weight while keeping the
  source vector norm bounded near 1.0.
* **Verified:** 2026-12-03.

### L23.2 Spike-timing directional link plasticity

* **Origin:** paper-inspired (Bi & Poo 1998).
* **What it does:** Distinguishes link direction using first-party GA4 Data
  API landing-page-to-next-page path exploration and average engagement dwell
  buckets (plus internal click-tracking events from the XenForo add-on's
  `data-meanders-*` listener, Part 5 and Part 10, requiring no BigQuery raw
  export): when readers move from Page A to Page B inside the engagement window
  and stay engaged, A -> B is potentiated while B -> A is gently depressed
  unless bidirectional flow exists.
* **Sources:** Guo-qiang Bi and Mu-ming Poo, *Synaptic Modifications in
  Cultured Hippocampal Neurons: Dependence on Spike Timing, Synaptic Strength,
  and Postsynaptic Cell Type*, Journal of Neuroscience 18(24), 1998, pages
  10464 to 10472, DOI 10.1523/JNEUROSCI.18-24-10464.1998.
* **Clean-room note:** Uses the published asymmetric time-window potentiation
  versus depression curve, implemented independently in Java over ordered GA4
  session transition timestamps; returns `"not run"` during Day 1–60 cold start
  when fewer than `l23.stdp.min_transitions` transitions exist (zero `NaN`/0-div,
  Gap 260 / ADR-0097).
* **Settings:** `l23.stdp.tau_plus_sec` (default 180, limits 30 to 900),
  `l23.stdp.tau_minus_sec` (default 180, limits 30 to 900),
  `l23.stdp.min_transitions` (default 20, limits 5 to 200).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Preserves
  natural reading order from problem threads to solution guides.
* **Tests:** consistent A-then-B session transitions score A -> B strictly
  higher than B -> A.
* **Verified:** 2026-12-03.

### L23.3 Sliding-threshold metaplasticity (BCM)

* **Origin:** paper-inspired (Bienenstock, Cooper & Munro 1982).
* **What it does:** Maintains a sliding acceptance threshold per destination page
  based on its recent inbound link growth; destinations already gaining many
  links face a higher bar before earning more, while quiet deserving pages face
  a gentler bar.
* **Sources:** Elie L. Bienenstock, Leon N. Cooper, and Paul W. Munro, *Theory
  for the development of neuron selectivity: orientation specificity and
  binocular interaction in visual cortex*, Journal of Neuroscience 2(1), 1982,
  pages 32 to 48, DOI 10.1523/JNEUROSCI.02-01-00032.1982.
* **Clean-room note:** Uses the published sliding modification threshold idea,
  implemented independently in Java from rolling destination placement rates.
* **Settings:** `l23.bcm.history_days` (default 30, limits 7 to 90),
  `l23.bcm.threshold_exponent` (default 2.0, limits 1.2 to 3.0).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Prevents
  rich-get-richer feedback loops across consecutive linking runs.
* **Tests:** raising a target's recent link intake increases its sliding
  threshold and lowers marginal scores for redundant extra links.
* **Verified:** 2026-12-03.

### L23.4 Homeostatic synaptic scaling

* **Origin:** paper-inspired (Turrigiano 2008).
* **What it does:** Rescales each source page's outgoing link scores
  multiplicatively toward a healthy per-page target band so relative preference
  order among candidates stays intact while total link pressure per page stays
  calm and readable.
* **Sources:** Gina G. Turrigiano, *The Self-Tuning Neuron: Synaptic Scaling of
  Excitatory Synapses*, Cell 135(3), 2008, pages 422 to 435, DOI
  10.1016/j.cell.2008.10.008.
* **Clean-room note:** Uses the published multiplicative homeostatic scaling
  principle that preserves relative weights while stabilizing total drive,
  implemented independently in Java per source page.
* **Settings:** `l23.scaling.target_sum` (default 1.0, limits 0.5 to 2.0),
  `l23.scaling.damping` (default 0.30, limits 0.05 to 0.80).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Stabilizes
  score calibration across verbose guides and brief forum replies.
* **Tests:** multiplying all raw inputs on a page by 5 leaves candidate ranking
  order unchanged after homeostatic scaling.
* **Verified:** 2026-12-03.

### L23.5 Activity-dependent synaptic pruning guard

* **Origin:** paper-inspired (Chechik, Meilijson & Ruppin 1998).
* **What it does:** Evaluates whether an existing or candidate link carries
  meaningful reader engagement per slot cost, discounting weak low-signal
  candidates on crowded posts and flagging dead unclicked legacy links for
  optional owner review.
* **Sources:** Gal Chechik, Isaac Meilijson, and Eytan Ruppin, *Synaptic
  Pruning in Development: A Computational Account*, Neural Computation 10(7),
  1998, pages 1759 to 1777, DOI 10.1162/089976698300017124.
* **Clean-room note:** Uses the published selective pruning of low-efficacy
  connections under a capacity constraint, written independently in Java over
  click-per-impression histories.
* **Settings:** `l23.prune.min_signal_floor` (default 0.02, limits 0.005 to
  0.10), `l23.prune.min_age_days` (default 60, limits 30 to 180).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps the
  link graph lean by discouraging low-utility clutter.
* **Tests:** a candidate mimicking a zero-click link class scores lower than a
  candidate with positive historical click efficiency.
* **Verified:** 2026-12-03.

### L23.6 Lateral inhibition between close rivals

* **Origin:** paper-inspired (Hartline, Wagner & Ratliff 1956).
* **What it does:** Applies mutual inhibitory suppression among candidate
  destinations that target nearly identical subtopics within the same source
  post, sharpening contrast so the strongest single destination wins cleanly
  instead of placing two redundant links side by side.
* **Sources:** H. K. Hartline, H. G. Wagner, and F. Ratliff, *Inhibition in the
  Eye of Limulus*, Journal of General Physiology 39(5), 1956, pages 651 to 673,
  DOI 10.1085/jgp.39.5.651.
* **Clean-room note:** Uses the published lateral-inhibition contrast
  enhancement principle, written independently in Java over pairwise candidate
  cosine similarities inside one source post.
* **Settings:** `l23.lateral.inhibition_strength` (default 0.35, limits 0.10 to
  0.70), `l23.lateral.similarity_cutoff` (default 0.80, limits 0.60 to 0.95).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Sharpens
  winner selection when two sibling threads cover the same detail.
* **Tests:** given two nearly identical destinations on one post, lateral
  inhibition widens the score gap in favor of the higher-quality winner.
* **Verified:** 2026-12-03.

### L23.7 Murray-law vascular branching proportion

* **Origin:** paper-inspired (Murray 1926).
* **What it does:** Checks whether the link capacity flowing out of a pillar
  hub into its child subtopic hubs obeys cubic branching balance relative to
  daughter demand, boosting under-supplied daughter branches and restraining
  over-fed branches.
* **Sources:** Cecil D. Murray, *The Physiological Principle of Minimum Work.
  I. The Vascular System and the Cost of Blood Volume*, PNAS 12(3), 1926, pages
  207 to 214, DOI 10.1073/pnas.12.3.207.
* **Clean-room note:** Uses the published minimum-work branching ratio law
  (parent capacity proportional to summed cubed daughter radii), adapted
  independently in Java to hub-to-subhub link flow budgets.
* **Settings:** `l23.murray.branch_exponent` (default 3.0, limits 2.0 to 3.5),
  `l23.murray.imbalance_tolerance` (default 0.15, limits 0.05 to 0.40).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Balances
  link distribution from major hubs down to medium and leaf pages.
* **Tests:** an under-supplied subhub branch scores higher than a sibling
  branch already exceeding its Murray-law share.
* **Verified:** 2026-12-03.

### L23.8 Allometric fractal subtopic scaling

* **Origin:** paper-inspired (West, Brown & Enquist 1997).
* **What it does:** Scales target inbound link expectations sub-linearly with
  topic cluster size (power-law exponent below 1), preventing giant forum
  categories from starving compact niche categories of link attention.
* **Sources:** Geoffrey B. West, James H. Brown, and Brian J. Enquist, *A
  General Model for the Origin of Allometric Scaling Laws in Biology*, Science
  276(5309), 1997, pages 122 to 126, DOI 10.1126/science.276.5309.122.
* **Clean-room note:** Uses the published sub-linear space-filling supply
  scaling concept, implemented independently in Java over cluster thread counts
  and aggregate inbound link totals.
* **Settings:** `l23.allometric.scaling_beta` (default 0.75, limits 0.55 to
  0.90), `l23.allometric.min_cluster_pages` (default 5, limits 3 to 20).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Gives small
  high-value sections proportional link supply alongside large sections.
* **Tests:** a small cluster below its allometric target receives a higher
  supply score than a huge cluster already above its sub-linear curve.
* **Verified:** 2026-12-03.

### L23.9 Reaction-diffusion hub spacing

* **Origin:** paper-inspired (Turing 1952).
* **What it does:** Applies local activation and medium-range inhibition across
  the semantic topic manifold so designated link hubs stay evenly spaced across
  subtopics instead of piling up two competing hubs right next to each other.
* **Sources:** Alan M. Turing, *The Chemical Basis of Morphogenesis*,
  Philosophical Transactions of the Royal Society B 237(641), 1952, pages 37 to
  72, DOI 10.1098/rstb.1952.0012.
* **Clean-room note:** Uses the published activator-inhibitor pattern spacing
  idea, written independently in Java over graph-Laplacian neighborhoods of
  candidate hub pages during `Heavy-JVM`.
* **Settings:** `l23.turing.activator_radius` (default 1, limits 1 to 2),
  `l23.turing.inhibitor_radius` (default 3, limits 2 to 5).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Produces
  cleanly separated topic hubs without cannibalizing neighbors.
* **Tests:** two candidate hubs 1 hop apart experience mutual inhibition, while
  a hub 3 hops away in an unserved pocket scores high.
* **Verified:** 2026-12-03.

### L23.10 Small-world wiring-efficiency index

* **Origin:** paper-inspired (Watts & Strogatz 1998).
* **What it does:** Scores each candidate link by its joint gain in local
  clustering cohesion and global average shortest-path reduction, rewarding
  high-value shortcuts that keep the entire forum navigable in few clicks while
  keeping topic neighborhoods tight.
* **Sources:** Duncan J. Watts and Steven H. Strogatz, *Collective dynamics of
  small-world networks*, Nature 393, 1998, pages 440 to 442, DOI
  10.1038/30918.
* **Clean-room note:** Uses the published small-world clustering-to-path-length
  ratio concept, evaluated independently in Java over sampled shortest paths
  and local triangle counts in JGraphT.
* **Settings:** `l23.smallworld.sample_pairs` (default 500, limits 100 to
  2000), `l23.smallworld.shortcut_weight` (default 0.50, limits 0.20 to 0.80).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Preserves
  both tight topic groups and short cross-site navigation paths.
* **Tests:** adding a bridge between two high-clustering clusters improves the
  small-world index more than adding a random redundant intra-clique link.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l23.<number>` (for example
  `methods.l23.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, connectome efficiency gauges, cache hit
  ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
