# Family L14: diversity and coverage

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family picks a set of link suggestions that is useful as a whole, not
only one candidate at a time. Without it, the top candidates for a source
post tend to point at near-copies of each other. It spreads links across
different destinations and topics, avoids redundant links, and measures how
well a set of suggestions covers the ideas a reader may want next. It runs at step 4 of
the brief pipeline, in the business rules stage of part 7: after L13 final
ranking, and first in that stage, before the L11, L15 and L10 rules.

Nine methods are paper-inspired. One (L14.10) is a rule that no
source or the brief fully defines, proposed by an agent and approved in ADR-0029 (README, "Origins"). Every researched method is implemented clean-room
in Java from the published idea only.

## Weight balance (ADR-0017)

L14.10 is a rule (`Weight: none (rule)`). The nine scoring methods have
proposed starting weights that sum to 1.00, each with a floor above zero, a
ceiling and a share cap. No method can be set to zero or switched off by an
agent or meta-algorithm; only the owner can, for safety (M1.10). Starting
weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L14.1 | Relevance-minus-similarity reranking | Paper-inspired (Carbonell & Goldstein 1998) | 0.16 | 0.05 | 0.27 | 0.32 |
| L14.2 | Intent-aware coverage selection | Paper-inspired (Agrawal et al. 2009) | 0.12 | 0.04 | 0.20 | 0.24 |
| L14.3 | Explicit aspect coverage | Paper-inspired (Santos et al. 2010) | 0.12 | 0.04 | 0.20 | 0.24 |
| L14.4 | Risk-aware set selection | Paper-inspired (Chen & Karger 2006) | 0.10 | 0.03 | 0.18 | 0.22 |
| L14.5 | Subtopic novelty gain | Paper-inspired (Zhai et al. 2003) | 0.10 | 0.03 | 0.18 | 0.22 |
| L14.6 | Determinantal set quality | Paper-inspired (Kulesza & Taskar 2012) | 0.10 | 0.03 | 0.18 | 0.22 |
| L14.7 | Windowed fast greedy set selection | Paper-inspired (Chen et al. 2018) | 0.08 | 0.03 | 0.16 | 0.20 |
| L14.8 | Greedy submodular coverage | Paper-inspired (Nemhauser et al. 1978) | 0.12 | 0.04 | 0.20 | 0.24 |
| L14.9 | Redundancy-discounted gain | Paper-inspired (Clarke et al. 2008) | 0.10 | 0.03 | 0.18 | 0.22 |
| L14.10 | Cluster spread guard | Approved (ADR-0029; agent-proposed) | none (rule) | — | — | — |

## Methods

### L14.1 Relevance-minus-similarity reranking

* **Origin:** paper-inspired.
* **What it does:** Builds the suggestion list one slot at a time. Each slot
  takes the candidate with the best balance between its relevance and how
  little it resembles the candidates already chosen.
