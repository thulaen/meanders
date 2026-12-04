# Traceability: family L7, sentence selection

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L7](../../methods/L7-sentence-selection.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L7-001 | L7.1 embeds eligible source sentences and selects candidates meeting `sentence.min_dense_cosine` against the destination. | L7.1 Dense sentence-to-destination cosine relevance | Selects sentence discussing destination's topic over unrelated sentences. | No sentence meets `sentence.min_dense_cosine`, expect empty candidate list (derived). | none yet |
| REQ-L7-002 | L7.2 reranks the top `sentence.rerank_top_k` candidate sentences from L7.1 via cross-encoder against the destination. | L7.2 Cross-encoder sentence-destination reranking | Ranks most topically relevant sentence #1 among 5 candidates. | Fewer candidates than `sentence.rerank_top_k`, expect all available candidates reranked (derived). | none yet |
| REQ-L7-003 | L7.3 computes weighted ONNX learned-sparse and exact-term overlap (`sentence.sparse_overlap_min_weight`, zero BM25 per ADR-0052, Gap 243 / ADR-0097) between each candidate sentence and the destination. | L7.3 Learned sparse and exact-term sentence overlap | Sentence containing destination's exact model name scores high with zero BM25 scoring calls. | Sentence has zero overlapping tokens, expect score 0.0 (derived). | none yet |
| REQ-L7-004 | L7.4 boosts candidate sentences containing the destination's primary entity using `sentence.entity_match_boost`. | L7.4 Target-entity presence and salience match | Sentence naming destination's primary entity outscores sentence without it. | Destination has no detected primary entity, expect zero boost without error (derived). | none yet |
| REQ-L7-005 | L7.5 measures semantic coherence of the surrounding window (`sentence.context_window_radius`) around each candidate sentence. | L7.5 Surrounding-window contextual coherence | Sentence inside a 3-sentence paragraph on the same subtopic scores high. | Single-sentence paragraph, expect coherence defaults cleanly to sentence score (derived). | none yet |
| REQ-L7-006 | L7.6 applies a smooth body-position preference curve centered at `sentence.preferred_position_ratio`. | L7.6 Body-position preference curve | Among two equally relevant sentences, one at 35% through the post outscores one at 90%. | Single-sentence body, expect bounded position ratio without divide-by-zero (derived). | none yet |
| REQ-L7-007 | L7.7 penalizes candidate sentences already containing a link or closer than `sentence.min_link_gap_sentences` to an existing link. | L7.7 Link-spacing distance from existing links | Sentence 4 sentences away from an existing link outscores an adjacent sentence. | Post has zero existing links, expect zero spacing penalty (derived). | none yet |
| REQ-L7-008 | L7.8 verifies syntactic completeness and noun-phrase availability via Apache OpenNLP for sentences meeting `sentence.min_words`. | L7.8 Syntactic completeness and NP availability | Complete 14-word sentence with 4-word noun phrase scores high; fragment scores low. | Sentence shorter than `sentence.min_words`, expect excluded cleanly (derived). | none yet |
| REQ-L7-009 | L7.9 boosts sentences introducing a concept without locally explaining it (at most `sentence.max_local_entity_claims` local claims). | L7.9 Elaboration-need cue scoring | Sentence mentioning a concept without explaining it outscores one already fully explaining it. | Concept has zero claims in corpus, expect neutral elaboration score (derived). | none yet |
| REQ-L7-010 | L7.10 rejects any candidate sentence framing the linked document using C9.6's framing-word list (extensible, never weakened). | L7.10 Document-framing sentence guard | Sentence containing "breaks down" is rejected; natural prose sentence passes. | Case-variant framing phrase ("Breaks Down"), expect rejected case-insensitively (derived). | none yet |
| REQ-L7-011 | Each L7 method is gated by an OpenFeature flag `methods.l7.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L7-012 | Each L7 method emits telemetry reporting call count, p50 and p95 duration, top-sentence score distributions, and L7.10 rejection counts. | Feature flags and telemetry | Execute L7 selection and verify call count, p50 and p95 duration, top-sentence score distributions, and L7.10 rejection counts update (derived). | Raw sentence text excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
