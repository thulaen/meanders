# Appendix A: patent research and the method catalog

Status: Approved by the owner on 2026-12-03 (initial 45 families: ADR-0017, ADR-0029; 700-method expansion to 70 families: ADR-0091; 10th core review: ADR-0095)
Part: Appendix A of the Meanders specification
Related: [ADR-0014](../adr/0014-patent-research-process.md),
[handoff brief](../handoff-brief.md),
[ADR-0005](../adr/0005-no-dataforseo-in-meanders.md),
[ADR-0017](../adr/0017-method-catalog-approval-and-balance.md),
[ADR-0018](../adr/0018-search-model-module.md)

## Context

The brief originally fixed 200 content methods (`C1`–`C20`), 200
internal-linking methods (`L1`–`L20`), and 50 meta-algorithms (`M1`–`M5`, 45
families / 450 methods). In ADR-0091, the owner expanded the Release 1 catalog
to **700 methods across 70 families**: 200 content methods (`C1`–`C20`), 300
internal-linking methods (`L1`–`L30`, adding 100 cross-pollination biology,
physics, law, and game-theory methods), and 200 meta-algorithms (`M1`–`M20`,
adding 150 mathematical and statistical meta-algorithms, with bounded weights on
weighted `M2`–`M4` methods and `M6`–`M20`, keeping `M1` and `M5` as hard
vetoes). Every method is "patent-inspired and clean-room". Under ADR-0014, the
owner approves the family names and scope before researching each method from
primary sources. The first 45 families (450 methods) are already approved in
`docs/methods/` (ADR-0017, ADR-0029); the 25 new ADR-0091 families
(`L21`–`L30`, `M6`–`M20`) and bounded `M2`–`M4` weight-table updates land in
`docs/methods/` immediately after `Owner-Approval: ADR-0095` expands `FAM_RE`
to 70 families.

This document records that family map, which the owner approved (initial 45
families: ADR-0017 and ADR-0029; 700-method expansion to 70 families: ADR-0091;
10th core review: ADR-0095). It doesn't name any patent, and it doesn't
describe any individual method. It fixes the groupings and the process that the
research follows. All four ADRs in the Status line are needed: ADR-0017
approved the initial family list and layers, ADR-0029 approved the initial
method records, ADR-0091 expanded the catalog to 700 methods / 70 families, and
ADR-0095 added the tenth core review for subsequent commits.

Three facts shape the proposal:

* Meanders uses only first-party data (Search Console, GA4, the XenForo API)
  and its own indexes. It doesn't use DataForSEO (ADR-0005), so no family
  depends on search volume, keyword difficulty or live results pages.
* The plugin's existing logic (information gain audit, rule checker, natural
  keyword rules, ranking craft and the autopilot rules) must be ported. The
  brief asks Meanders to reproduce the same logic exactly. ADR-0005 limits
  it to the plugin's Search Console fallback mode, so this document says
  "ported", and part 9 lists where the port departs from the plugin. Those
  methods come from the owner's own design, not from patents.
* The plugin builds the information gain "already seen" set from live search
  results, which Meanders doesn't have. In Meanders the seen set comes from
  the site's own pages (the linked page, the ledger, and pages in the same
  topic group over the last 90 days), Search Console queries and pages, and
  external pages that Claude fetches and submits with a draft through the MCP
  tools. Steps that need a live results page, such as People Also Ask, are
  adapted or dropped, and part 9 records each change.

## Goals and non-goals

### Goals

* Give the owner a complete, reviewable map of the catalog before any
  research effort is spent.
* Make each family small and coherent enough to research and test as a unit
  (10 methods each).
* Make sure every NLP technique, ledger rule and linking rule in the brief
  has one primary home in a family or meta-algorithm layer.
* Fix the research process so that every method has a source record (a
  verified source, or a design record for an owner-designed method) and a
  clean-room note.

### Non-goals

* Naming patents, numbers or claims. That happens only after approval, from
  primary sources.
* Defining method interfaces and settings. Part 7 does that.
* Legal advice. The catalog records what a method is inspired by and what we
  wrote ourselves. It is not a freedom-to-operate opinion.

## Design

### Origin of a method

The brief says every method is patent-inspired. Some methods are not. The
plugin's rules were designed by the owner and ported. Other
methods come from published papers rather than patents, which ground rule 6
of the brief (`docs/handoff-brief.md`) also covers ("patents or papers"). The
rule numbers here are the brief's, and AGENTS.md numbers its rules differently
(its clean-room rule is under "More rules from the brief"). So each method has one of three origins:

