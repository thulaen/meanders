# Family L1: candidate retrieval

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family generates the initial set of candidate destination pages for
internal linking across 60,000+ forum threads using OpenSearch (ADR-0009,
ADR-0052): ONNX learned sparse retrieval with exact/phrase filters (zero BM25,
Gap 243 / ADR-0097), dense HNSW vectors, binary-quantized first pass with full
1024-dimensional rescoring (NLP technique 12), hybrid fusion, and query/term
expansion (NLP technique 13).

All ten methods in this family are researched from primary patent and paper
sources (Appendix A step 2). Every method is implemented clean-room from the
published idea only. No claims, formulas, code, or wording are copied, and
this catalog never states that any search engine uses any patent. Patent
status is what Google Patents showed on 2026-12-02 and is not a legal
opinion.

## Weight balance (ADR-0017)

Every method in L1 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L1.1 | Learned sparse lexical candidate retrieval | Paper-inspired (Formal et al. 2021; ADR-0052) | 0.14 | 0.04 | 0.24 | 0.28 |
| L1.2 | Dense HNSW vector retrieval | Paper-inspired (Malkov & Yashunin 2020) | 0.14 | 0.04 | 0.24 | 0.28 |
| L1.3 | Binary-quantized first pass with full rescoring | Paper-inspired (Gong et al. 2013) | 0.12 | 0.04 | 0.22 | 0.26 |
| L1.4 | Reciprocal Rank Fusion (RRF) hybrid merge | Paper-inspired (Cormack et al. 2009) | 0.12 | 0.04 | 0.22 | 0.26 |
| L1.5 | Normalized linear hybrid score fusion | Paper-inspired (Bruch et al. 2023) | 0.08 | 0.03 | 0.16 | 0.20 |
| L1.6 | Pseudo-relevance feedback term expansion (RM3) | Paper-inspired (Lavrenko & Croft 2001) | 0.08 | 0.03 | 0.16 | 0.20 |
| L1.7 | Multi-term phrase synonym expansion | Patent-inspired (`US8321201B1`) | 0.07 | 0.02 | 0.14 | 0.18 |
| L1.8 | Multi-field title and heading boost retrieval | Paper-inspired (Formal et al. 2021; ADR-0052) | 0.09 | 0.03 | 0.18 | 0.22 |
| L1.9 | Chunk-level MaxP passage retrieval | Paper-inspired (Dai & Callan 2019) | 0.09 | 0.03 | 0.18 | 0.22 |
| L1.10 | Search Console query-bridge retrieval | Paper-inspired (Craswell & Szummer 2007) | 0.07 | 0.02 | 0.14 | 0.18 |

## Methods

### L1.1 Learned sparse lexical candidate retrieval

* **Origin:** paper-inspired (Formal et al. 2021; ADR-0052, Gap 243 / ADR-0097).
* **What it does:** Retrieves top-`k` candidate destination threads from
  OpenSearch using ONNX Learned Sparse Retrieval (`neural_sparse` /
  `rank_features`, doc-only inference-free mode on real-time paths and optional
  asymmetric mode in batch per ADR-0052) paired with exact/phrase/fuzzy filters
  (zero BM25), capturing exact model numbers, technical terms, and rare forum
  vocabulary that dense vectors can smooth over.
