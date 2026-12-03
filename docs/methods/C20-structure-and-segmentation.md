# Family C20: structure and segmentation

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family splits long forum posts and threads at topic shifts, chunks long
posts for 8k-token embedding and retrieval (L1.9), and extracts clean
snippets for the XenForo add-on's ACP suggestion view. It is the primary
home of NLP techniques 7 (semantic segmentation), 8 (late chunking), and 21
(extractive snippets).

All ten methods in this family are researched from primary peer-reviewed
papers (Appendix A step 2). Every method is implemented clean-room in Java
from the published idea only, with no copied code or wording.

## Weight balance (ADR-0017)

Every method in C20 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C20.1 | Lexical cohesion topic-shift segmentation | Paper-inspired (Hearst 1997) | 0.10 | 0.03 | 0.18 | 0.22 |
| C20.2 | Embedding-similarity boundary detection | Paper-inspired (Choi 2000) | 0.12 | 0.04 | 0.22 | 0.26 |
| C20.3 | Topic-model shift segmentation | Paper-inspired (Riedl & Biemann 2012) | 0.08 | 0.03 | 0.16 | 0.20 |
| C20.4 | Discourse-aware paragraph boundary scoring | Paper-inspired (Koshorek et al. 2018) | 0.08 | 0.03 | 0.16 | 0.20 |
| C20.5 | Overlapping passage window chunking | Paper-inspired (Callan 1994) | 0.10 | 0.03 | 0.18 | 0.22 |
| C20.6 | Late chunking over 8k-token context | Paper-inspired (Günther et al. 2024) | 0.14 | 0.04 | 0.24 | 0.28 |
| C20.7 | Heading- and BBCode-aware structural splitting | Paper-inspired (Callan 1994) | 0.10 | 0.03 | 0.18 | 0.22 |
| C20.8 | Graph-centrality extractive snippet (LexRank) | Paper-inspired (Erkan & Radev 2004) | 0.10 | 0.03 | 0.18 | 0.22 |
| C20.9 | Query-biased fast snippet extraction | Paper-inspired (Turpin et al. 2007) | 0.10 | 0.03 | 0.18 | 0.22 |
| C20.10 | Diversity-aware snippet selection (MMR) | Paper-inspired (Carbonell & Goldstein 1998) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### C20.1 Lexical cohesion topic-shift segmentation

* **Origin:** paper-inspired (Hearst 1997; brief NLP technique 7).
* **What it does:** Slides adjacent token blocks across a long forum post
  and computes lexical cosine similarity between neighboring blocks, placing
  segment boundaries at local depth valleys where vocabulary shifts to a new
  subtopic.