| Origin | Meaning | Research needed |
|---|---|---|
| Patent-inspired | Written from the published idea of a verified patent. | Full patent record. |
| Paper-inspired | Written from a published paper or standard. | Full source record. |
| Owner-designed | Designed by the owner, such as the ported plugin rules. | Design record only. |

The owner approved the three origins in ADR-0017. Without them, the plugin ports
would have to pretend to be patent-inspired.

### Content method families (20)

Content methods score, check or choose what to write about and how a draft
measures up. Meanders never writes articles, so content methods work on the
forum's existing pages, on Search Console data, and on drafts that Claude
submits for checking through MCP tools.

| # | Family | Scope |
|---|---|---|
| C1 | Information gain and novelty | How much a page or draft adds beyond what readers have already seen. Includes the ported information gain audit. |
| C2 | Claim and fact extraction | Pulling single statements out of text, and merging equal claims. |
| C3 | Entity extraction and coverage | Finding entities, linking them to a knowledge base, and measuring how well a page covers the entities of its topic. |
| C4 | Topic modeling and clustering | Grouping pages and queries into topics, labeling them, tracking drift, and extracting keyphrases. |
| C5 | Query intent classification | Classifying Search Console queries by intent and matching intent to page type. |
| C6 | Cannibalization detection | Finding pages that compete for the same query or entity set. Includes the ported duplication and cannibalization checks. |
| C7 | Near-duplicate and similarity | Exact, near and semantic duplicate detection across 60,000+ threads. |
| C8 | Content quality scoring | Scoring page quality from structure, completeness, depth and engagement, with calibrated scores. Also the variety score against recent articles (length, section count, opening style, title pattern), ported from ranking craft. |
| C9 | Rule checking and readability | Measuring drafts against the v3 rules (structure, length, links, punctuation, banned patterns, rhythm, reading level). Ported from the plugin. |
| C10 | Natural keyword handling | Cleaning raw queries, fitting them into natural sentences, and placement rules. Ported from the plugin. |
| C11 | Answer format and snippet fit | Matching a page's opening and structure to the answer format a query needs, using first-party data only. Also title (H1) fit and publishing notes (forum section and tags), ported from ranking craft. |
| C12 | Freshness and decay | Detecting outdated pages, time-sensitive claims and short-lived topics, and checking that date-sensitive facts carry their date or version. |
| C13 | Opportunity discovery | Finding what to write or support from Search Console and GA4: tier ladder candidates, gaps and expansions. Includes the thin-data skip (under 20 impressions), the spike skip (impressions mostly from the last 7 days) and the mixed-country rule. Ported autopilot logic. |
| C14 | Query and page matching | Matching queries to the pages that answer them, and finding queries with no good page. Includes canonical URL normalization (one identity per page), ported from the autopilot rules. |
| C15 | Question and answer detection | Finding questions, answer posts and unanswered threads in forum content. |
| C16 | Language and locale handling | English and the audience's main regional language identification, spelling by audience country, and cross-lingual matching. |
| C17 | Content safety and policy | Toxicity, adult content, personal data, and the plugin's exclusion rules, enforced through the policy engine. Includes the content safeguards: no copyrighted passages, confirmed meanings only for low-resource languages, and primary-source rules for money, health, law and safety topics. |
| C18 | Outcome measurement and attribution | Measuring what changed after an article or link (the measurement inputs for the meta-algorithms in layer M2). |
| C19 | Topic planning and rotation | Topic groups, rotation, support rounds, spacing and page states. Also the decision methods on the ledger: record states (planned, written, published, expired plan, not found), publication and index checks, group health, and handling of concurrent runs and lost plans. Part 9 specifies the ledger data and workflow, and C19 holds its methods. Also the indexing throttle (fewer articles when new ones stop getting indexed) and the postponement of graduate, retire and advance (page states, not methods) decisions during a core update (M1.4 supplies the update dates). Ported autopilot rules. |
| C20 | Structure and segmentation | Splitting long posts at topic shifts, chunking for embeddings, and extracting snippets. |

### Internal-linking method families (20 initial; expanding to 30 with L21–L30 per ADR-0091)

Linking methods find, rank, place and judge internal links on the forum. `L1`–`L20` are installed in `docs/methods/`; `L21`–`L30` (30 Biology: `L21`–`L23`, 30 Physics: `L24`–`L26`, 20 Law: `L27`–`L28`, 20 Game Theory: `L29`–`L30`; ADR-0091) land immediately after `Owner-Approval: ADR-0095` expands `FAM_RE` to 70 families.