* **Sources:** Thibault Formal, Benjamin Piwowarski, and Stephane Clinchant,
  *SPLADE: Sparse Lexical and Expansion Model for First Stage Ranking*, ACM
  SIGIR 2021 (https://doi.org/10.1145/3404835.3463098).
* **Clean-room note:** Standard OpenSearch `neural_sparse` / `rank_features`
  query with exact/phrase filter clauses (zero BM25 scoring per ADR-0052); ONNX
  encoding runs strictly inside the `onnx` and `worker` containers (ADR-0075).
* **Settings:** `retrieval.sparse_top_k` (default 100, limits 20 to 300),
  `retrieval.sparse_min_weight` (default 0.05, limits 0.01 to 0.50).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Strong
  exact-term and learned-sparse recall baseline.
* **Tests:** a query containing a rare model number retrieves the exact
  matching thread in the top 5 with zero BM25 query clauses.
* **Verified:** 2026-12-04.

### L1.2 Dense HNSW vector retrieval

* **Origin:** paper-inspired (Malkov & Yashunin 2020).
* **What it does:** Encodes the source post's link-context query with
  `Qwen3-Embedding-0.6B` (instruction-aware, full 1024 dimensions, never
  truncated) and queries OpenSearch's HNSW k-NN index (ADR-0009) to retrieve
  semantically related destination threads.
* **Sources:** Yu A. Malkov and D. A. Yashunin, *Efficient and Robust
  Approximate Nearest Neighbor Search Using Hierarchical Navigable Small
  World Graphs*, IEEE TPAMI 2020
  (https://doi.org/10.1109/TPAMI.2018.2889473).
* **Clean-room note:** Uses OpenSearch's standard HNSW k-NN engine with
  configurable `ef_search` and candidate depth.
* **Settings:** `retrieval.dense_top_k` (default 100, limits 20 to 300),
  `retrieval.hnsw_ef_search` (default 128, limits 64 to 512).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Core
  semantic recall across paraphrased forum threads.
* **Tests:** a paraphrased query with zero shared content words retrieves
  the target thread in the top 10.
* **Verified:** 2026-12-02.

### L1.3 Binary-quantized first pass with full rescoring

* **Origin:** paper-inspired (Gong et al. 2013; brief NLP technique 12).
* **What it does:** Performs a fast first-pass nearest-neighbor search over
  1-bit binary-quantized 1024-dim vectors in OpenSearch (keeping RAM low
  within the 13 GB cap) to fetch an oversampled pool, then rescores that pool
  using full 1024-dimensional float vectors from disk/cache (never truncating
  dimensions).
* **Sources:** Yunchao Gong, Svetlana Lazebnik, Albert Gordo, and Florent
  Perronnin, *Iterative Quantization: A Procrustean Approach to Learning
  Binary Codes for Large-Scale Image Retrieval*, IEEE TPAMI 2013
  (https://doi.org/10.1109/TPAMI.2012.193).
* **Clean-room note:** Uses OpenSearch binary quantization for first-stage
  oversampling and exact float cosine rescoring in Java (SIMD Vector API).
* **Settings:** `retrieval.bq_oversample_factor` (default 4, limits 2 to
  10).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Delivers
  high dense recall at a fraction of the RAM footprint.
* **Tests:** achieves ≥95% recall@20 relative to exact float brute-force
  search on a 1,000-thread fixture while cutting index memory.
* **Verified:** 2026-12-02.

### L1.4 Reciprocal Rank Fusion (RRF) hybrid merge

* **Origin:** paper-inspired (Cormack, Clarke & Buettcher 2009).
* **What it does:** Merges ranked candidate lists from learned sparse (L1.1) and
  dense (L1.2/L1.3) retrieval using reciprocal rank fusion
  `sum(1 / (k + rank))`, producing a unified candidate ranking without
  needing to calibrate incompatible learned-sparse and cosine score scales.
* **Sources:** Gordon V. Cormack, Charles L. A. Clarke, and Stefan
  Buettcher, *Reciprocal Rank Fusion outperforms Condorcet and individual
  Rank Learning Methods*, ACM SIGIR 2009
  (https://doi.org/10.1145/1571941.1572114).
* **Clean-room note:** Standard rank-based fusion implemented cleanly in
  Java.
* **Settings:** `retrieval.rrf_k` (default 60, limits 10 to 100).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Robust
  scale-free hybrid baseline.
* **Tests:** a thread ranked top-3 in both learned-sparse and dense outranks a
  thread ranked #1 in only one list and absent from the other.
* **Verified:** 2026-12-02.

### L1.5 Normalized linear hybrid score fusion

* **Origin:** paper-inspired (Bruch et al. 2023).
* **What it does:** Min-max normalizes lexical and dense scores per query
  and computes a convex linear combination `alpha * dense + (1 - alpha) *
  lexical`, preserving score-magnitude gaps that rank-only RRF discards.
* **Sources:** Sebastian Bruch, Siyu Gai, and Amir Ingber, *An Analysis of
  Fusion Functions for Hybrid Retrieval*, ACM TOIS 2023
  (https://doi.org/10.1145/3596512).
* **Clean-room note:** Standard convex score fusion implemented in Java with
  safe zero-variance handling.
* **Settings:** `retrieval.hybrid_alpha` (default 0.60, limits 0.20 to
  0.85).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Complements RRF when one retriever has a high-confidence outlier match.
* **Tests:** handles single-result or constant-score lists without division
  by zero; respects `hybrid_alpha` weighting.
* **Verified:** 2026-12-02.

### L1.6 Pseudo-relevance feedback term expansion (RM3)

* **Origin:** paper-inspired (Lavrenko & Croft 2001; brief NLP technique
  13).
* **What it does:** Takes the top-`m` initial learned-sparse (L1.1) hits for a
  source post's query, extracts the highest-weight feedback terms from those
  hits, blends them with the original query terms, and runs a second
  learned-sparse + exact-term pass to recover relevant threads using adjacent
  forum terminology.
* **Sources:** Victor Lavrenko and W. Bruce Croft, *Relevance-Based
  Language Models*, ACM SIGIR 2001
  (https://doi.org/10.1145/383952.383972).
* **Clean-room note:** Standard RM3 interpolation implemented in Java over
  OpenSearch term vectors.
* **Settings:** `retrieval.rm3_fb_docs` (default 5, limits 3 to 15),
  `retrieval.rm3_fb_terms` (default 10, limits 5 to 25),
  `retrieval.rm3_orig_weight` (default 0.60, limits 0.40 to 0.85).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Bridges
  terminology gaps across older and newer forum threads.
* **Tests:** expands a short technical query with corpus feedback terms and
  improves recall on a held-out link fixture.
* **Verified:** 2026-12-02.

### L1.7 Multi-term phrase synonym expansion

* **Origin:** patent-inspired (`US8321201B1`; brief NLP technique 13).
* **What it does:** Expands multi-term query phrases with corpus-derived
  synonym phrases where component terms agree in meaning (for example
  expanding `"heat pump sizing"` with `"load calculation"` equivalents
  observed in Search Console and forum titles) to broaden lexical recall.
* **Sources:** Patent `US8321201B1`, *Identifying a synonym with N-gram
  agreement for a query phrase*, assignee Google LLC, filed 2011-03-17,
  granted 2012-11-27, status on 2026-12-02: Expired - Fee Related. Claims
  cover receiving a multi-term candidate synonym phrase and verifying
  term-level lexical or semantic agreement to update synonym mappings.
  (Read claims 1–3 on Google Patents; did not read claims 4–51 or the
  specification body.)
* **Clean-room note:** Uses the published idea of term-aligned phrase
  synonym expansion, implemented independently in Java from Meanders' own
  Search Console query clusters and embedding neighbors.
* **Settings:** `retrieval.synonym_max_expansions` (default 3, limits 1 to
  5).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Targeted
  synonym recall for multi-word forum concepts.
* **Tests:** expands a multi-word phrase with a verified synonym phrase and
  caps expansions at `synonym_max_expansions`.
* **Verified:** 2026-12-02.

### L1.8 Multi-field title and heading boost retrieval

* **Origin:** paper-inspired (Formal et al. 2021; ADR-0052, Gap 243 / ADR-0097).
* **What it does:** Applies multi-field learned-sparse and exact/phrase field
  weighting across thread title, H2 headings, forum tags, and body text in
  OpenSearch (zero BM25/BM25F per ADR-0052) so destination pages whose title or
  headings directly match the source context outrank pages with only a passing
  body mention.
* **Sources:** Thibault Formal, Benjamin Piwowarski, and Stephane Clinchant,
  *SPLADE: Sparse Lexical and Expansion Model for First Stage Ranking*, ACM
  SIGIR 2021 (https://doi.org/10.1145/3404835.3463098).
* **Clean-room note:** Standard multi-field OpenSearch `rank_features` /
  `neural_sparse` and exact-phrase query configuration with tunable field boosts
  and zero BM25 scoring (ADR-0052).
* **Settings:** `retrieval.boost_title` (default 3.0, limits 1.5 to 5.0),
  `retrieval.boost_headings` (default 2.0, limits 1.0 to 3.5),
  `retrieval.boost_tags` (default 1.5, limits 1.0 to 3.0).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. High
  precision for matching destination thread titles.
* **Tests:** a thread matching the query in its title outranks a thread with
  the same term count only in post #12.
* **Verified:** 2026-12-02.

### L1.9 Chunk-level MaxP passage retrieval

* **Origin:** paper-inspired (Dai & Callan 2019).
* **What it does:** Searches indexed 8k-token chunks (C20) of long forum
  threads in OpenSearch and aggregates each destination thread's retrieval
  score by its maximum-scoring chunk (MaxP), preventing relevant answers
  buried in long threads from being diluted by unrelated replies.
* **Sources:** Zhuyun Dai and Jamie Callan, *Deeper Text Understanding for
  IR with Contextual Neural Language Modeling*, ACM SIGIR 2019
  (https://doi.org/10.1145/3331184.3331303).
* **Clean-room note:** Standard MaxP chunk-to-document aggregation in Java
  over OpenSearch chunk hits.
* **Settings:** `retrieval.maxp_top_chunks` (default 200, limits 50 to 500).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Essential
  for long multi-page XenForo threads.
* **Tests:** a 50-post thread with one highly relevant chunk scores on par
  with a short focused thread.
* **Verified:** 2026-12-02.

### L1.10 Search Console query-bridge retrieval

* **Origin:** paper-inspired (Craswell & Szummer 2007).
* **What it does:** Uses first-party Search Console query-to-page pairs
  (C14) as a bipartite bridge: matches a source post's keyphrases against
  stored Search Console queries and retrieves the destination pages that
  earn impressions for those queries, surfacing strong link targets even
  when the source and destination use different wording.
* **Sources:** Nick Craswell and Martin Szummer, *Random Walks on the Click
  Graph*, ACM SIGIR 2007 (https://doi.org/10.1145/1277741.1277784).
* **Clean-room note:** Uses the published query-document bipartite bridge
  concept over Meanders' own stored Search Console history (no external
  search-engine click logs).
* **Settings:** `retrieval.gsc_bridge_min_impressions` (default 20, limits
  20 to 100).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Leverages
  first-party search demand directly inside candidate generation.
* **Tests:** retrieves a destination page whose Search Console queries match
  the source post's keyphrases even with low body-to-body lexical overlap.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l1.<number>` (for example `methods.l1.3`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), candidate counts returned, and overlap between lexical and dense
  candidate sets.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for L1.1 to L1.10? Recommendation:
   approve them as starting points for the autotuner.