* **Sources:** Marti A. Hearst, *TextTiling: Segmenting Text into
  Multi-paragraph Subtopic Passages*, Computational Linguistics 1997
  (https://aclanthology.org/J97-1003/).
* **Clean-room note:** Uses the published sliding-block lexical cohesion
  concept, implemented independently in Java over Apache Lucene tokenizers
  (ADR-0025).
* **Settings:** `segmentation.block_sentences` (default 3, limits 2 to 6),
  `segmentation.depth_threshold_std` (default 1.0, limits 0.5 to 2.0).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Fast
  lexical baseline for splitting long forum posts.
* **Tests:** a two-topic concatenated post places a split boundary within
  one sentence of the topic transition.
* **Verified:** 2026-12-02.

### C20.2 Embedding-similarity boundary detection

* **Origin:** paper-inspired (Choi 2000; brief NLP technique 7).
* **What it does:** Computes pairwise cosine similarity across sentence
  embeddings (`Qwen3-Embedding-0.6B`) in a long post, applies rank-matrix
  smoothing, and splits at points where adjacent-sentence semantic cohesion
  drops sharply.
* **Sources:** Freddy Y. Y. Choi, *Advances in domain independent linear
  text segmentation*, NAACL 2000
  (https://aclanthology.org/A00-2004/).
* **Clean-room note:** Uses the published rank-matrix divisive segmentation
  idea, adapted in Java to dense sentence embeddings instead of lexical
  vectors.
* **Settings:** `segmentation.min_segment_sentences` (default 3, limits 2
  to 8), `segmentation.semantic_drop_threshold` (default 0.25, limits 0.10
  to 0.50).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Catches
  topic shifts even when vocabulary partially overlaps.
* **Tests:** detects a semantic shift between two paragraphs sharing general
  domain nouns.
* **Verified:** 2026-12-02.

### C20.3 Topic-model shift segmentation

* **Origin:** paper-inspired (Riedl & Biemann 2012; brief NLP technique 7).
* **What it does:** Assigns topic-cluster distributions (from C4) to each
  paragraph of a long thread and places segment boundaries where the
  dominant topic distribution shifts between consecutive paragraphs.
* **Sources:** Martin Riedl and Chris Biemann, *TopicTiling: A Text
  Segmentation Algorithm based on LDA*, ACL Student Research Workshop 2012
  (https://aclanthology.org/W12-3307/).
* **Clean-room note:** Uses the published topic-distribution boundary idea,
  consuming Meanders' embedding-based topic clusters (C4) instead of LDA.
* **Settings:** `segmentation.topic_shift_min_jsd` (default 0.30, limits
  0.15 to 0.60).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Aligns
  long-post segments with the site's topic map.
* **Tests:** splits a multi-topic thread where consecutive replies switch
  between two C4 topic clusters.
* **Verified:** 2026-12-02.

### C20.4 Discourse-aware paragraph boundary scoring

* **Origin:** paper-inspired (Koshorek et al. 2018).
* **What it does:** Scores each paragraph break as a likely section boundary
  using structural and lexical cues (heading transitions, discourse markers,
  entity-set reset from C3, and sentence-length shifts) to refine raw
  segmentation splits.
* **Sources:** Omri Koshorek et al., *Text Segmentation as a Supervised
  Learning Task*, NAACL 2018
  (https://aclanthology.org/N18-2075/).
* **Clean-room note:** Uses the published boundary-classification framing,
  implemented independently in Java with Tribuo over paragraph-transition
  features.
* **Settings:** `segmentation.boundary_min_prob` (default 0.55, limits 0.35
  to 0.80).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  splitting mid-argument across short forum paragraphs.
* **Tests:** preserves an intact 3-paragraph explanation while splitting at a
  clear topic reset.
* **Verified:** 2026-12-02.

### C20.5 Overlapping passage window chunking

* **Origin:** paper-inspired (Callan 1994).
* **What it does:** Packs segmented spans into bounded token chunks (up to
  the 8k-token limit in the handoff brief, or smaller retrieval passages)
  with configurable sentence overlap between adjacent chunks so facts
  straddling a boundary are never severed.
* **Sources:** James P. Callan, *Passage-Level Evidence in Document
  Retrieval*, ACM SIGIR 1994
  (https://doi.org/10.1145/188490.188589).
* **Clean-room note:** Standard overlapping passage-window construction in
  Java aligned to sentence boundaries (Apache OpenNLP).
* **Settings:** `chunking.max_tokens` (owned by part 2 and indexed in part 27;
  ADR-0090), `chunking.overlap_sentences` (default 2, limits 1 to 5).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
  Guarantees clean bounded inputs for embedding and OpenSearch indexing.
* **Tests:** a 12,000-token post splits into overlapping chunks each at most
  `chunking.max_tokens` without cutting mid-sentence.
* **Verified:** 2026-12-02.

### C20.6 Late chunking over 8k-token context

* **Origin:** paper-inspired (Günther et al. 2024; brief NLP technique 8).
* **What it does:** Feeds an entire post (up to 8k tokens) through
  `Qwen3-Embedding-0.6B` first so token representations carry full-document
  context (resolving pronouns and implicit subjects), then mean-pools token
  representations per chunk boundary (from C20.1–C20.5) to produce full
  1024-dimensional chunk embeddings stored in OpenSearch (ADR-0009).
* **Sources:** Michael Günther et al., *Late Chunking: Contextual Chunk
  Embeddings Using Long-Context Embedding Models*, arXiv 2024
  (https://arxiv.org/abs/2409.04701).
* **Clean-room note:** Uses the published embed-then-pool late chunking
  method, executed against Meanders' local `llama.cpp` server with chunk
  span offsets tracked in Java.
* **Settings:** `chunking.late_chunk_target_tokens` (default 512, limits
  256 to 2048).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Highest
  weight in C20 because it preserves cross-chunk anaphora and context in
  dense retrieval (L1.9).
* **Tests:** a chunk referring to "the unit" retains high cosine similarity
  to the product named in chunk 1.
* **Verified:** 2026-12-02.

### C20.7 Heading- and BBCode-aware structural splitting

* **Origin:** paper-inspired (Callan 1994).
* **What it does:** Parses XenForo BBCode and Markdown structure (`[QUOTE]`,
  `[CODE]`, headings, post boundaries) so chunking never splits inside a
  code block or quote, and attaches each chunk's parent thread title and
  nearest heading as structural metadata.
* **Sources:** James P. Callan, *Passage-Level Evidence in Document
  Retrieval*, ACM SIGIR 1994
  (https://doi.org/10.1145/188490.188589).
* **Clean-room note:** Independently designed XenForo BBCode/Markdown
  structural splitter in Java (fuzz-tested with Jazzer per ADR-0025).
* **Settings:** `chunking.preserve_code_blocks` (default true).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  forum markup intact across chunk boundaries.
* **Tests:** a post containing a 40-line `[CODE]` block keeps the entire
  block inside a single chunk.
* **Verified:** 2026-12-02.

### C20.8 Graph-centrality extractive snippet (LexRank)

* **Origin:** paper-inspired (Erkan & Radev 2004; brief NLP technique 21).
* **What it does:** Builds an intra-document sentence similarity graph and
  computes eigenvector centrality (LexRank) to select the most
  representative 1–2 sentences of a destination page as its preview snippet
  in the XenForo add-on's ACP suggestion queue.
* **Sources:** Güneş Erkan and Dragomir R. Radev, *LexRank: Graph-based
  Lexical Centrality as Salience in Text Summarization*, JAIR 2004
  (https://doi.org/10.1613/jair.1523).
* **Clean-room note:** Standard LexRank power-iteration implemented in Java
  over sentence TF-IDF/embedding cosine similarity.
* **Settings:** `snippets.max_chars` (default 240, limits 120 to 400).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Produces
  clean, readable destination summaries for the owner's ACP review.
* **Tests:** extracts the central summary sentence from a 10-sentence post
  within `max_chars`.
* **Verified:** 2026-12-02.

### C20.9 Query-biased fast snippet extraction

* **Origin:** paper-inspired (Turpin et al. 2007; brief NLP technique 21).
* **What it does:** Extracts a compact, highlighted context window around
  the target anchor sentence in a source post (and the matching answer
  passage in a destination post) for the XenForo add-on's ACP view, scoring
  candidate sentences by term overlap and proximity to the anchor.
* **Sources:** Andrew Turpin, Yohannes Tsegay, David Hawking, and Hugh E.
  Williams, *Fast Generation of Result Snippets in Web Search*, ACM SIGIR
  2007 (https://doi.org/10.1145/1277741.1277766).
* **Clean-room note:** Uses the published query-biased window-scoring
  concept, implemented independently in Java over normalized post sentences.
* **Settings:** `snippets.context_sentences` (default 1, limits 1 to 2).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Gives
  the owner immediate visual context when accepting or rejecting a link.
* **Tests:** returns the anchor sentence with its immediate surrounding
  context and highlights the anchor span.
* **Verified:** 2026-12-02.

### C20.10 Diversity-aware snippet selection (MMR)

* **Origin:** paper-inspired (Carbonell & Goldstein 1998; brief NLP
  technique 21).
* **What it does:** When a multi-sentence snippet is needed for a long
  thread, applies Maximal Marginal Relevance (MMR) to balance sentence
  relevance against redundancy so the preview does not repeat two nearly
  identical sentences.
* **Sources:** Jaime Carbonell and Jade Goldstein, *The Use of MMR,
  Diversity-Based Reranking for Reordering Documents and Producing
  Summaries*, ACM SIGIR 1998 (https://doi.org/10.1145/290941.291025).
* **Clean-room note:** Standard greedy MMR selection implemented cleanly in
  Java.
* **Settings:** `snippets.mmr_lambda` (default 0.70, limits 0.40 to 0.90).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Keeps
  multi-sentence snippets concise and non-repetitive.
* **Tests:** given two near-duplicate top sentences and a distinct third
  sentence, MMR selects one of the duplicates plus the distinct sentence.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c20.<number>` (for example
  `methods.c20.6`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), chunk counts and token-length distributions per post, and
  snippet truncation rates.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for C20.1 to C20.10? Recommendation:
   approve them as starting points for the autotuner.