| # | Family | Scope |
|---|---|---|
| L1 | Candidate retrieval | Dense, keyword and hybrid retrieval, binary first pass and rescoring, and query and term expansion. |
| L2 | Entity-based linking | Candidates from shared entities and knowledge-graph paths. |
| L3 | Link-graph neighbors | Candidates from the existing link graph, including co-citation and bibliographic coupling. |
| L4 | Co-visitation relatedness | Item-to-item relatedness from GA4 sessions. |
| L5 | Destination need | Which pages need links: orphans, thinly linked pages, pages ranking just below the top. |
| L6 | Source suitability | Which pages make good link sources: reach, topical authority, and graph position. |
| L7 | Sentence selection | Finding the best sentence in a source post for a link. |
| L8 | Anchor selection | Choosing anchor text from words already in that sentence. |
| L9 | Anchor diversity | Site-wide and per-destination anchor variety, including the ported close, partial and descriptive styles. |
| L10 | Placement safety | Where a link may go: never in quotes, code or signatures, never twice to one destination. Also link scope (only forum URLs are link targets) and the limit of one or two internal links per article, ported from the autopilot rules. |
| L11 | Pacing and limits | Link velocity, cooldowns and per-page limits. Ported from the autopilot rules. |
| L12 | Relevance reranking | Cross-encoder style reranking of candidates, including late-interaction rescoring of top candidates. |
| L13 | Learning to rank | Features and models for the final ranking. |
| L14 | Diversity and coverage | Maximal marginal relevance, topic spread and avoiding redundant links. |
| L15 | Cannibalization-safe linking | Never linking competing pages in ways that harm either. |
| L16 | Hub and cluster structure | Topic hubs, spokes and cluster-level link structure. |
| L17 | Link health and decay | Broken, moved, deleted or outdated link targets, and the reversible edit records. |
| L18 | Feedback learning | Learning from accept and reject decisions, with position-bias correction. |
| L19 | Exploration and cold start | Bandits, active learning and handling pages with no history. |
| L20 | Explanation | The "why this?" signals shown with each suggestion. |
| L21 | Foraging and pheromone trails (Biology, ADR-0091) | Ant-colony trail reinforcement, slime-mold transport efficiency, chemotaxis gradients, and swarm link-path optimization. |
| L22 | Ecology and homeostasis (Biology, ADR-0091) | Niche partitioning, carrying capacity, trophic flow balance, immune anomaly suppression, and link-ecosystem stability. |
| L23 | Neuro-vascular morphogenesis (Biology, ADR-0091) | Hebbian co-activation strengthening, synaptic pruning, vascular Murray-law branching, and adaptive pathway morphogenesis. |
| L24 | Diffusion and thermodynamics (Physics, ADR-0091) | Heat-kernel diffusion, Fokker-Planck flow, free-energy link-layout optimization, and entropy-regularized routing. |
| L25 | Fields, gravity and mechanics (Physics, ADR-0091) | Gravitational page attraction, electrostatic repulsion against clutter, spring-network equilibrium, and potential-field link scoring. |
| L26 | Waves, optics and percolation (Physics, ADR-0091) | Percolation connectivity thresholds, wave-interference redundancy avoidance, Fermat shortest-effort paths, and spectral resonance. |
| L27 | Precedent and citation authority (Law, ADR-0091) | Stare-decisis foundational precedent weighting, Shepardizing/overruling decay, doctrinal hierarchy, and landmark-thread authority. |
| L28 | Evidence, burden and statutory structure (Law, ADR-0091) | Corroboration thresholds, burden-of-proof claim linking, lex-specialis specific-over-general routing, and statutory cross-referencing. |
| L29 | Cooperative and auction allocation (Game Theory, ADR-0091) | Shapley value link attribution, VCG/second-price slot allocation, core-stable coalition routing, and fair-division link budgets. |
| L30 | Equilibrium and evolutionary dynamics (Game Theory, ADR-0091) | Nash/Wardrop traffic equilibrium, replicator dynamics over anchor-target pairs, mechanism-design anti-spam incentives, and evolutionary stability. |

### Meta-algorithm layers (50 initial in M1–M5; expanding to 200 with M6–M20 per ADR-0091)

