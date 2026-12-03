# Method catalog

This directory holds the records for all **700 methods across 70 families**
(200 content methods in `C1`–`C20`, 300 internal-linking methods in `L1`–`L30`,
and 200 meta-algorithms in `M1`–`M20`; ADR-0091). It follows
[Appendix A](../spec/appendix-a-patent-research.md),
[ADR-0014](../adr/0014-patent-research-process.md),
[ADR-0017](../adr/0017-method-catalog-approval-and-balance.md), and
[ADR-0091](../adr/0091-700-method-catalog-bounded-weights-and-two-speed-execution.md).

One file holds one family of 10 methods. The files are specifications, not
code.

## Rules

* **Clean room.** A record describes the published idea in the author's own
  words. It never copies claims, formulas, code or wording. The record says
  how the Meanders method differs and what was designed independently.
* **Labels.** A method is "inspired by" its source. Never write that a search
  engine uses a patent or a paper, and never call a method a ranking factor.
* **Origins.** Each method is patent-inspired, paper-inspired, or
  owner-designed. A method that an agent proposed without a source is marked
  "proposed" and needed the owner's approval before it counted (settled for C1.10, C6.10, L14.10, L18.10, L19.10, L20.10 and M2.10 by ADR-0029).
* **Sources.** Patents are read from the patent office or Google Patents page
  itself, including the claims. Papers are read from the publisher or the
  hosting institute. A secondary article is never a source.
* **Status is a label, not advice.** A patent's status is what the source page
  showed on the recorded date. It is not a legal opinion (Appendix A).
* **Never off, never zero.** Every scoring method has a starting weight, a
  floor, a ceiling and a share cap, each with a reason (ADR-0017). A method
  that is a rule, a check or a pure measurement has no weight. A rule that also feeds a soft score
  has a weight for the score only, and the rule itself stays fixed. Starting
  values are proposals until outcome data exists, and the autotuner moves them
  only inside the band.
* **Privacy.** No record names the owner's sites or identifying details
  (ADR-0019). Examples use neutral topics.

## Record fields

Each method record has these fields:

| Field | Meaning |
|---|---|
| ID and name | `C1.8` style identifier and a plain name |
| Origin | Patent-inspired, paper-inspired, owner-designed, or proposed |
| What it does | Plain-language description of inputs, steps and outputs |
| Sources | For patents: number, title, assignee, filing and grant dates, status on the recorded date, and what the claims cover in the author's words. For papers: title, authors, venue, year, link. For owner-designed methods: the file it ports |
| Clean-room note | The published idea, how this method differs, what was designed independently |
| Settings | Setting names with defaults and limits |
| Weight | Starting weight, floor, ceiling and share cap with reasons, or "none (rule)" |
| Tests | What proves the method works |
| Feature flag and telemetry | Stated once per family file, because they are the same for every method in it |
| Verified | Date of the source check |

Feature flags apply only while a method is not built (ADR-0017).

## Status

The owner approved the initial 45 families on 2026-12-02 (ADR-0029, ADR-0073)
and the 700-method / 70-family Release 1 expansion (`L21`–`L30`, `M6`–`M20`,
and bounded `M2`–`M4` weight tables) on 2026-12-03 (ADR-0091, ADR-0092,
ADR-0096). Records that say "proposed" in the initial 45 families are approved
from 2026-12-02.

