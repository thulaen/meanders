# Traceability: family L6, source suitability

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L6](../../methods/L6-source-suitability.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L6-001 | L6.1 scores candidate source pages by log-normalized internal PageRank equity computed with `source.pagerank_damping`. | L6.1 Internal PageRank source equity | Well-linked hub thread outscores an isolated low-PageRank thread. | Page has zero in-links, expect bounded minimum equity score (derived). | none yet |
| REQ-L6-002 | L6.2 penalizes candidate source pages that already contain many outgoing internal links (`out_degree`), reflecting both equity dilution and reader click-attention dilution, configured by `source.max_soft_out_links`. | L6.2 Out-link dilution penalty | Page with 2 existing out-links outscores an equal-PageRank page with 25 existing out-links. | Page has zero out-links, expect zero dilution penalty (derived). | none yet |
| REQ-L6-003 | L6.3 scores candidate source pages by their HITS hub score computed over `source.hits_iterations`. | L6.3 HITS hub score | Guide thread linking to five authoritative threads scores high hub equity. | Graph has zero edges, expect uniform hub score without NaN (derived). | none yet |
| REQ-L6-004 | L6.4 scores candidate source pages by log-scaled Search Console organic clicks and impressions over `source.gsc_window_days`. | L6.4 Organic search reach (Search Console) | Page with 500 organic clicks in `source.gsc_window_days` outscores a page with 0 clicks. | Zero clicks and zero impressions in `source.gsc_window_days`, expect bounded log(1 + 0) = 0.0 score (derived). | none yet |
| REQ-L6-005 | L6.5 scores candidate source pages by GA4 engaged sessions meeting `source.ga4_min_engaged_seconds`. | L6.5 GA4 engaged-reader reach | Page with 200 engaged sessions (90s avg) outscores a low-engagement page. | GA4 data missing for page, expect neutral zero reach without crash (derived). | none yet |
| REQ-L6-006 | L6.6 computes topic-sensitive PageRank (`source.topic_pr_damping`) inside the page's C4 topic cluster to score topical authority. | L6.6 Topic-cluster topical authority | Central guide inside the same topic cluster outscores an off-cluster page. | Page is labeled noise (`cluster = -1`), expect fallback to global PageRank (derived). | none yet |
| REQ-L6-007 | L6.7 favors source pages close to `{FORUM_ROOT}` within `source.shallow_max_clicks`. | L6.7 Shallow click-depth proximity | Source page at depth 2 outscores a source page at depth 6. | Unreachable page from `{FORUM_ROOT}`, expect minimum proximity score (derived). | none yet |
| REQ-L6-008 | L6.8 checks whether the source post has at least `source.min_clean_prose_words` of clean prose ready for link placement. | L6.8 Content quality and prose readiness | 200-word prose post scores high; 15-word post mostly quotes scores low. | Post contains only code blocks and quotes, expect score 0.0 (derived). | none yet |
| REQ-L6-009 | L6.9 measures Search Console impression stability across `source.stability_window_weeks` so evergreen sources outrank one-week spikes. | L6.9 Evergreen traffic stability | Page with steady weekly impressions outscores a single-week spike page. | Fewer than two weeks of history, expect marked low-confidence without NaN (derived). | none yet |
| REQ-L6-010 | L6.10 scores historical add-on link click-through yield with Bayesian prior `source.click_yield_prior_views`. | L6.10 Historical add-on click-through yield | Source page with 5 percent link CTR over 400 views outscores a lower-CTR peer. | Zero prior views on source page, expect fallback to the site prior. | none yet |
| REQ-L6-011 | Each L6 method is gated by an OpenFeature flag `methods.l6.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L6-012 | Each L6 method emits telemetry reporting call count, p50 and p95 duration, and source-suitability score distributions. | Feature flags and telemetry | Execute L6 scoring and verify call count, p50 and p95 duration, and source-suitability score distribution metrics update (derived). | High-cardinality page IDs excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