Meta-algorithms tune and adjust the methods (`M1`–`M5` are installed in
`docs/methods/`; `M6`–`M20`, comprising 150 mathematical and statistical
meta-algorithms spanning Bayesian inference, bandits, causal checks, conformal
calibration, robust stats, information theory/optimal transport, state-space
control, changepoint/anomaly detection, survival/decay, extreme-value bounds,
convex solvers, Pareto balancing, stochastic control, spectral/matrix methods,
and meta-learning/stacking, plus bounded ADR-0017 weight tables for weighted
`M2`–`M4` methods land immediately after `Owner-Approval: ADR-0095` expands
`FAM_RE` to 70 families; `M1` guardrails and `M5` governance remain
un-overridable hard vetoes). To keep them from undoing each
other, they sit in five layers with a strict order of authority. Layers are
numbered, and a lower-numbered layer has more authority. M5 is the exception:
it has authority over timing only, not over decisions. Within a layer, each
meta-algorithm has a priority number, and every meta-algorithm outside M1 has
a cooldown (both settings with defaults and limits), so two cannot change
the same setting in the same cycle.

| Layer | Purpose | Authority |
|---|---|---|
| M1 Guardrails | Hard limits, safety and rollback. | Can veto or reverse any action from M2 to M5. |
| M2 Evidence | Decides whether data is good enough to act on. | Can block actions from M3 and M4 when evidence is too weak. |
| M3 Search | Proposes new settings and weights. | None over M4. M3 and M4 are peers, and they act on different things (settings versus traffic and placements). |
| M4 Allocation | Decides how much traffic and how many placements each option gets. | None over M3. |
| M5 Governance | Orders and times the others: priorities, cooldowns, conflicts and reporting. | Gates the timing and order of actions from M2 to M4. It can pause an action or report one (conflict records, balance reports), but it never changes the content or direction of a decision. M1 actions are exempt from M5 cooldowns and scheduling, so a rollback or the owner safety switch never waits. |

The five layers here are about authority between meta-algorithms. They are
not the four tuning layers in the brief's autotuner section (offline, online,
bandit allocation and guardrails), which describe how tuning works. M3 holds
the offline tuning, M2 and M4 hold the online measurement and allocation, and
M1 holds the guardrails.

