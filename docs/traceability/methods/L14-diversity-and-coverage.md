# Traceability: family L14, diversity and coverage

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L14](../../methods/L14-diversity-and-coverage.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L14-001 | L14.1 builds the suggestion list greedily slot-by-slot using relevance-minus-similarity MMR configured by `div.mmr.lambda`. | L14.1 Relevance-minus-similarity reranking | With `div.mmr.lambda` 1.0 the list equals the relevance order; with two near-identical top candidates, only one is chosen early. | Single candidate available, expect returned unchanged (derived). | none yet |
| REQ-L14-002 | L14.2 models up to `div.intent.max_needs` reader needs per source sentence so selected links cover distinct needs rather than duplicating one. | L14.2 Intent-aware coverage selection | Two candidates serving the same need score less together than two serving distinct needs. | Candidate serves zero recognized needs, expect zero coverage gain (derived). | none yet |
| REQ-L14-003 | L14.3 tracks up to `div.aspect.max` topic aspects for the source sentence and prioritizes candidates covering uncovered aspects. | L14.3 Explicit aspect coverage | Candidate covering an uncovered aspect outranks an equally relevant duplicate-aspect candidate. | All aspects already covered, expect fallback to pure relevance ordering (derived). | none yet |
| REQ-L14-004 | L14.4 chooses the suggestion list size by requiring candidate confidence at least `div.risk.min_conf`, returning an empty list when all fall below. | L14.4 Risk-aware set selection | With all candidates below `div.risk.min_conf`, list is empty. | Exactly one candidate meets `div.risk.min_conf`, expect 1-item list returned (derived). | none yet |
| REQ-L14-005 | L14.5 discounts subtopic novelty gain by `div.novelty.decay` for each additional link covering the same subtopic. | L14.5 Subtopic novelty gain | Second link on same subtopic scores at most `div.novelty.decay` times the first. | Zero subtopics tagged on candidate, expect neutral gain without error (derived). | none yet |
| REQ-L14-006 | L14.6 scores a whole candidate set by a volume measure that is high when items are individually good and unlike each other, using a kernel dimension set by `div.dpp.kernel_dim`. | L14.6 Determinantal set quality | Set of two identical items scores zero volume; a set of two orthogonal items scores their product. | Empty candidate set returns zero volume cleanly (derived). | none yet |
| REQ-L14-007 | L14.7 performs fast greedy set selection within sliding window `div.fast.window` matching full greedy when window equals list length. | L14.7 Windowed fast greedy set selection | Fast result equals full greedy result when window equals list size. | Candidate pool smaller than `div.fast.window`, expect full pool evaluated (derived). | none yet |
| REQ-L14-008 | L14.8 maximizes diminishing-returns submodular topic coverage up to `div.sub.budget` links. | L14.8 Greedy submodular coverage | Greedy gain never increases from one pick to the next; total picks respect budget. | Budget is 1, expect single highest-coverage candidate picked (derived). | none yet |
| REQ-L14-009 | L14.9 evaluates suggestion lists with redundancy-discounted gain parameterized by `div.alpha`. | L14.9 Redundancy-discounted gain | List repeating one subtopic scores lower than list covering distinct subtopics. | Empty list scores 0.0 (derived). | none yet |
| REQ-L14-010 | L14.10 enforces a cluster spread guard capping any single topic cluster at `div.cluster.max_share` of a source's or cycle's links. | L14.10 Cluster spread guard | With five candidates in one cluster and one in another, the list takes the second cluster's candidate before the limit passes. | Only one cluster exists in forum, expect cap handled gracefully without blocking all links (derived). | none yet |
| REQ-L14-011 | Each L14 method is gated by an OpenFeature flag `methods.l14.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L14-012 | Each L14 method emits telemetry reporting the number of calls, the duration (p50 and p95), the diversity gain it caused (change in redundancy-discounted gain from L14.9), and the number of candidates it moved or dropped. | Feature flags and telemetry | Execute L14 diversification and verify the call count, duration quantiles, diversity gain, and the number of candidates moved or dropped are reported (derived). | High-cardinality cluster labels excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
