# Traceability: family L15, cannibalization-safe linking

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L15](../../methods/L15-cannibalization-safe-linking.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L15-001 | L15.1 computes structural-context SimRank similarity over `canni.simrank.iterations` to score cannibalization risk between pages with shared inbound linkers. | L15.1 Structural-context similarity | Two pages with identical inbound linkers score close to 1; disjoint linkers score 0. | Isolated page with zero inbound links scores 0.0 without NaN (derived). | none yet |
| REQ-L15-002 | L15.2 estimates topical authority flow via topic-sensitive PageRank (`canni.tspr.damping`) so links between competing same-topic pages carry higher risk. | L15.2 Topic-sensitive authority flow | Link between two pages on the same topic scores higher risk than cross-topic link. | Page outside any topic cluster uses uniform damping fallback (derived). | none yet |
| REQ-L15-003 | L15.3 classifies pages as hubs or authorities via HITS (`canni.hits.iterations`) so hub-to-authority links score lower cannibalization risk than peer-to-peer links. | L15.3 Hub and authority role check | A link from a clear hub to an authority scores a risk below a link from an authority to another authority on the same topic. | Disconnected graph component yields neutral risk without error (derived). | none yet |
| REQ-L15-004 | L15.4 clusters searches leading to the same clicked pages once at least `canni.click.min_clicks` exist. | L15.4 Click-graph query clustering | Two searches sharing most clicked pages end in one cluster; disjoint searches stay separate. | Fewer clicks than `canni.click.min_clicks`, expect search excluded from click cluster (derived). | none yet |
| REQ-L15-005 | L15.5 blends query wording similarity with shared clicked-page overlap weighted by `canni.mix.click_share`. | L15.5 Shared-document query clustering | Differently worded searches with many shared clicked pages cluster together. | Zero click data available, expect fallback to wording similarity alone (derived). | none yet |
| REQ-L15-006 | L15.6 compares existing incoming anchor texts of two pages (requiring at least `canni.anchor.min_links`) to flag shared-anchor cannibalization risk. | L15.6 Anchor-based intent signal | Two pages sharing the same top anchor phrases receive higher risk score. | Either page has fewer than `canni.anchor.min_links`, expect neutral risk. | none yet |
| REQ-L15-007 | L15.7 discounts cannibalization risk by `canni.intent.mismatch_discount` when two pages target distinct search intents. | L15.7 Search intent mismatch check | Two pages with same intent keep full risk; two pages with different intents get discounted risk. | Intent unknown for one page, expect no discount applied (conservative) (derived). | none yet |
| REQ-L15-008 | L15.8 compares ranked Search Console query lists via Rank-Biased Overlap (`canni.rbo.persistence`). | L15.8 Result-list overlap | Identical ranked lists give overlap 1; disjoint lists give 0. | One list is empty, expect overlap 0.0 without error (derived). | none yet |
| REQ-L15-009 | L15.9 propagates trust from owner-trusted seed pages with decay `canni.trust.decay`, assigning higher risk to destinations far from trusted seeds. | L15.9 Trust propagation safety | A link toward a page far from every seed scores a higher risk than a link toward a page one hop from a seed. | Seed set is empty, expect neutral risk with warning logged (derived). | none yet |
| REQ-L15-010 | L15.10 vetoes a link outright when any C6 gate (C6.1–C6.8) fires or C6 competition score meets `canni.veto.competition_min`. | L15.10 Competing-destination veto | Destination with C6 score at or above limit is rejected outright. | C6 score is just below `canni.veto.competition_min` with no hard gate fired, expect allowed (derived). | none yet |
| REQ-L15-011 | Each L15 method is gated by an OpenFeature flag `methods.l15.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L15-012 | Each L15 method emits telemetry reporting the number of calls, the duration (p50 and p95), the risk value distribution, and the number of candidates it pushed down or that L15.10 rejected. | Feature flags and telemetry | Execute L15 checks and verify the call count, duration quantiles, risk value distribution, and the number of candidates pushed down or rejected by L15.10 are reported (derived). | High-cardinality page URLs excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
