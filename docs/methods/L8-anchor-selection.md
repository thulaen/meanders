# Family L8: anchor selection

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0096)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family selects the best natural anchor text from words already present
in the source sentence chosen by L7 (never rewriting or inventing text in
existing forum posts), balancing destination relevance, information scent,
and compatibility with L9's anchor-diversity rules. It is the primary home
of NLP technique 19 (anchor selection from words already in that sentence).

Eight methods in this family are researched from primary peer-reviewed
papers (Appendix A step 4), and two (L8.7, L8.10) connect to the plugin's
anchor-style and generic-anchor rules. Every researched method is
implemented clean-room in Java from the published idea only.

## Weight balance (ADR-0017)

L8.10 is a rule (`Weight: none (rule)`). The nine scoring methods
(L8.1–L8.9) each have a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across the nine scoring methods; no method
can be set to zero or switched off by an agent or meta-algorithm (only the
owner may disable a method for safety via M1.10). Starting weights are
proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L8.1 | Noun-phrase span extraction | Paper-inspired (Fader et al. 2011) | 0.14 | 0.04 | 0.24 | 0.28 |
| L8.2 | Entity-grounded span prioritization | Paper-inspired (Milne & Witten 2008) | 0.14 | 0.04 | 0.24 | 0.28 |
| L8.3 | Anchor-to-destination dense semantic match | Paper-inspired (Reimers & Gurevych 2019) | 0.15 | 0.05 | 0.26 | 0.30 |
| L8.4 | Lexical overlap with destination title and best search | Paper-inspired (Eiron & McCurley 2003) | 0.11 | 0.04 | 0.20 | 0.24 |
| L8.5 | Corpus keyphraseness and linkability prior | Paper-inspired (Mihalcea & Csomai 2007) | 0.10 | 0.03 | 0.18 | 0.22 |
| L8.6 | Anchor length and boundary cleanliness | Paper-inspired (Craswell et al. 2001) | 0.10 | 0.03 | 0.18 | 0.22 |
| L8.7 | Target-style fit for anchor rotation | Owner-designed (bridge to L9.2) | 0.09 | 0.03 | 0.18 | 0.22 |
| L8.8 | Information-scent clarity score | Paper-inspired (Pirolli & Card 1999) | 0.09 | 0.03 | 0.18 | 0.22 |
| L8.9 | Historical owner-edit acceptance prior | Paper-inspired (Joachims 2002) | 0.08 | 0.03 | 0.16 | 0.20 |
| L8.10 | Minimum-length and non-generic anchor guard | Owner-designed (`v3-prompt.md` section 6) | none (rule) | — | — | — |

## Methods

### L8.1 Noun-phrase span extraction

* **Origin:** paper-inspired (Fader, Soderland & Etzioni 2011; brief NLP
  technique 19).
* **What it does:** Extracts contiguous noun-phrase and verb-object phrase
  candidates verbatim from the selected L7 sentence using Apache OpenNLP
  chunking, ensuring every candidate anchor consists solely of words already
  in the sentence.