| # | Meta-algorithm | Scope |
|---|---|---|
| M1.1 | Hard bounds | Minimum and maximum on every setting. For every method weight, a floor above zero and a ceiling around its researched default, and a cap on its share of the total (ADR-0017). |
| M1.2 | Step limit | Maximum change per cycle for each setting. |
| M1.3 | Rollback | Rolls back automatically when key measures drop, and on the owner's one-click rollback. |
| M1.4 | Update window flagging | Flags data inside core and spam update windows and excludes it from lift estimates and training. It never pauses placement or tuning (ADR-0020). Reads update dates from the Google Search Status incidents feed, with manual entry as a fallback (ADR-0018). |
| M1.5 | Spike filter | Ignores pages with spiking traffic. |
| M1.6 | Large-change notice | Records and announces large changes to the owner after they happen, with one-click rollback. It never blocks a change (ADR-0020). |
| M1.7 | Policy veto | Blocks any change that breaks a policy rule. |
| M1.8 | Resource guard | Blocks or delays jobs that would break `resources.cap_gb` (part 34). |
| M1.9 | Data freshness guard | Blocks or delays decisions that use data inside each source's lag window (`guard.fresh.gsc_lag_days`, part 9; `guard.fresh.ga4_lag_days`, part 5; both approved in ADR-0041 and ADR-0090). |
| M1.10 | Owner safety switch | Lets only the owner switch off a method, family or meta-algorithm, and only for safety. The tuner and agents can never switch anything off (ADR-0017). |
| M2.1 | Minimum sample size | Requires enough data before any change. |
| M2.2 | Significance testing | Requires statistical significance before promotion. |
| M2.3 | Effect size floor | Ignores differences too small to matter. |
| M2.4 | Difference in differences | Estimates lift against matched control pages, after the measurement window (4 to 8 weeks by default). |
| M2.5 | Bayesian time-series lift | Estimates lift against a modeled counterfactual, after the same window. |
| M2.6 | Seasonality adjustment | Removes seasonal and weekday effects. |
| M2.7 | Confound detection | Flags news spikes and external events. |
| M2.8 | Multiple-testing control | Controls false positives across many experiments. |
| M2.9 | Drift detection | Detects shifts in data and model behavior. |
| M2.10 | Label quality audit | Applies the ADR-0003 safeguards to agent-made labels: the labeler is a different model from the one graded, labels never train the model they grade, owner decisions outrank agent labels, and a sample goes to the owner. |
| M3.1 | Tree-structured Parzen search | Clean-room TPE over weights and settings, run weekly, with random search as the baseline to compare against. |
| M3.2 | Held-out evaluation | Splits held-out data and scores nDCG@10 and Precision@6 for every candidate. It reports the scores against the ADR-0003 floor and the champion. The 0.95 nDCG@10 target applies once the labeled set reaches its minimum size. M4.7 and the release gates decide pass or fail. |
| M3.3 | Successive halving | Stops weak trials early. |
| M3.4 | Warm start | Starts from the max search budget preset and past results. |
| M3.5 | Coordinate search | Changes one setting family at a time. |
| M3.6 | Multi-objective search | Balances clicks, impressions, engagement and accept rate. |
| M3.7 | Constraint-aware search | Searches only inside the bounds from M1. |
| M3.8 | Weight regularization | Pulls weights toward safe defaults. |
| M3.9 | Threshold calibration | Tunes score thresholds and calibration. |
| M3.10 | Feature selection | Adds and drops model features in the ranking and search models. It never switches a method off (ADR-0017). |
| M4.1 | Thompson sampling | Gives winning configurations more placements, while every configuration keeps a minimum share (ADR-0017). |
| M4.2 | Upper confidence allocation | A deterministic alternative to M4.1, with the same minimum share. |
| M4.3 | Page-level split assignment | Splits pages, not visitors, into test and control. |
| M4.4 | Stratified assignment | Balances groups by topic, traffic and age. |
| M4.5 | Interleaving | Compares rankers by mixing their results. |
| M4.6 | Shadow mode | Runs challengers without affecting results. |
| M4.7 | Champion and challenger | Promotes a challenger automatically after it passes the release gates and shadow mode. M1 can reverse the promotion (ADR-0020). |
| M4.8 | Budget pacing | Spreads placements over time. |
| M4.9 | Exploration decay | Reduces exploration as evidence grows. |
| M4.10 | Holdout reserve | Keeps a fixed share of pages untouched as a control for the lift estimates in M2. |
| M5.1 | Priority arbitration | Orders meta-algorithms by layer and priority. |
| M5.2 | Cooldown manager | Enforces cooldowns per setting and per meta-algorithm. |
| M5.3 | Conflict detector | Finds two changes that target the same setting. |
| M5.4 | Change scheduler | Schedules cycles (offline tuning weekly by default) and avoids busy hours. |
| M5.5 | Explanation writer | Produces "why this changed" for every tuned version. |
| M5.6 | Registry recorder | Writes every tuned version to the model registry. |
| M5.7 | Reproducibility recorder | Stores seeds, snapshots and settings versions. |
| M5.8 | Impact reporter | Reports effects on the owner's key measures. |
| M5.9 | Conflict handler | When evidence conflicts, keeps the current champion and settings, records the conflict and tells the owner. It never waits for an answer (ADR-0020). |
| M5.10 | Balance monitor | Reports every method weight against its floor, ceiling and share cap, and flags weights that sit at a limit for long. It never switches a method off. |

#### Extended mathematical and statistical meta-algorithm families (`M6`–`M20`, 150 methods, ADR-0091)

Each extended family (`M6`–`M20`, 10 bounded-weight methods per family) maps
explicitly into the `M1`–`M5` authority hierarchy above so `M1` guardrails can
always veto or reverse it, `M2` evidence gates downstream `M3`/`M4` proposals,
and `M5` governs timing, cooldowns, and audit:

