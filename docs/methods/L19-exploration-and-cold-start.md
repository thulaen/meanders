# Family L19: exploration and cold start

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family decides when to show the owner a candidate that the ranker is not
yet sure about, so the system keeps learning, and how to rank pages that have
no history. It covers the exploration and active-learning parts of step 5 of
the brief's pipeline ("exploration (contextual bandits), active learning").
It acts after L13 gives its order and L14 and L10/L11 apply their rules. It
does five kinds of thing: it adds a bounded bonus to a candidate's score
(L19.1 to L19.4), picks which candidates the owner is asked to label next
(L19.5, L19.6), re-blends content and history signals for pages with little
history (L19.7), reserves list slots per topic group (L19.8), and mixes an
explored list into the exploited one (L19.9). L19.10 bounds all of them. It never shows a candidate that a safety
rule (L10) or the competing-destination veto (L15.10) has rejected.

M4 allocates link placements between whole configurations (the brief's bandit
allocation with Thompson sampling; M4.5 compares whole rankers by interleaving).
L19 works on single candidates and single lists inside one configuration.
L19.9 mixes items inside one list for learning, while M4.5 compares two
rankers, so the two do not overlap.

Nine methods are paper-inspired and one (L19.10) is a guard, approved in ADR-0029, that
bounds all exploration. Every researched method is implemented
clean-room in Java from the published idea only.

## Weight balance (ADR-0017)

Here the weights are shares of the exploration effort. Each method turns its
share into its own kind of action: a bonus size (L19.1 to L19.4), a share of
the label batch (L19.5, L19.6), or a share of the explored slots (L19.7 to
L19.9). The shares are normalized inside each kind. L19.10 is a rule
(`Weight: none (rule)`). The nine scoring methods have proposed starting
weights that sum to 1.00, each with a floor above zero, a ceiling and a share
cap. No method can be set to zero or switched off by an agent or
meta-algorithm; only the owner can, for safety (M1.10). Starting weights are
proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L19.1 | Upper-confidence-bound exploration | Paper-inspired (Auer et al. 2002) | 0.13 | 0.04 | 0.22 | 0.26 |
| L19.2 | Thompson sampling | Paper-inspired (Chapelle & Li 2011) | 0.13 | 0.04 | 0.22 | 0.26 |
| L19.3 | Contextual linear upper confidence bound | Paper-inspired (Li et al. 2010) | 0.12 | 0.04 | 0.20 | 0.24 |
| L19.4 | Linear Thompson sampling | Paper-inspired (Agrawal & Goyal 2013) | 0.10 | 0.03 | 0.18 | 0.22 |
| L19.5 | Uncertainty sampling for labels | Paper-inspired (Lewis & Gale 1994) | 0.12 | 0.04 | 0.20 | 0.24 |
| L19.6 | Query by committee | Paper-inspired (Seung et al. 1992) | 0.10 | 0.03 | 0.18 | 0.22 |
| L19.7 | Cold-start blending of content and history | Paper-inspired (Schein et al. 2002) | 0.10 | 0.03 | 0.18 | 0.22 |
| L19.8 | Diverse-ranking bandits | Paper-inspired (Radlinski et al. 2008) | 0.10 | 0.03 | 0.18 | 0.22 |
| L19.9 | Exploration in online ranking | Paper-inspired (Hofmann et al. 2013) | 0.10 | 0.03 | 0.18 | 0.22 |
| L19.10 | Exploration budget and safety guard | Approved (ADR-0029; agent-proposed; rules follow ADR-0017 and L10) | none (rule) | — | — | — |

## Methods

### L19.1 Upper-confidence-bound exploration

* **Origin:** paper-inspired.
* **What it does:** Adds to each candidate a bonus that grows when the
  candidate has been shown few times, so rarely tried candidates get a fair
  chance. The bonus shrinks as evidence accumulates.