* **Sources:** Anthony Fader, Stephen Soderland, and Oren Etzioni,
  *Identifying Relations for Open Information Extraction*, EMNLP 2011
  (https://aclanthology.org/D11-1142/).
* **Clean-room note:** OpenNLP syntactic chunk extraction in Java over the
  exact character offsets of the source sentence.
* **Settings:** `anchor.max_candidate_words` (default 8, limits 4 to 12).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28.
  Generates grammatically intact candidate spans.
* **Tests:** extracts `"heat pump running costs"` as a valid contiguous
  noun phrase from a sentence without altering any character.
* **Verified:** 2026-12-02.

### L8.2 Entity-grounded span prioritization

* **Origin:** paper-inspired (Milne & Witten 2008; brief NLP technique 19).
* **What it does:** Boosts candidate spans that cover or include the
  destination page's primary entity (C3.6) or a resolved coreference span,
  anchoring the link directly on the concept the destination explains.
* **Sources:** David Milne and Ian H. Witten, *Learning to Link with
  Wikipedia*, ACM CIKM 2008 (https://doi.org/10.1145/1458082.1458150).
* **Clean-room note:** Checks span overlap against C3.1/C3.6 entity
  offsets in Java.
* **Settings:** `anchor.entity_overlap_boost` (default 1.0, limits 0.5 to
  2.0).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Keeps
  anchors tightly tied to the destination's core subject.
* **Tests:** a span containing the destination's primary entity outscores
  a generic surrounding clause.
* **Verified:** 2026-12-02.

### L8.3 Anchor-to-destination dense semantic match

* **Origin:** paper-inspired (Reimers & Gurevych 2019).
* **What it does:** Scores cosine similarity between each candidate anchor
  span's `Qwen3-Embedding-0.6B` vector and the destination page's title and
  best search (C14.3) vector so descriptive anchors that share few exact
  words still match strongly.
* **Sources:** Nils Reimers and Iryna Gurevych, *Sentence-BERT*, EMNLP 2019
  (https://aclanthology.org/D19-1410/).
* **Clean-room note:** Bi-encoder cosine similarity in Java over local
  `llama.cpp` embeddings.
* **Settings:** `anchor.min_dense_cosine` (default 0.50, limits 0.30 to
  0.80).
* **Weight:** start 0.15, floor 0.05, ceiling 0.26, share cap 0.30.
  Highest single weight because it enables natural descriptive anchors.
* **Tests:** a descriptive phrase semantically matching the destination's
  topic scores high even with zero shared nouns.
* **Verified:** 2026-12-02.

### L8.4 Lexical overlap with destination title and best search

* **Origin:** paper-inspired (Eiron & McCurley 2003).
* **What it does:** Scores normalized token overlap between the candidate
  anchor span and the destination page's title and best search (C14.3),
  rewarding clear, unambiguous lexical alignment when appropriate for L9.
* **Sources:** Nadav Eiron and Kevin S. McCurley, *Analysis of Anchor Text
  for Web Search*, ACM SIGIR 2003
  (https://doi.org/10.1145/860435.860550).
* **Clean-room note:** Computes Lucene-tokenized Jaccard/Dice overlap in
  Java (ADR-0025).
* **Settings:** `anchor.lexical_overlap_cap` (default 1.0, limits 0.5 to
  1.0).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24.
  Strong clarity signal for close and partial anchors.
* **Tests:** a span sharing key terms with the destination title outscores
  an unrelated span.
* **Verified:** 2026-12-02.

### L8.5 Corpus keyphraseness and linkability prior

* **Origin:** paper-inspired (Mihalcea & Csomai 2007).
* **What it does:** Scores how often the candidate phrase appears as a
  meaningful topical keyphrase (C4.1) across the forum corpus rather than
  conversational filler.
* **Sources:** Rada Mihalcea and Andras Csomai, *Wikify!: Linking Documents
  to Encyclopedic Knowledge*, ACM CIKM 2007
  (https://doi.org/10.1145/1321440.1321475).
* **Clean-room note:** Computes corpus keyphrase-frequency ratio in Java
  over C4.1 outputs.
* **Settings:** `anchor.min_keyphraseness` (default 0.05, limits 0.01 to
  0.30).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
  Prevents selecting awkward conversational fragments as anchors.
* **Tests:** a recognized domain phrase outscores a filler phrase like
  `"the main thing here"`.
* **Verified:** 2026-12-02.

### L8.6 Anchor length and boundary cleanliness

* **Origin:** paper-inspired (Craswell, Hawking & Robertson 2001).
* **What it does:** Scores candidate spans higher when they fall in the
  natural 3-to-7 word sweet spot and start/end cleanly on content words
  (stripping leading/trailing conjunctions, stray prepositions, and outer
  punctuation). Under ADR-0096 (Gaps 98 and 144), L8.6 enforces exact
  phrase-boundary cleanliness (never splitting inside hyphenated compounds,
  possessives, or multi-word units) and emits exact `\n`-normalized UTF-8
  byte offsets verified against the literal anchor substring so Java and PHP
  never drift on emojis or accented text.
* **Sources:** Nick Craswell, David Hawking, and Stephen Robertson,
  *Effective Site Finding using Link Anchor Information*, ACM SIGIR 2001
  (https://doi.org/10.1145/383952.383999).
* **Clean-room note:** Deterministic POS-boundary trimmer and length-curve
  scorer in Java.
* **Settings:** `anchor.preferred_min_words` (default 3, limits 3 to 4),
  `anchor.preferred_max_words` (default 7, limits 5 to 10),
  `anchor.enforce_phrase_boundaries` (default true, fixed true per ADR-0096).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  suggested anchors tidy so the owner rarely needs to edit them in the ACP.
* **Tests:** `"seasonal heat pump efficiency"` scores higher than
  `"and the seasonal heat pump efficiency,"`; a span splitting a hyphenated
  compound or possessive is rejected; an emoji-bearing post with CRLF line
  endings normalizes to `\n` and emits exact UTF-8 byte offsets matching PHP
  substring extraction.
* **Verified:** 2026-12-03.

### L8.7 Target-style fit for anchor rotation

* **Origin:** owner-designed (bridge to L9.2 three-style anchor rotation).
* **What it does:** Scores candidate spans by how well they match the next
  anchor style (`close`, `partial`, or `descriptive`) requested by L9.2 for
  the destination page (respecting L9.3's 30-day close-anchor cap).
* **Sources:** `autopilot.md` section 11; L9.2.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none beyond L9.2 and L9.3.
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22.
  Steers anchor selection toward balanced site-wide anchor profiles.
* **Tests:** when L9.2 requests a `descriptive` anchor, a descriptive span
  outscores a `close`-match span.
* **Verified:** 2026-12-02.

### L8.8 Information-scent clarity score

* **Origin:** paper-inspired (Pirolli & Card 1999).
* **What it does:** Scores whether the candidate span communicates a clear
  promise to a skimming reader on its own (high content-word ratio, no
  ambiguous pronouns like `"it"` or `"this"` as the head word).
* **Sources:** Peter Pirolli and Stuart Card, *Information Foraging*,
  Psychological Review 1999 (https://doi.org/10.1037/0033-295X.106.4.643).
* **Clean-room note:** Content-word and pronoun-head ratio scorer in Java
  over OpenNLP POS tags.
* **Settings:** `anchor.min_content_word_ratio` (default 0.50, limits 0.35
  to 0.75).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22.
  Improves click-through and accessibility (WCAG 2.2 AA link purpose).
* **Tests:** `"how to bleed a radiator"` scores high; `"doing it this way"`
  scores low.
* **Verified:** 2026-12-02.

### L8.9 Historical owner-edit acceptance prior

* **Origin:** paper-inspired (Joachims 2002).
* **What it does:** Uses past XenForo add-on accept, edit, and reject
  decisions (L18) to score candidate anchor POS patterns and lengths that
  the owner historically accepts without manual editing.
* **Sources:** Thorsten Joachims, *Optimizing Search Engines using
  Clickthrough Data*, ACM KDD 2002
  (https://doi.org/10.1145/775047.775067).
* **Clean-room note:** Lightweight Tribuo pairwise preference model trained
  on owner accept/edit logs in Java.
* **Settings:** `anchor.feedback_min_samples` (default 25, limits 10 to
  100).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Adapts anchor style directly to the owner's editorial taste.
* **Tests:** falls back to neutral 0.50 before `feedback_min_samples`
  decisions exist; boosts accepted POS patterns once trained.
* **Verified:** 2026-12-02.

### L8.10 Minimum-length and non-generic anchor guard

* **Origin:** owner-designed (port of `v3-prompt.md` section 6 item 8 and
  `check_article.py` `GENERIC_ANCHORS`).
* **What it does:** Rejects any candidate anchor shorter than 3 words or
  matching the generic-anchor list (`"click here"`, `"this guide"`, `"read
  more"`, `"this article"`, `"here"`, `"this post"`, `"learn more"`), and
  rejects any anchor that violates L9.1 (duplicate for destination) or L9.4
  (matches article's own target search).
* **Sources:** `v3-prompt.md` section 6 item 8; `check_article.py`
  (`GENERIC_ANCHORS`).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** uses `article.min_anchor_words` (owned by C9 / C9.6; Gap 245 /
  ADR-0097) and C9.6's generic-anchor list (can be extended, never shortened).
* **Weight:** none (rule).
* **Tests:** `"read more"` and `"heat pump"` (2 words) fail; `"heat pump
  sizing guide"` passes.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l8.<number>` (for example `methods.l8.3`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), owner edit-rate on suggested anchors, and L8.10 rejection counts.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for L8.1 to L8.9? Recommendation:
   approve them as starting points for the autotuner.