* **Sources:** Jaime Carbonell and Jade Goldstein, *The use of MMR,
  diversity-based reranking for reordering documents and producing summaries*,
  SIGIR 1998, pages 335 to 336, DOI 10.1145/290941.291025
  ([record](https://doi.org/10.1145/290941.291025)).
* **Clean-room note:** The published idea is a trade-off between relevance and
  similarity to chosen items. Meanders uses its own similarity (OpenSearch
  vector and C7 near-duplicate signals) and its own trade-off setting.
* **Settings:** `div.mmr.lambda` (default 0.7, limits 0.3 to 0.95).
* **Weight:** start 0.16, floor 0.05, ceiling 0.27, share cap 0.32. Simple and
  well understood, so it carries the most weight.
* **Tests:** with `lambda` 1.0 the list equals the relevance order; with two
  near-identical top candidates, only one is chosen early.
* **Verified:** 2026-12-02.

### L14.2 Intent-aware coverage selection

* **Origin:** paper-inspired.
* **What it does:** Treats a source sentence as having several possible reader
  needs, each with a probability, and picks destinations that together cover
  the most probable needs, so a second link adds value only for a need the
  first one didn't serve.
* **Sources:** Rakesh Agrawal, Sreenivas Gollapudi, Alan Halverson and Samuel
  Ieong, *Diversifying Search Results*, WSDM 2009, pages 5 to 14, DOI
  10.1145/1498759.1498766
  ([record](https://doi.org/10.1145/1498759.1498766)).
* **Clean-room note:** The published idea is greedy selection that maximizes
  the chance of satisfying at least one need. Meanders takes its needs from
  C5 query-intent classes and C4 topics and writes its own selector.
* **Settings:** `div.intent.max_needs` (default 5, limits 2 to 10).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** two candidates serving the same need score less together than two
  candidates serving different needs.
* **Verified:** 2026-12-02.

### L14.3 Explicit aspect coverage

* **Origin:** paper-inspired.
* **What it does:** Lists the aspects of the sentence's topic (for example
  cost, setup, troubleshooting) and favors candidates that cover aspects not
  yet covered, weighted by how likely each aspect is.
* **Sources:** Rodrygo L. T. Santos, Craig Macdonald and Iadh Ounis,
  *Exploiting Query Reformulations for Web Search Result Diversification*, WWW
  2010, pages 881 to 890
  ([paper](https://archives.iw3c2.org/www2010/proceedings/www/p881.pdf)).
* **Clean-room note:** The published idea is to cover query aspects with a
  mixture of relevance and diversity. Meanders finds aspects in its own
  corpus (C4 topics and C13 questions), never from outside search engines
  (ADR-0005).
* **Settings:** `div.aspect.max` (default 6, limits 2 to 12),
  `div.aspect.mix` (default 0.5, limits 0.1 to 0.9).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** a candidate covering an uncovered aspect outranks an equally
  relevant candidate covering a covered one.
* **Verified:** 2026-12-02.

### L14.4 Risk-aware set selection

* **Origin:** paper-inspired.
* **What it does:** Chooses how many links to suggest for a post and which, by
  accepting that a smaller, safer set can beat a long list. When the evidence
  that any candidate is right is weak, it suggests fewer links.
* **Sources:** Harr Chen and David R. Karger, *Less is more: probabilistic
  models for retrieving fewer relevant documents*, SIGIR 2006, pages 429 to
  436, DOI 10.1145/1148170.1148245
  ([record](https://doi.org/10.1145/1148170.1148245)).
* **Clean-room note:** The published idea is to optimize the chance of at
  least a few good results instead of the expected count. Meanders applies it
  to the number of suggestions and never exceeds L10 and L11 limits.
* **Settings:** `div.risk.min_conf` (default 0.35, limits 0.1 to 0.8).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** with all candidates below `min_conf`, the list is empty and the
  reason is recorded; with one strong candidate, the list has one item.
* **Verified:** 2026-12-02.

### L14.5 Subtopic novelty gain

* **Origin:** paper-inspired.
* **What it does:** Scores each candidate by the new subtopics it adds on top
  of what the already chosen links covered, so repeated coverage earns less
  each time.
* **Sources:** ChengXiang Zhai, William W. Cohen and John Lafferty, *Beyond
  independent relevance: methods and evaluation metrics for subtopic
  retrieval*, SIGIR 2003, pages 10 to 17, DOI 10.1145/860435.860440
  ([record](https://doi.org/10.1145/860435.860440)).
* **Clean-room note:** The published idea is that a result's value depends on
  the results before it. Meanders defines its subtopics with its own topic
  model and its own decay.
* **Settings:** `div.novelty.decay` (default 0.5, limits 0.1 to 0.9).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** the second link on the same subtopic scores at most `decay` times
  the first.
* **Verified:** 2026-12-02.

### L14.6 Determinantal set quality

* **Origin:** paper-inspired.
* **What it does:** Scores a whole candidate set by a volume measure, which
  is high when the items are individually good and unlike each other. It
  compares sets, not single items.
* **Sources:** Alex Kulesza and Ben Taskar, *Determinantal Point Processes for
  Machine Learning*, Foundations and Trends in Machine Learning 5(2-3), 2012,
  pages 123 to 286, DOI 10.1561/2200000044
  ([arXiv](https://arxiv.org/abs/1207.6083)).
* **Clean-room note:** The published idea is a set probability from quality
  and similarity. Meanders builds its own kernel from its own relevance and
  similarity scores and uses its own linear algebra code.
* **Settings:** `div.dpp.kernel_dim` (default 64, limits 16 to 256).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** a set of two identical items scores zero volume; a set of two
  orthogonal items scores their product.
* **Verified:** 2026-12-02.

### L14.7 Windowed fast greedy set selection

* **Origin:** paper-inspired.
* **What it does:** Picks the set quickly by greedy steps, and keeps
  diversity only inside a sliding window of recent picks. This suits a long
  thread where far-apart links don't need to differ from each other.
* **Sources:** Laming Chen, Guoxin Zhang and Hanning Zhou, *Fast Greedy MAP
  Inference for Determinantal Point Process to Improve Recommendation
  Diversity*, NeurIPS 2018, pages 5622 to 5633
  ([arXiv](https://arxiv.org/abs/1709.05135)).
* **Clean-room note:** The published idea is incremental greedy selection with
  a window. Meanders writes its own incremental update and window rule.
* **Settings:** `div.fast.window` (default 3, limits 2 to 10).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
* **Tests:** the fast result equals the full greedy result for a window equal
  to the list size; run time is linear in list length on a long list.
* **Verified:** 2026-12-02.

### L14.8 Greedy submodular coverage

* **Origin:** paper-inspired.
* **What it does:** Treats coverage of topics as a function with diminishing
  returns and picks links greedily by their added coverage. The classic result
  gives a known quality bound for this greedy choice.
* **Sources:** George L. Nemhauser, Laurence A. Wolsey and Marshall L. Fisher,
  *An analysis of approximations for maximizing submodular set functions I*,
  Mathematical Programming 14, 1978, pages 265 to 294, DOI
  10.1007/BF01588971 ([record](https://doi.org/10.1007/BF01588971)).
* **Clean-room note:** The published idea is greedy maximization of a
  diminishing-returns function. Meanders defines its coverage function over
  cluster and topic ids and writes its own greedy loop.
* **Settings:** `div.sub.budget` (default 4, limits 1 to 8).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** the greedy gain never increases from one pick to the next, and
  the total gain is at least the known fraction of a brute-force optimum on
  small cases.
* **Verified:** 2026-12-02.

### L14.9 Redundancy-discounted gain

* **Origin:** paper-inspired.
* **What it does:** Scores a suggestion list with a gain that shrinks each
  time a subtopic is repeated. It is the objective that M3 tunes the
  diversity settings against.
* **Sources:** Charles L. A. Clarke and six co-authors, *Novelty and
  diversity in information retrieval evaluation*, SIGIR 2008, pages 659 to
  666, DOI 10.1145/1390334.1390446
  ([record](https://doi.org/10.1145/1390334.1390446)).
* **Clean-room note:** The published idea is a discount for repeated
  subtopics in a ranking measure. Meanders defines its own discount setting
  and applies it to its labeled lists.
* **Settings:** `div.alpha` (default 0.5, limits 0.1 to 0.9).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** a list that repeats one subtopic scores less than a list that
  covers two subtopics with the same relevance.
* **Verified:** 2026-12-02.

### L14.10 Cluster spread guard

* **Origin:** proposed (needs the owner's approval before it counts).
* **What it does:** Limits how many of one source's links, and how many links
  across one day's run, may point into the same topic cluster. When the limit
  is reached, it moves down to the next-best candidate from another cluster.
* **Sources:** none. Defined in plain words only. L10 and L11 already limit
  counts per article and per day, and this rule adds a per-cluster share.
* **Clean-room note:** Not applicable. No source is used.
* **Settings:** `div.cluster.max_share` (default 0.4, limits 0.2 to 0.7).
* **Weight:** none (rule).
* **Tests:** with five candidates in one cluster and one in another, the
  list takes the second cluster's candidate before the limit passes.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l14.<number>` (for example
  `methods.l14.3`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the diversity gain it caused (change in redundancy-discounted
  gain from L14.9), and the number of candidates it moved or dropped.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights, floors,
   ceilings and share caps for L14.1 to L14.9? Recommendation: approve them as
   starting points for the autotuner.
2. **Cluster spread guard.** L14.10 is approved as a new rule (ADR-0029).
   Recommendation: approve it with a 0.4 share.
3. **Fewer links.** May L14.4 return an empty list when no candidate is
   confident? Recommendation: yes, because the brief prefers no link to a
   weak link.
