# Family L7: sentence selection

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family selects the best sentence inside a source post for placing an
internal link to a chosen destination page, ensuring the link sits in
topically coherent, syntactically clean prose where a reader naturally wants
more detail. It is the primary home of NLP technique 18 (best-sentence
selection in the source post).

Nine methods in this family are researched from primary peer-reviewed papers
(Appendix A step 4), and one (L7.10) ports the document-framing guard from
`v3-prompt.md` section 6 item 8. Every researched method is implemented
clean-room in Java over Apache OpenNLP, `Qwen3-Embedding-0.6B`, and
`Qwen3-Reranker-0.6B`.

## Weight balance (ADR-0017)

L7.10 is a rule (`Weight: none (rule)`). The nine scoring methods
(L7.1–L7.9) each have a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across the nine scoring methods; no method
can be set to zero or switched off by an agent or meta-algorithm (only the
owner may disable a method for safety via M1.10). Starting weights are
proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L7.1 | Dense sentence-to-destination cosine relevance | Paper-inspired (Reimers & Gurevych 2019) | 0.16 | 0.05 | 0.28 | 0.32 |
| L7.2 | Cross-encoder sentence-destination reranking | Paper-inspired (Nogueira & Cho 2019) | 0.16 | 0.05 | 0.28 | 0.32 |
| L7.3 | Learned sparse and exact-term sentence overlap | Paper-inspired (Formal et al. 2021; ADR-0052) | 0.10 | 0.03 | 0.18 | 0.22 |
| L7.4 | Target-entity presence and salience match | Paper-inspired (Xiong et al. 2017 SIGIR) | 0.14 | 0.04 | 0.24 | 0.28 |
| L7.5 | Surrounding-window contextual coherence | Paper-inspired (Hearst 1997) | 0.10 | 0.03 | 0.18 | 0.22 |
| L7.6 | Body-position preference curve | Paper-inspired (Callan 1994) | 0.08 | 0.03 | 0.16 | 0.20 |
| L7.7 | Link-spacing distance from existing links | Paper-inspired (Milne & Witten 2008) | 0.09 | 0.03 | 0.18 | 0.22 |
| L7.8 | Syntactic completeness and NP availability | Paper-inspired (Fader et al. 2011) | 0.09 | 0.03 | 0.18 | 0.22 |
| L7.9 | Elaboration-need cue scoring | Paper-inspired (Qu et al. 2018) | 0.08 | 0.03 | 0.16 | 0.20 |
| L7.10 | Document-framing sentence guard | Owner-designed (`v3-prompt.md` section 6) | none (rule) | — | — | — |

## Methods

### L7.1 Dense sentence-to-destination cosine relevance

* **Origin:** paper-inspired (Reimers & Gurevych 2019; brief NLP technique
  18).
* **What it does:** Embeds each eligible sentence in the source post
  (outside L10.4 forbidden BBCode zones and L10.3 first/last sentence) with
  `Qwen3-Embedding-0.6B` and scores its cosine similarity against the
  destination page's title and summary embedding.
