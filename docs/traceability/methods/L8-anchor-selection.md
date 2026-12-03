# Traceability: family L8, anchor selection

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L8](../../methods/L8-anchor-selection.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L8-001 | L8.1 extracts contiguous noun-phrase and verb-object candidate anchor spans up to `anchor.max_candidate_words`. | L8.1 Noun-phrase span extraction | Extracts "heat pump running costs" as a valid contiguous candidate span. | Sentence has no valid NP or VO span, expect empty candidate list (derived). | none yet |
| REQ-L8-002 | L8.2 boosts candidate anchor spans covering the destination's primary entity using `anchor.entity_overlap_boost`. | L8.2 Entity-grounded span prioritization | Span containing destination's primary entity outscores span without it. | Destination has no primary entity, expect zero boost (derived). | none yet |
| REQ-L8-003 | L8.3 scores cosine similarity between candidate anchor spans and destination meeting `anchor.min_dense_cosine`. | L8.3 Anchor-to-destination dense semantic match | Descriptive phrase semantically matching destination scores above threshold. | All candidate spans fall below `anchor.min_dense_cosine`, expect empty result (derived). | none yet |
| REQ-L8-004 | L8.4 scores normalized lexical overlap between candidate spans and destination title/best search capped at `anchor.lexical_overlap_cap`. | L8.4 Lexical overlap with destination title and best search | Span sharing key terms with destination title outscores unrelated span. | Destination best search is empty, expect title-only overlap computed (derived). | none yet |
| REQ-L8-005 | L8.5 scores corpus keyphraseness and linkability prior for candidate phrases meeting `anchor.min_keyphraseness`. | L8.5 Corpus keyphraseness and linkability prior | Recognized domain phrase outscores filler phrase. | Phrase never seen in corpus, expect minimum smoothed prior (derived). | none yet |
| REQ-L8-006 | L8.6 scores candidate anchor spans higher when they fall in the preferred word-length band starting at `anchor.preferred_min_words` with clean phrase boundaries. | L8.6 Anchor length and boundary cleanliness | "seasonal heat pump efficiency" scores higher than overly short or awkward-boundary span. | Span starts or ends on a dangling preposition, expect boundary penalty applied (derived). | none yet |
| REQ-L8-007 | L8.7 scores candidate spans by how well they fit the target anchor style requested by L9.2 and L9.3. | L8.7 Target-style fit for anchor rotation | When L9.2 requests a `descriptive` anchor, a descriptive span outscores other styles. | No span matches requested style, expect best available non-vetoed span returned (derived). | none yet |
| REQ-L8-008 | L8.8 scores information-scent clarity by requiring content-word ratio meeting `anchor.min_content_word_ratio`. | L8.8 Information-scent clarity score | "how to bleed a radiator" scores high; "doing it this way" scores low. | Span consists solely of stopwords, expect score 0.0 (derived). | none yet |
| REQ-L8-009 | L8.9 applies historical owner accept/edit/reject prior once `anchor.feedback_min_samples` exist, falling back to a neutral prior beforehand. | L8.9 Historical owner-edit acceptance prior | Falls back to neutral 0.50 before `anchor.feedback_min_samples` decisions exist; boosts accepted POS patterns once trained. | All historical samples for pattern were rejected, expect low prior without zeroing method weight (derived). | none yet |
| REQ-L8-010 | L8.10 rejects any candidate anchor shorter than `article.min_anchor_words`, matching C9.6's generic-anchor list, violating L9.1 (duplicate for the destination), or matching L9.4 (the article's own target search). | L8.10 Minimum-length and non-generic anchor guard | "read more" and 2-word anchor fail; 3-word descriptive anchor passes. | Generic phrase wrapped in punctuation ("read more!"), expect still rejected (derived). | none yet |
| REQ-L8-011 | Each L8 method is gated by an OpenFeature flag `methods.l8.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L8-012 | Each L8 method emits telemetry reporting call count, p50 and p95 duration, owner edit rate on suggested anchors, and L8.10 rejection counts. | Feature flags and telemetry | Execute L8 selection and verify call count, p50 and p95 duration, owner edit rate on suggested anchors, and L8.10 rejection counts update (derived). | Raw anchor strings excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