| Family | Name | Authority layer | Scope |
|---|---|---|---|
| M6 | Bayesian inference | M2 Evidence | Hierarchical priors, conjugate/MCMC posteriors, empirical Bayes shrinkage, and posterior predictive checks for noisy forum metrics. |
| M7 | Sequential and bandit tuning | M4 Allocation | Contextual bandits, Thompson sampling, upper-confidence-bound tuning, and sequential arm allocation inside positive floor shares. |
| M8 | Causal and counterfactual checks | M2 Evidence | Propensity weighting, doubly robust estimators, synthetic controls, and placebo/sensitivity refutation tests for SEO lift claims. |
| M9 | Conformal calibration | M2 Evidence | Split/weighted conformal intervals, coverage-drift monitoring, distribution-free prediction sets, and uncertainty-aware thresholds. |
| M10 | Robust and nonparametric stats | M2 Evidence | Huber/Tukey M-estimators, permutation/bootstrap tests, rank-order correlation, and heavy-tail outlier resistance. |
| M11 | Information theory and optimal transport | M3 Search | Mutual information, KL/JS divergence, Wasserstein/Sinkhorn transport distances, and minimum-description-length regularization. |
| M12 | Time-series and state-space control | M2 Evidence | Kalman/state-space filters, structural seasonality decomposition, dynamic linear models, and lag-aware forecasting. |
| M13 | Changepoint and anomaly detection | M2 Evidence | CUSUM, Bayesian online changepoint detection, seasonal residual alarms, and structural-break isolation. |
| M14 | Survival and decay analysis | M2 Evidence | Kaplan-Meier/Cox hazard curves, evergreen vs. perishable half-life estimation, and censored-outcome link decay modeling. |
| M15 | Extreme-value and tail-risk bounds | M2 Evidence | Peaks-over-threshold GPD bounds, CVaR/expected-shortfall guards, and worst-case cluster drawdown risk estimation (feeds M1 vetoes). |
| M16 | Convex and constrained solvers | M3 Search | Projected gradient, Frank-Wolfe, ADMM, and interior-point solvers keeping weight vectors inside M1 simplex and share-cap bounds. |
| M17 | Multi-objective Pareto balancing | M3 Search | Hypervolume indicators, Chebyshev scalarization, Pareto-front archiving, and lexicographic trade-offs across clicks, engagement, and accept rate. |
| M18 | Stochastic control and optimal stopping | M4 Allocation | Optimal stopping rules for experiments, dynamic programming pacing, stochastic approximation, and budget-constrained exploration schedules. |
| M19 | Spectral and matrix methods | M3 Search | Low-rank SVD/NMF factorizations, spectral clustering diagnostics, covariance shrinkage, and eigenvalue stability checks on feature matrices. |
| M20 | Meta-learning and ensemble stacking | M3 Search | Super-learner stacking, online hedge/exponentially weighted aggregation, cross-family meta-features, and bounded transfer warm-starts. |

### Balance rules (ADR-0017)

* No method is ever switched off, set to zero or set too high. Only the owner
  can switch a method off, for safety (M1.10).
* Research gives every method a starting weight, a floor and a ceiling, each
  with its reason. The autotuner moves a weight only inside its band, and no
  method may exceed its share cap. Band and cap are settings with limits.
* Every configuration in allocation (M4) keeps a minimum share of placements.
* M5.10 reports weights that sit at a limit, so the owner can see imbalance.
* Feature flags hide only methods that aren't built yet.

### Measures and prerequisites for tuning