* **Sources:** Nils Reimers and Iryna Gurevych, *Sentence-BERT*, EMNLP 2019
  (https://aclanthology.org/D19-1410/).
* **Clean-room note:** Standard bi-encoder cosine scoring in Java over
  Meanders' local `llama.cpp` server.
* **Settings:** `sentence.min_dense_cosine` (default 0.55, limits 0.35 to
  0.80).
* **Weight:** start 0.16, floor 0.05, ceiling 0.28, share cap 0.32. Core
  semantic fit signal between sentence and destination.
* **Tests:** selects the sentence discussing the destination's topic over
  unrelated sentences in the same post.
* **Verified:** 2026-12-02.

### L7.2 Cross-encoder sentence-destination reranking

* **Origin:** paper-inspired (Nogueira & Cho 2019; brief NLP technique 18).
* **What it does:** Reranks the top-`k` candidate sentences from L7.1
  against the destination page's title and opening answer using
  `Qwen3-Reranker-0.6B` to catch fine-grained topical fit.
* **Sources:** Rodrigo Nogueira and Kyunghyun Cho, *Passage Re-ranking with
  BERT*, arXiv 2019 (https://arxiv.org/abs/1901.04085).
* **Clean-room note:** Uses Meanders' local `Qwen3-Reranker-0.6B` over top
  candidate sentences in Java.
* **Settings:** `sentence.rerank_top_k` (default 5, limits 3 to 15).
* **Weight:** start 0.16, floor 0.05, ceiling 0.28, share cap 0.32. High-
  precision final sentence ranker.
* **Tests:** ranks the most topically relevant sentence #1 among 5
  candidates.
* **Verified:** 2026-12-02.

### L7.3 Learned sparse and exact-term sentence overlap

* **Origin:** paper-inspired (Formal et al. 2021; ADR-0052, Gap 243 / ADR-0097).
* **What it does:** Computes weighted dot-product overlap between each
  candidate sentence's exact tokens / ONNX learned-sparse term weights and the
  destination page's title and best search (C14.3, zero BM25 per ADR-0052),
  ensuring exact technical terms and model names anchor cleanly.
* **Sources:** Thibault Formal, Benjamin Piwowarski, and Stephane Clinchant,
  *SPLADE: Sparse Lexical and Expansion Model for First Stage Ranking*, ACM
  SIGIR 2021 (https://doi.org/10.1145/3404835.3463098).
* **Clean-room note:** In-memory sparse-vector dot-product and exact-phrase
  matching in Java over ONNX learned-sparse weights indexed in `rank_features`
  (zero BM25 per ADR-0052).
* **Settings:** `sentence.sparse_overlap_min_weight` (default 0.10, limits 0.01
  to 0.50).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
  Complements dense matching on exact product/model mentions.
* **Tests:** a sentence containing the destination's exact model name
  outscores a vague paraphrase with zero BM25 scoring calls.
* **Verified:** 2026-12-04.

### L7.4 Target-entity presence and salience match

* **Origin:** paper-inspired (Xiong, Callan & Liu 2017).
* **What it does:** Boosts sentences that explicitly contain the
  destination page's primary salient entity (C3.6) or a resolved coreference
  mention (C3.3), giving L8 a natural entity-grounded anchor span.
* **Sources:** Chenyan Xiong, Jamie Callan, and Tie-Yan Liu, *Word-Entity
  Duet Representations for Document Ranking*, ACM SIGIR 2017
  (https://doi.org/10.1145/3077136.3080768).
* **Clean-room note:** Matches C3.1/C3.6 entity spans inside candidate
  sentences in Java.
* **Settings:** `sentence.entity_match_boost` (default 1.0, limits 0.5 to
  2.0).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Strong
  predictor of natural, clickable anchor placement.
* **Tests:** a sentence naming the destination's primary entity outscores
  one that does not.
* **Verified:** 2026-12-02.

### L7.5 Surrounding-window contextual coherence

* **Origin:** paper-inspired (Hearst 1997).
* **What it does:** Measures semantic similarity of the immediately
  preceding and following sentences against the destination page so links
  land inside a coherent topical paragraph rather than a one-off aside.
* **Sources:** Marti A. Hearst, *TextTiling*, Computational Linguistics
  1997 (https://aclanthology.org/J97-1003/).
* **Clean-room note:** Computes 3-sentence sliding-window cosine coherence
  in Java.
* **Settings:** `sentence.context_window_radius` (default 1, limits 1 to
  2).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  links embedded in natural topical flow.
* **Tests:** a sentence inside a 3-sentence paragraph on the same subtopic
  outscores an isolated mention in an unrelated paragraph.
* **Verified:** 2026-12-02.

### L7.6 Body-position preference curve

* **Origin:** paper-inspired (Callan 1994).
* **What it does:** Applies a smooth positional preference favoring the
  upper-to-middle body of the post (strictly excluding the first and last
  sentences per L10.3) where reader engagement and click-through are
  highest.
* **Sources:** James P. Callan, *Passage-Level Evidence in Document
  Retrieval*, ACM SIGIR 1994 (https://doi.org/10.1145/188490.188589).
* **Clean-room note:** Parametric beta-curve position weighting in Java
  over sentence indices.
* **Settings:** `sentence.preferred_position_ratio` (default 0.35, limits
  0.20 to 0.60).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Gentle positional tie-breaker favoring visible body prose.
* **Tests:** among two equally relevant sentences, one at 35% through the
  post outscores one at 90%.
* **Verified:** 2026-12-02.

### L7.7 Link-spacing distance from existing links

* **Origin:** paper-inspired (Milne & Witten 2008).
* **What it does:** Penalizes sentences that already contain an internal or
  external link, or that sit within `min_sentence_gap` of an existing link,
  keeping links visually balanced across the post.
* **Sources:** David Milne and Ian H. Witten, *Learning to Link with
  Wikipedia*, ACM CIKM 2008 (https://doi.org/10.1145/1458082.1458150).
* **Clean-room note:** Computes token/sentence distance to nearest existing
  BBCode `[URL]` tag in Java.
* **Settings:** `sentence.min_link_gap_sentences` (default 2, limits 1 to
  5).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22.
  Prevents clustered links in one paragraph.
* **Tests:** a sentence 4 sentences away from an existing link outscores a
  sentence adjacent to an existing link.
* **Verified:** 2026-12-02.

### L7.8 Syntactic completeness and NP availability

* **Origin:** paper-inspired (Fader, Soderland & Etzioni 2011).
* **What it does:** Uses Apache OpenNLP POS tagging and chunking to verify
  that the candidate sentence is a complete declarative sentence containing
  at least one clean noun phrase of 3+ words (matching C9.6's minimum
  anchor length) suitable for L8 anchor selection.
* **Sources:** Anthony Fader, Stephen Soderland, and Oren Etzioni,
  *Identifying Relations for Open Information Extraction*, EMNLP 2011
  (https://aclanthology.org/D11-1142/).
* **Clean-room note:** OpenNLP noun-phrase availability check in Java.
* **Settings:** `sentence.min_words` (default 8, limits 5 to 15).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22.
  Prevents picking fragments where L8 cannot extract a natural anchor.
* **Tests:** a complete 14-word sentence with a 4-word noun phrase scores
  1.0; a 3-word fragment scores 0.0.
* **Verified:** 2026-12-02.

### L7.9 Elaboration-need cue scoring

* **Origin:** paper-inspired (Qu et al. 2018).
* **What it does:** Boosts sentences that introduce a concept, caveat, or
  sub-process briefly without explaining it in full (low local C2 claim
  count for that entity in the source post), matching the exact moment a
  reader wants to click through for a deeper explanation.
* **Sources:** Chen Qu et al., *Analyzing and Characterizing User Intent in
  Information-seeking Conversations*, ACM SIGIR 2018
  (https://doi.org/10.1145/3209978.3210124).
* **Clean-room note:** Combines local entity mention with low source-post
  claim depth in Java.
* **Settings:** `sentence.max_local_entity_claims` (default 1, limits 0 to
  2).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Targets sentences where the link adds genuine reader value.
* **Tests:** a sentence mentioning a concept without explaining it
  outscores a sentence that already gives the full explanation.
* **Verified:** 2026-12-02.

### L7.10 Document-framing sentence guard

* **Origin:** owner-designed (port of `v3-prompt.md` section 6 item 8 and
  `check_article.py` `DOC_FRAMING`).
* **What it does:** Rejects any candidate sentence that frames the linked
  page as a document ("explains", "covers", "breaks down", "walks through",
  "outlines", "details") so links remain part of the sentence's own argument.
* **Sources:** `v3-prompt.md` section 6 item 8; `check_article.py`
  (`DOC_FRAMING`).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** uses C9.6's framing-word list (can be extended, never
  shortened).
* **Weight:** none (rule).
* **Tests:** a sentence containing `"breaks down"` is rejected; a natural
  argumentative sentence passes.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l7.<number>` (for example `methods.l7.2`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), top-sentence score distributions, and L7.10 rejection counts.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for L7.1 to L7.9? Recommendation:
   approve them as starting points for the autotuner.