| Family | File | Status |
|---|---|---|
| C1 Information gain and novelty | [C1-information-gain.md](C1-information-gain.md) | Approved (ADR-0073): 7 design records and 2 researched methods. A tenth method (C1.10) was proposed by an agent and approved in ADR-0029 |
| C2 Claim and fact extraction | [C2-claim-extraction.md](C2-claim-extraction.md) | Approved (ADR-0073): 10 researched methods (patent- and paper-inspired, clean-room) |
| C3 Entity extraction and coverage | [C3-entity-extraction.md](C3-entity-extraction.md) | Approved (ADR-0073): 9 researched methods and 1 ported method (C3.8) |
| C4 Topic modeling and clustering | [C4-topic-modeling.md](C4-topic-modeling.md) | Approved (ADR-0073): 10 researched methods (paper-inspired, clean-room) |
| C5 Query intent classification | [C5-query-intent.md](C5-query-intent.md) | Approved (ADR-0073): 9 researched methods and 1 ported rule (C5.9) |
| C6 Cannibalization and duplication | [C6-cannibalization.md](C6-cannibalization.md) | Approved (ADR-0073): 9 design records ported from the plugin. A tenth method (C6.10) was proposed by an agent and approved in ADR-0029 |
| C7 Near-duplicate and similarity | [C7-near-duplicate-similarity.md](C7-near-duplicate-similarity.md) | Approved (ADR-0073): 10 researched methods (patent- and paper-inspired, clean-room) |
| C8 Content quality scoring | [C8-content-quality.md](C8-content-quality.md) | Approved (ADR-0073): 5 design records ported from the plugin and 5 researched methods (C8.6 to C8.10) |
| C9 Rule checking and readability | [C9-rule-checking.md](C9-rule-checking.md) | Approved (ADR-0073): 10 design records ported from the plugin |
| C10 Natural keyword handling | [C10-natural-keywords.md](C10-natural-keywords.md) | Approved (ADR-0073): 9 design records ported from the plugin and 1 researched method (C10.10) |
| C11 Answer format and snippet fit | [C11-answer-format.md](C11-answer-format.md) | Approved (ADR-0073): 6 design records ported from the plugin and 4 researched methods (C11.7 to C11.10) |
| C12 Freshness and decay | [C12-freshness-and-decay.md](C12-freshness-and-decay.md) | Approved (ADR-0073): 3 design records ported from the plugin and 7 researched methods (C12.4 to C12.10) |
| C13 Opportunity discovery | [C13-opportunity-discovery.md](C13-opportunity-discovery.md) | Approved (ADR-0073): 8 design records ported from the plugin and 2 researched methods (C13.9 and C13.10) |
| C14 Query and page matching | [C14-query-and-page-matching.md](C14-query-and-page-matching.md) | Approved (ADR-0073): 3 design records ported from the plugin and 7 researched methods (C14.4 to C14.10) |
| C15 Question and answer detection | [C15-question-and-answer.md](C15-question-and-answer.md) | Approved (ADR-0073): 10 researched methods (paper-inspired, clean-room) |
| C16 Language and locale handling | [C16-language-and-locale.md](C16-language-and-locale.md) | Approved (ADR-0073): 8 researched methods and 2 ported rules (C16.4, C16.9) |
| C17 Content safety and policy | [C17-content-safety.md](C17-content-safety.md) | Approved (ADR-0073): 7 design records ported from the plugin and 3 researched methods (C17.8 to C17.10) |
| C18 Outcome measurement and attribution | [C18-outcome-measurement.md](C18-outcome-measurement.md) | Approved (ADR-0073): 8 researched measurement methods and 2 design records (no weights; each is a measurement) |
| C19 Topic planning and rotation | [C19-topic-planning.md](C19-topic-planning.md) | Approved (ADR-0073): 10 design records ported from the plugin |
| C20 Structure and segmentation | [C20-structure-and-segmentation.md](C20-structure-and-segmentation.md) | Approved (ADR-0073): 10 researched methods (paper-inspired, clean-room) |
| L1 Candidate retrieval | [L1-candidate-retrieval.md](L1-candidate-retrieval.md) | Approved (ADR-0073): 10 researched methods (patent- and paper-inspired, clean-room) |
| L2 Entity-based linking | [L2-entity-based-linking.md](L2-entity-based-linking.md) | Approved (ADR-0073): 10 researched methods (paper-inspired, clean-room) |
| L3 Link-graph neighbors | [L3-link-graph-neighbors.md](L3-link-graph-neighbors.md) | Approved (ADR-0073): 10 researched methods (paper-inspired, clean-room) |
| L4 Co-visitation relatedness | [L4-covisitation.md](L4-covisitation.md) | Approved (ADR-0073): 10 researched methods (paper-inspired, clean-room) |
| L5 Destination need | [L5-destination-need.md](L5-destination-need.md) | Approved (ADR-0073): 10 researched methods (paper-inspired, clean-room) |
| L6 Source suitability | [L6-source-suitability.md](L6-source-suitability.md) | Approved (ADR-0073): 10 researched methods (paper-inspired, clean-room) |
| L7 Sentence selection | [L7-sentence-selection.md](L7-sentence-selection.md) | Approved (ADR-0073): 9 researched methods and 1 ported rule (L7.10) |
| L8 Anchor selection | [L8-anchor-selection.md](L8-anchor-selection.md) | Approved (ADR-0073): 8 researched methods, 1 bridge (L8.7), and 1 ported rule (L8.10) |
| L9 Anchor diversity | [L9-anchor-diversity.md](L9-anchor-diversity.md) | Approved (ADR-0073): 4 design records ported from the plugin and 6 researched methods (L9.5 to L9.10) |
| L10 Placement safety | [L10-placement-safety.md](L10-placement-safety.md) | Approved (ADR-0073): 10 safety rules (6 owner-designed, 4 paper-inspired) |
| L11 Pacing and limits | [L11-pacing-and-limits.md](L11-pacing-and-limits.md) | Approved (ADR-0073): 3 design records ported from the plugin and 7 researched methods (L11.4 to L11.10) |
| L17 Link health and decay | [L17-link-health.md](L17-link-health.md) | Approved (ADR-0073): 5 design records ported from the plugin and brief and 5 researched methods (L17.6 to L17.10) |
| L12 Relevance reranking | [L12-relevance-reranking.md](L12-relevance-reranking.md) | Approved (ADR-0073): 9 researched methods and 1 design record |
| L13 Learning to rank | [L13-learning-to-rank.md](L13-learning-to-rank.md) | Approved (ADR-0073): 9 researched methods and 1 design record |
| L14 Diversity and coverage | [L14-diversity-and-coverage.md](L14-diversity-and-coverage.md) | Approved (ADR-0073): 9 researched methods and 1 rule (L14.10), approved in ADR-0029 |
| L15 Cannibalization-safe linking | [L15-cannibalization-safe-linking.md](L15-cannibalization-safe-linking.md) | Approved (ADR-0073): 9 researched methods and 1 owner-designed rule (L15.10) |
| L16 Hub and cluster structure | [L16-hub-and-cluster-structure.md](L16-hub-and-cluster-structure.md) | Approved (ADR-0073): 9 researched methods and 1 owner-designed rule (L16.10) |
| L18 Feedback learning | [L18-feedback-learning.md](L18-feedback-learning.md) | Approved (ADR-0073): 9 researched methods and 1 rule (L18.10), approved in ADR-0029 |
| L19 Exploration and cold start | [L19-exploration-and-cold-start.md](L19-exploration-and-cold-start.md) | Approved (ADR-0073): 9 researched methods and 1 rule (L19.10), approved in ADR-0029 |
| L20 Explanation | [L20-explanation.md](L20-explanation.md) | Approved (ADR-0073): 9 researched methods and 1 rule (L20.10), approved in ADR-0029 |
| L21 Foraging and pheromone trails (Biology) | [L21-foraging-and-pheromone-trails.md](L21-foraging-and-pheromone-trails.md) | Approved (ADR-0091): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| L22 Ecology and homeostasis (Biology) | [L22-ecology-and-homeostasis.md](L22-ecology-and-homeostasis.md) | Approved (ADR-0091): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| L23 Neuro-vascular morphogenesis (Biology) | [L23-neuro-vascular-morphogenesis.md](L23-neuro-vascular-morphogenesis.md) | Approved (ADR-0091): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| L24 Diffusion and thermodynamics (Physics) | [L24-diffusion-and-thermodynamics.md](L24-diffusion-and-thermodynamics.md) | Approved (ADR-0091): 10 researched methods (9 paper-inspired, 1 patent-inspired, clean-room, bounded weights) |
| L25 Fields, gravity and mechanics (Physics) | [L25-fields-gravity-and-mechanics.md](L25-fields-gravity-and-mechanics.md) | Approved (ADR-0091): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| L26 Waves, optics and percolation (Physics) | [L26-waves-optics-and-percolation.md](L26-waves-optics-and-percolation.md) | Approved (ADR-0091): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| L27 Precedent and citation authority (Law) | [L27-precedent-and-citation-authority.md](L27-precedent-and-citation-authority.md) | Approved (ADR-0091): 10 researched methods (8 paper-inspired, 2 patent-inspired, clean-room, bounded weights) |
| L28 Evidence, burden and statutory structure (Law) | [L28-evidence-burden-and-statutory-structure.md](L28-evidence-burden-and-statutory-structure.md) | Approved (ADR-0091): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| L29 Cooperative and auction allocation (Game Theory) | [L29-cooperative-and-auction-allocation.md](L29-cooperative-and-auction-allocation.md) | Approved (ADR-0091): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| L30 Equilibrium and evolutionary dynamics (Game Theory) | [L30-equilibrium-and-evolutionary-dynamics.md](L30-equilibrium-and-evolutionary-dynamics.md) | Approved (ADR-0091): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M1 Guardrails | [M1-guardrails.md](M1-guardrails.md) | Approved (ADR-0073, ADR-0091): 9 design records and 1 researched method (M1.5); un-overridable hard veto layer |
| M2 Evidence | [M2-evidence.md](M2-evidence.md) | Approved (ADR-0073, ADR-0091): 9 weighted researched methods (M2.1-M2.9) and 1 hard rule (M2.10) |
| M3 Search | [M3-search.md](M3-search.md) | Approved (ADR-0073, ADR-0091): 9 weighted methods (M3.1-M3.6, M3.8-M3.10) and 1 hard rule (M3.7) |
| M4 Allocation | [M4-allocation.md](M4-allocation.md) | Approved (ADR-0073, ADR-0091): 6 weighted methods (M4.1, M4.2, M4.4, M4.5, M4.8, M4.9) and 4 hard rules (M4.3, M4.6, M4.7, M4.10) |
| M5 Governance | [M5-governance.md](M5-governance.md) | Approved (ADR-0073, ADR-0091): 10 design records; un-overridable timing and audit rule layer |
| M6 Bayesian inference | [M6-bayesian-inference.md](M6-bayesian-inference.md) | Approved (ADR-0091, M2 Evidence): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M7 Sequential and bandit tuning | [M7-sequential-and-bandit-tuning.md](M7-sequential-and-bandit-tuning.md) | Approved (ADR-0091, M4 Allocation): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M8 Causal and counterfactual checks | [M8-causal-and-counterfactual-checks.md](M8-causal-and-counterfactual-checks.md) | Approved (ADR-0091, M2 Evidence): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M9 Conformal calibration | [M9-conformal-calibration.md](M9-conformal-calibration.md) | Approved (ADR-0091, M2 Evidence): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M10 Robust and nonparametric stats | [M10-robust-and-nonparametric-stats.md](M10-robust-and-nonparametric-stats.md) | Approved (ADR-0091, M2 Evidence): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M11 Information theory and optimal transport | [M11-information-theory-and-optimal-transport.md](M11-information-theory-and-optimal-transport.md) | Approved (ADR-0091, M3 Search): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M12 Time-series and state-space control | [M12-time-series-and-state-space-control.md](M12-time-series-and-state-space-control.md) | Approved (ADR-0091, M2 Evidence): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M13 Changepoint and anomaly detection | [M13-changepoint-and-anomaly-detection.md](M13-changepoint-and-anomaly-detection.md) | Approved (ADR-0091, M2 Evidence): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M14 Survival and decay analysis | [M14-survival-and-decay-analysis.md](M14-survival-and-decay-analysis.md) | Approved (ADR-0091, M2 Evidence): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M15 Extreme-value and tail-risk bounds | [M15-extreme-value-and-tail-risk-bounds.md](M15-extreme-value-and-tail-risk-bounds.md) | Approved (ADR-0091, M2 Evidence): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M16 Convex and constrained solvers | [M16-convex-and-constrained-solvers.md](M16-convex-and-constrained-solvers.md) | Approved (ADR-0091, M3 Search): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M17 Multi-objective Pareto balancing | [M17-multi-objective-pareto-balancing.md](M17-multi-objective-pareto-balancing.md) | Approved (ADR-0091, M3 Search): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M18 Stochastic control and optimal stopping | [M18-stochastic-control-and-optimal-stopping.md](M18-stochastic-control-and-optimal-stopping.md) | Approved (ADR-0091, M4 Allocation): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M19 Spectral and matrix methods | [M19-spectral-and-matrix-methods.md](M19-spectral-and-matrix-methods.md) | Approved (ADR-0091, M3 Search): 10 researched methods (paper-inspired, clean-room, bounded weights) |
| M20 Meta-learning and ensemble stacking | [M20-meta-learning-and-ensemble-stacking.md](M20-meta-learning-and-ensemble-stacking.md) | Approved (ADR-0091, M3 Search): 10 researched methods (paper-inspired, clean-room, bounded weights) |

All **70 family files (700 methods: 200 C + 300 L + 200 M)** now exist and are
approved for Release 1 (ADR-0029, ADR-0073, ADR-0091). The 49 method slots in
the partly ported initial families (C1, C6, C8, C10, C11, C12, C13, C14, C17,
L9, L11 and L17) were researched in Appendix A step 6; two of them (C1.10 and
C6.10) were agent proposals with a source and are approved (ADR-0029). The
optional sibling-link mesh that L10 assigns to L16 is a setting of L16.10
(ADR-0035). Existing families `C6`, `C14`, `C19`, `C20`, `L3`, `L8`, `L9`, and
`L16` also carry the ADR-0092 and ADR-0096 hardening updates.