* **Sources:** Peter Auer, Nicolò Cesa-Bianchi and Paul Fischer,
  "Finite-time analysis of the multiarmed bandit problem", *Machine Learning*
  47(2-3), 2002, pages 235 to 256
  ([DOI](https://doi.org/10.1023/A:1013689704352)).
* **Clean-room note:** The published idea is an optimism bonus that falls with
  the number of trials. Meanders defines its own bonus scale, its own count of
  "trials" (owner decisions on the candidate's destination) and its own caps.
* **Settings:** `explore.ucb.scale` (default 0.5, limits 0.1 to 2.0),
  `explore.ucb.min_trials` (default 3, limits 1 to 20).
* **Weight:** start 0.13, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a candidate with fewer trials gets a larger bonus than an
  identical one with more; the bonus is near zero for a very large number of trials.
* **Verified:** 2026-12-02.

### L19.2 Thompson sampling

* **Origin:** paper-inspired.
* **What it does:** Keeps a belief about each candidate's acceptance rate and
  draws one random sample from it. Uncertain candidates sometimes draw high and
  so get shown, while well-known poor ones rarely do.
* **Sources:** Olivier Chapelle and Lihong Li, "An empirical evaluation of
  Thompson sampling", *Advances in Neural Information Processing Systems 24*
  (NIPS 2011), pages 2249 to 2257
  ([proceedings](https://papers.nips.cc/paper/4321-an-empirical-evaluation-of-thompson-sampling)).
* **Clean-room note:** The published idea is to sample from a posterior over
  the success rate. Meanders uses its own prior strength and its own seeded
  random generator so that runs can be replayed.
* **Settings:** `explore.ts.prior_strength` (default 2, limits 1 to 20),
  `explore.ts.seed_mode` (default "per run", values "per run" and "fixed").
* **Weight:** start 0.13, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** with a fixed seed the same draws appear twice; across many draws
  the better candidate is picked more often.
* **Verified:** 2026-12-02.

### L19.3 Contextual linear upper confidence bound

* **Origin:** paper-inspired.
* **What it does:** Predicts acceptance from the candidate's features and adds
  a confidence bonus based on how little data covers that kind of candidate.
  New candidates that look like known good ones are rewarded without being
  shown first.
* **Sources:** Lihong Li, Wei Chu, John Langford and Robert E. Schapire,
  "A contextual-bandit approach to personalized news article recommendation",
  *Proceedings of the 19th International Conference on World Wide Web (WWW
  2010)*, pages 661 to 670
  ([DOI](https://doi.org/10.1145/1772690.1772758)).
* **Clean-room note:** The published idea is a linear model with a
  confidence width. Meanders uses its own feature vector (the L13.10 contract)
  and its own regularization and update schedule, trained in Java.
* **Settings:** `explore.linucb.alpha` (default 0.4, limits 0.05 to 1.5),
  `explore.linucb.ridge` (default 1.0, limits 0.01 to 10).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** with no data the bonus is the same for every candidate; with data
  covering a region the bonus there is smaller than elsewhere.
* **Verified:** 2026-12-02.

### L19.4 Linear Thompson sampling

* **Origin:** paper-inspired.
* **What it does:** The sampling version of L19.3: it draws a model from a
  belief about the linear weights and scores candidates with that draw.
* **Sources:** Shipra Agrawal and Navin Goyal, "Thompson sampling for
  contextual bandits with linear payoffs", *Proceedings of the 30th
  International Conference on Machine Learning*, PMLR 28(3), 2013, pages 127
  to 135 ([proceedings](https://proceedings.mlr.press/v28/agrawal13.html)).
* **Clean-room note:** The published idea is sampling model weights from a
  Gaussian belief. Meanders uses its own variance scaling and shares the
  feature vector with L19.3.
* **Settings:** `explore.lints.variance_scale` (default 0.3, limits 0.05 to
  1.5).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** with a fixed seed the draw repeats; variance shrinks as data for
  a region grows.
* **Verified:** 2026-12-02.

### L19.5 Uncertainty sampling for labels

* **Origin:** paper-inspired.
* **What it does:** Chooses which candidates the owner is asked to label next
  by picking those where the ranker is least sure, so each label teaches the
  most.
* **Sources:** David D. Lewis and William A. Gale, "A sequential algorithm for
  training text classifiers", *Proceedings of SIGIR 1994*, pages 3 to 12
  ([DOI](https://doi.org/10.1007/978-1-4471-2099-5_1)). For the wider field see
  Burr Settles, *Active Learning Literature Survey*, University of
  Wisconsin-Madison Computer Sciences Technical Report 1648, 2009
  ([report](https://research.cs.wisc.edu/techreports/2009/TR1648.pdf)).
* **Clean-room note:** The published idea is to label the items nearest the
  decision boundary. Meanders defines its own uncertainty measure from the
  ranker's score margin and its own batch size.
* **Settings:** `explore.al.batch` (default 20, limits 5 to 100),
  `explore.al.margin_window` (default 0.1, limits 0.01 to 0.5).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** the chosen batch has smaller score margins than a random batch;
  no candidate is chosen twice in one batch.
* **Verified:** 2026-12-02.

### L19.6 Query by committee

* **Origin:** paper-inspired.
* **What it does:** Trains several rankers and asks the owner to label the
  candidates they disagree on most.
* **Sources:** H. S. Seung, M. Opper and H. Sompolinsky, "Query by
  committee", *Proceedings of the Fifth Annual Workshop on Computational
  Learning Theory (COLT 1992)*, pages 287 to 294
  ([DOI](https://doi.org/10.1145/130385.130417)).
* **Clean-room note:** The published idea is to pick items where committee
  members disagree. Meanders uses its own committee (the L13 tree and neural
  rankers) and its own disagreement measure.
* **Settings:** `explore.qbc.members` (default 3, limits 2 to 7).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** two identical members give zero disagreement; opposite members
  give the maximum.
* **Verified:** 2026-12-02.

### L19.7 Cold-start blending of content and history

* **Origin:** paper-inspired.
* **What it does:** For a page with no or little history, relies on content
  and link-graph signals (L1 to L3) and gradually shifts to history signals as decisions
  arrive.
* **Sources:** Andrew I. Schein, Alexandrin Popescul, Lyle H. Ungar and David
  M. Pennock, "Methods and metrics for cold-start recommendations",
  *Proceedings of SIGIR 2002*, pages 253 to 260
  ([DOI](https://doi.org/10.1145/564376.564421)).
* **Clean-room note:** The published idea is to combine content and
  collaborative evidence for items without ratings. Meanders uses its own
  blend curve based on the number of owner decisions and clicks on the page.
* **Settings:** `explore.cold.full_history_at` (default 30 decisions, limits 5
  to 500).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** a page with zero history uses content only; a page at the limit
  uses history signals only.
* **Verified:** 2026-12-02.

### L19.8 Diverse-ranking bandits

* **Origin:** paper-inspired.
* **What it does:** Learns from owner decisions which different kinds of
  suggestion cover different needs, and keeps one slot per kind exploring.
  It prevents all exploration from landing on one kind.
* **Sources:** Filip Radlinski, Robert Kleinberg and Thorsten Joachims,
  "Learning diverse rankings with multi-armed bandits", *Proceedings of the
  25th International Conference on Machine Learning (ICML 2008)*, pages 784 to
  791 ([DOI](https://doi.org/10.1145/1390156.1390255)).
* **Clean-room note:** The published idea is one bandit per rank position.
  Meanders uses its own slot count and its own link types from C19 topic
  groups.
* **Settings:** `explore.divbandit.slots` (default 2, limits 1 to 6).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** exploration slots never share a topic group; with one slot the
  method equals plain L19.1.
* **Verified:** 2026-12-02.

### L19.9 Exploration in online ranking

* **Origin:** paper-inspired.
* **What it does:** Mixes the current best ranking with a slightly different
  candidate ranking and compares owner feedback, with a limit on how much worse
  the explored ranking may be.
* **Sources:** Katja Hofmann, Shimon Whiteson and Maarten de Rijke,
  "Balancing exploration and exploitation in listwise and pairwise online
  learning to rank for information retrieval", *Information Retrieval* 16(1),
  2013, pages 63 to 90
  ([DOI](https://doi.org/10.1007/s10791-012-9197-9)).
* **Clean-room note:** The published idea is interleaving the exploit ranking
  with an explore ranking at a set rate. Meanders uses its own mixing rule and
  the caps in L19.10.
* **Settings:** `explore.online.mix` (default 0.1, limits 0.01 to 0.3).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** the share of explored items equals the mix within one item per
  list; the explored ranking never contains a vetoed candidate.
* **Verified:** 2026-12-02.

### L19.10 Exploration budget and safety guard

* **Origin:** proposed by an agent, approved in ADR-0029. The exclusion of candidates rejected by L10 and
  L15.10 follows existing rules. The share limit, the marking of trials and
  the pause rule are agent proposals that need owner approval before they
  count.
* **What it does:** Limits all exploration. Explored items are at most a set
  share of each suggestion list, none may be a candidate rejected by L10 or
  L15.10, and each explored item is marked so the owner sees it as a trial.
  When the owner rejects several explored items in a row, exploration pauses
  and an alert is raised.
* **Sources:** ADR-0017; L10; L15.10.
* **Clean-room note:** Not applicable. This is a design rule, not a published method.
* **Settings:** `explore.budget.max_share` (default 0.1, limits 0.01 to 0.3;
  it always wins over `explore.online.mix`), `explore.budget.pause_after_rejects`
  (default 5, limits 2 to 20), `explore.budget.resume_after_days` (default 7,
  limits 1 to 60), `explore.budget.rounding` (default "round down, at least
  one item in lists of six or more", values "round down" and "round down, at
  least one item in lists of six or more").
* **Weight:** none (rule).
* **Tests:** a list never exceeds the share; a vetoed candidate is never
  explored; five rejects in a row pause exploration and raise an alert.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l19.<number>` (for example
  `methods.l19.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the share of explored items, the acceptance rate of explored
  versus exploited items, and the number of items blocked by L19.10.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights, floors,
   ceilings and share caps for L19.1 to L19.9? Recommendation: approve them as
   starting points for the autotuner.
2. **Approval of L19.10.** Approved in ADR-0029, because it only limits exploration.
3. **Exploration share.** Is 10 percent of each list the right limit?
   Recommendation: start there, because the owner reviews every link and a
   small trial share is easy to see and reverse.
4. **Marking explored items.** Should the owner see which suggestions are
   trials? Recommendation: yes, for trust (see L20).