The tuning measures are one weighted set, with weights as settings (see the
brief's autotuner section and part 8):

* Search Console impressions, clicks and average position of linked and
  supported pages, before and after.
* GA4 engagement rate, engaged time, pages per session, and clicks on
  Meanders-placed links.
* Add-on accept rate, and rejections by reason code.

C18 measures them, M5.8 reports them, and M3.6 optimizes them. The
search-model module (part 21) learns which page features drive the measures
and publishes signal weights that the families and the autotuner consume.
Patent-derived features from the research join its feature store. L18 learns
from the accept and reject decisions and their reasons.

The tuner can only learn from recorded history, so the add-on must tag every
link it places (using clean `<a href>` URLs and render-time `data-meanders-*`
attributes per Gap 97 / #1, never `?meanders=` query parameters) and GA4 must
record clicks on it as a custom event from the first placed link in Release 1
(part 10, ADR-0091, ADR-0096).

### Where the NLP techniques land

Each of the 28 NLP techniques in the brief has one primary home. The numbers
follow the brief's list: 1 zero-shot entity recognition, 2 zero-shot relation
extraction, 3 entity linking, 4 coreference resolution, 5 keyphrase extraction,
6 topic modeling, 7 semantic segmentation, 8 late chunking, 9 claim and fact
extraction, 10 question and answer detection, 11 language identification, 12
binary-quantized first pass, 13 query and term expansion, 14 late-interaction
rescoring, 15 cross-lingual matching, 16 near-duplicate detection, 17 query
intent classification, 18 best-sentence selection, 19 anchor selection, 20
anchor diversity scoring, 21 extractive snippets, 22 toxicity and adult-content
classification, 23 personal-data detection, 24 text quality scoring, 25 score
calibration, 26 contrastive fine-tuning (replaced by ADR-0064 LoRA), 27 removed
(ADR-0076), 28 continual
learning. A technique
may list a supporting family after its primary one. The research and
implementation of a technique follow its primary family.

| NLP techniques | Primary home (supporting) |
|---|---|
| 1, 3, 4 (entities, linking, coreference) | C3 |
| 2 (relation extraction) | C3 (C2) |
| 5, 6 (keyphrases, topics) | C4 |
| 7, 8 (segmentation, late chunking) | C20 |
| 9 (claims and facts) | C2 |
| 10 (questions and answers) | C15 |
| 11, 15 (language, cross-lingual) | C16 |
| 12, 13 (quantized first pass, query and term expansion) | L1 |
| 14 (late-interaction rescoring) | L12 |
| 16 (near-duplicates) | C7 |
| 17 (query intent) | C5 |
| 18 (sentence selection) | L7 |
| 19 (anchor selection) | L8 |
| 20 (anchor diversity) | L9 |
| 21 (snippets) | C20 (C11) |
| 22, 23 (toxicity, personal data) | C17 |
| 24 (text quality) | C8 |
| 25 (calibration) | C8 (meta-algorithm M3.9 tunes thresholds) |
| 26 (contrastive fine-tuning / ADR-0064 LoRA; 27 removed by ADR-0076) | L13 (heavy window / GPU worker) |
| Two-tower retrieval and graph neural networks (ranking pipeline, not NLP techniques) | L13 (GPU worker) |
| 28 (continual learning) | L18 (M2.9 for drift) |

Other gaps from the brief land as follows. Gap 13 (meta-algorithm conflicts)
is the layer rules above. Gap 30 (plug-in format, versioning and live
loading) belongs to part 7. Gap 69 (feature flags) applies only to methods
that are not built yet (ADR-0017).

The ported plugin logic lands in these families:

| Plugin logic | Home |
|---|---|
| Information gain audit | C1 |
| Cannibalization and duplication checks | C6 |
| Variety, no template footprint | C8 |
| Rule checker | C9 |
| Natural keywords | C10 |
| Ranking craft: snippet and answer format, title, publishing notes | C11 |
| Ranking craft: short-lived topics | C12 |
| Tier ladder, gaps and expansions | C13 |
| Canonical URLs | C14 |
| Exclusions and content safeguards | C17 |
| Page states, rotation, spacing, the ledger, the indexing throttle and core-update postponement | C19 |
| Thin-data and spike skips, mixed-country rule | C13 |
| Link scope and the one-or-two-links limit | L10 |
| Trust signals (dates and versions) | C12 |
| Anchor rotation, and the anchor never matching the article's own target search | L9 |
| Not reusing gain angles or research links in a topic group within 90 days | C1 |
| Linked-page health check (loads, visible to logged-out visitors, not outdated) | L17 |
| Optional sibling link between published articles in one topic group | L16 |
| People Also Ask and live-results steps | Adapted or dropped (see the three facts in Context) |
| Forum search limits and the browser forum search | Not needed, because Meanders searches its own index |
| Link velocity and limits | L11 |
| Page deletion and moves | L17 |

### Boundaries between neighboring families

Some families sit close together. Each pair has one boundary, so a method
has one home.

| Pair | Boundary |
|---|---|
| C6 and C7 | C7 measures similarity between texts. C6 decides whether two pages compete, using C7 and query data. |
| C13 and C19 | C13 finds candidate pages and topics. C19 decides whether and when a candidate may be used (rotation, spacing, states). |
| C18 and M2 | C18 measures outcomes. M2 decides whether the measurement is strong enough to act on. |
| L19 and M4 | L19 holds the ranking-time exploration methods and active learning (choosing which items to label next). M4 allocates traffic and placements between configurations. |
| M1.6 and M5.9 | M1.6 announces large changes after they happen. M5.9 holds the current settings when evidence conflicts. Neither blocks on the owner. |
| M1.3 and M5.9 | M1 wins. M1.3 rolls back at once and is exempt from M5 timing. M5.9 then holds the rolled-back settings as the current champion, records the conflict and tells the owner. M5.9 never delays or reverses a rollback. |
| M1.10 and M5.10 | M1.10 is the owner's safety switch. M5.10 only reports on weight balance, and neither retires a method. |
| M3.7 and M1.1 | M1.1 defines the bounds. M3.7 keeps the search inside them. |
| M5.6 and M5.7 | M5.6 records the tuned version. M5.7 records what is needed to reproduce it. |

### Research process

After the owner approves the family list, research runs in reviewed family
commits with all mandatory core and required domain reviews (the initial 45
families used the 9 core reviews of `0.6.0` one family per commit per ADR-0017;
post-`FAM_RE` commits adding `L21`–`L30`, `M6`–`M20`, and bounded `M2`–`M4`
weight tables run all 10 core reviews including `maintainability` under `0.7.0`
per ADR-0095).

1. **Choose the family.** Follow the proposed order below.
2. **Define the 10 methods.** For each method, write what it computes and the
   problem it solves in plain words, before looking for sources.
3. **Find sources.** Search primary sources only: patent office pages
   (Google Patents, USPTO, EPO, WIPO) and, for paper-inspired methods,
   publisher or preprint pages. Secondary articles aren't sources.
4. **Verify each patent.** Record the title, number, assignee, filing and
   grant dates, status (pending, granted, expired, abandoned) and what its
   claims actually cover. Read the claims and abstract yourself. Never rely
   on a blog's description.
5. **Write the clean-room note.** Record the published idea in one or two
   sentences, how the Meanders method differs, and what was written
   independently. Don't copy claims, formulas, code or wording.
6. **Label the method.** Use "inspired by" and never "Google ranking
   factor". Never state that a search engine uses a patent.
7. **Review and commit.** All mandatory core reviews (9 core reviews on initial
   `0.6.0` commits; 10 core reviews adding `maintainability` on `0.7.0+` commits
   per ADR-0095) plus required domain reviews run. The documentation review also
   checks that no patent text was copied.

Each method record has these fields: identifier, family, name, origin,
plain-language description, sources (with number and status where
applicable), clean-room note, settings, starting weight, floor, ceiling and
share cap (each with its reason), feature flag name, tests, telemetry
and verification date.

### Proposed research order

Under ADR-0091 (amending ADR-0001), all three former phases consolidate into one
full Release 1 built across `B0`–`B5` (part 33), and all 700 methods (all 70
families) are researched and approved in Stage `B0` before Stage `B1` code
begins. The research order is:

1. The ported plugin members of these families: C1, C6, C8, C9, C10, C11,
   C12, C13, C14, C17, C19, L9, L10, L11, L17 (owner-designed design records;
   done in ADR-0029).
2. C7, C2, C3, L1, C20: foundations for search, duplicates and entities (done).
3. C4, C5, C15, C16 (done).
4. L2 to L8 and the remaining L10 methods (done).
5. C18, L12 to L16, L18 to L20 and the initial M1 to M5 layers (done).
6. Remaining researched methods of the step 1 families (done in ADR-0029).
7. Post-`FAM_RE` ADR-0091 expansion (immediately after `Owner-Approval:
   ADR-0095` expands `FAM_RE` to 70 families): `L21`–`L30` (100 cross-pollination
   linking methods), `M6`–`M20` (150 math/stats meta-algorithms), bounded
   ADR-0017 weight tables for weighted `M2`–`M4` methods, and ADR-0096 gap
   records on existing families.

## Alternatives considered

* **Research and catalog together without an approved family list.** Faster,
  but the families may need reshuffling later, which would waste research.
  The owner chose the family list first (ADR-0014).
* **Fewer, larger families.** The brief originally fixed 20 families of 10 per
  side (later expanded to 70 families of 10 in ADR-0091), and a smaller family
  is easier to review.
* **A flat list of 50 meta-algorithms.** Without layers, nothing prevents two
  of them from undoing each other. Layers with priorities and cooldowns
  address the brief's hierarchy requirement.
* **Using the plugin's existing structure as the families.** The plugin has
  five methods. Meanders needs far more coverage, so the plugin's methods
  become the owner-designed members of the families they fit.

## Cross-cutting concerns

* **Legal.** The catalog records inspiration and independent design, and
  every method uses clean-room implementation. The catalog
  doesn't claim freedom to operate, and the owner should get legal advice if
  that matters. Patent status is checked from primary sources on a recorded
  date and can change.
* **Security and privacy.** Method records contain no personal data.
* **Testing.** Every method gets unit tests, contract tests for its
  interface, and mutation tests for core logic. Part 15 sets the thresholds.
* **Observability.** Each method has telemetry and a feature flag (gap 69).
* **Rollout.** Methods stay off until their family passes its tests and the
  meta-algorithm layers are in place.

## Open questions

Open questions: none. Resolved by ADR-0017, ADR-0018 and ADR-0029. The
per-method starting weights, floors, ceilings and share caps were produced by
the research and sit in the family files of `docs/methods/`. ADR-0029 approved
them as proposals, and the autotuner moves them only inside the ADR-0017
bands. A Tier 2 weight table check (part 7) enforces them.

The decisions are:

| Question | Decision |
|---|---|
| Origin labels | Three origins: patent-inspired, paper-inspired, owner-designed. |
| Family list | Approved with the amendments in ADR-0017. |
| Layers | Approved. |
| Research order | Approved. |
| Batch size | One family per commit. |
| Legal note | Recorded. The catalog is not a legal opinion, and every method uses clean-room implementation. |
| Core update dates | Google Search Status incidents feed, with manual entry as a fallback. |
| Methods off, zero or too high | Never. Floors, ceilings, share caps and minimum allocation shares apply. |
