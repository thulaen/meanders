# Traceability: family L9, anchor diversity

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L9](../../methods/L9-anchor-diversity.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L9-001 | L9.1 enforces per-destination anchor uniqueness by rejecting any anchor phrase already used for the same destination page, ignoring case and surrounding whitespace (fixed rule). | L9.1 Per-destination anchor uniqueness | Proposing an exact phrase already used for the destination fails; distinct phrase passes. | Case-only difference on repeated anchor, expect normalized case-insensitive rejection. | none yet |
| REQ-L9-002 | L9.2 classifies proposed anchors into the three styles (`close`, `partial`, `descriptive`) and enforces `anchors.max_consecutive_same_style` rotation, returning a WARN on consecutive repeats (and FAIL if violating L9.3). | L9.2 Three-style anchor rotation | Sequence `close`, `partial`, `descriptive` passes; two consecutive `partial` anchors for the same destination warn. | First link to a destination has no prior style, expect any valid style accepted (derived). | none yet |
| REQ-L9-003 | L9.3 caps `close`-style anchors placed for a destination within `anchors.close_style_window_days`. | L9.3 Close-anchor 30-day cap | Second `close`-style anchor 20 days after the first fails; one outside window passes. | `partial` or `descriptive` anchor inside window, expect unaffected by close-style cap (derived). | none yet |
| REQ-L9-004 | L9.4 separates an article's outgoing internal-link anchor from the article's own target search using C6.5's close-variant matcher. | L9.4 Anchor separation from article target search | Article targeting "heat pump sizing" with an outgoing anchor matching that search fails. | Distinct anchor phrase for a different subtopic passes. | none yet |
| REQ-L9-005 | L9.5 builds an existing anchor-text profile per destination once at least `anchor.profile.min_links` point to it, returning a neutral profile below the minimum. | L9.5 Anchor-text profile | Destination with three near-identical anchors has a narrow profile; fewer links than minimum returns neutral profile. | Destination has zero incoming links, expect neutral profile without error (derived). | none yet |
| REQ-L9-006 | L9.6 computes Shannon entropy over a destination's incoming anchor wording and penalizes new anchors when entropy falls below `anchor.entropy.min_bits`. | L9.6 Anchor entropy | Identical anchors give entropy 0; four distinct anchors give 2 bits; below minimum new anchor is penalized. | Single incoming anchor gives entropy 0 without log(0) (derived). | none yet |
| REQ-L9-007 | L9.7 checks anchor-to-destination fit against the destination title and existing anchors meeting `anchor.fit.min`, guarding against site-finding patterns. | L9.7 Anchor-destination fit | Anchor unrelated to destination scores below minimum; anchor close to title scores high. | Destination has no prior anchors yet, expect fit scored against title alone (derived). | none yet |
| REQ-L9-008 | L9.8 flags over-optimized exact-match anchor repetition exceeding `anchor.overopt.repeat_max` per destination. | L9.8 Over-optimization taxonomy check | Fourth exact repeat is flagged; varied anchors are not. | Varied descriptive anchors for same destination, expect zero over-optimization flags (derived). | none yet |
| REQ-L9-009 | L9.9 computes a graph-wide Simpson concentration index over anchors and flags groups exceeding `anchor.simpson.max`. | L9.9 Concentration index | Ten identical anchors give index 1; ten distinct give 0.1; above maximum group is flagged. | Group has zero anchors, expect index 0.0 without divide-by-zero (derived). | none yet |
| REQ-L9-010 | L9.10 scores rank-discounted anchor novelty (`anchor.novelty.discount`) relative to previously shown anchors. | L9.10 Anchor novelty and rank | Repeated anchor has novelty 0; first new anchor scores higher than third. | Empty shown-anchor history, expect first anchor gets maximum novelty (derived). | none yet |
| REQ-L9-011 | Each L9 method is gated by an OpenFeature flag `methods.l9.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L9-012 | Each L9 method emits telemetry reporting call count, p50 and p95 duration, the distribution of anchor styles, and rejection counts by rule. | Feature flags and telemetry | Execute L9 checks and verify call count, p50 and p95 duration, anchor-style distribution, and rejection counts by rule update (derived). | Raw anchor strings excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
