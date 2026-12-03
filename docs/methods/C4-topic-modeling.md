# Family C4: topic modeling and clustering

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family extracts keyphrases from forum posts, groups pages and Search
Console queries into coherent topic clusters, generates human-readable topic
labels, maps subtopics into hierarchies, and tracks topic drift over time.
It is the primary home of NLP techniques 5 (embedding-based keyphrase
extraction) and 6 (embedding-based topic modeling).

All ten methods in this family are researched from primary peer-reviewed
papers (Appendix A step 3). Every method is implemented clean-room in Java
(using Smile per ADR-0021, Apache Lucene per ADR-0025, and
`Qwen3-Embedding-0.6B` via OpenSearch per ADR-0009) from the published idea
only, with no copied code or wording.

## Weight balance (ADR-0017)

Every method in C4 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C4.1 | Embedding-based keyphrase extraction | Paper-inspired (Bennani-Smires et al. 2018) | 0.12 | 0.04 | 0.22 | 0.26 |
| C4.2 | Diversity-filtered keyphrase selection (MMR) | Paper-inspired (Carbonell & Goldstein 1998) | 0.08 | 0.03 | 0.16 | 0.20 |
| C4.3 | Position-biased graph keyphrase extraction | Paper-inspired (Florescu & Caragea 2017) | 0.08 | 0.03 | 0.16 | 0.20 |
| C4.4 | Manifold dimensionality reduction (UMAP) | Paper-inspired (McInnes et al. 2018) | 0.10 | 0.03 | 0.18 | 0.22 |
| C4.5 | Density-based topic clustering (HDBSCAN) | Paper-inspired (Campello et al. 2013) | 0.14 | 0.04 | 0.24 | 0.28 |
| C4.6 | Class-based TF-IDF topic labeling | Paper-inspired (Grootendorst 2022) | 0.12 | 0.04 | 0.22 | 0.26 |
| C4.7 | Hierarchical topic tree construction | Paper-inspired (Grootendorst 2022) | 0.09 | 0.03 | 0.18 | 0.22 |
| C4.8 | Query-to-topic cluster assignment | Paper-inspired (Angelov 2020) | 0.10 | 0.03 | 0.18 | 0.22 |
| C4.9 | Temporal topic drift tracking | Paper-inspired (Blei & Lafferty 2006) | 0.09 | 0.03 | 0.18 | 0.22 |
| C4.10 | Topic coherence evaluation (NPMI) | Paper-inspired (Röder et al. 2015) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### C4.1 Embedding-based keyphrase extraction

* **Origin:** paper-inspired (Bennani-Smires et al. 2018; brief NLP
  technique 5).
* **What it does:** Extracts candidate noun phrases via Apache OpenNLP
  chunking, embeds each candidate and the full document with
  `Qwen3-Embedding-0.6B`, and ranks candidates by cosine similarity to the
  document embedding.
* **Sources:** Kamil Bennani-Smires et al., *Simple Unsupervised Keyphrase
  Extraction using Sentence Embeddings*, CoNLL 2018
  (https://aclanthology.org/K18-1022/).
* **Clean-room note:** Uses the published document-to-phrase embedding
  similarity concept, implemented independently in Java over OpenNLP noun
  chunks and Meanders' local `llama.cpp` server.
* **Settings:** `topics.keyphrase_top_n` (default 10, limits 3 to 20).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Primary
  keyphrase extractor feeding L1.10 and C11.6.
* **Tests:** extracts the central technical phrases of a post in the top 5
  and ignores generic stopwords.
* **Verified:** 2026-12-02.

### C4.2 Diversity-filtered keyphrase selection (MMR)

* **Origin:** paper-inspired (Bennani-Smires et al. 2018; Carbonell &
  Goldstein 1998).
* **What it does:** Re-ranks C4.1's candidate keyphrases using Maximal
  Marginal Relevance (MMR) so the final keyphrase set covers distinct
  facets of the post instead of repeating overlapping variants of one phrase.
* **Sources:** Jaime Carbonell and Jade Goldstein, *The Use of MMR*, ACM
  SIGIR 1998 (https://doi.org/10.1145/290941.291025).
* **Clean-room note:** Standard greedy MMR reranking over C4.1 embeddings
  in Java.
* **Settings:** `topics.keyphrase_mmr_lambda` (default 0.65, limits 0.30 to
  0.90).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Keeps
  extracted keyphrase lists diverse and non-redundant.
* **Tests:** given two near-identical top phrases and a distinct third
  phrase, selects one of the duplicates plus the distinct phrase.
* **Verified:** 2026-12-02.

### C4.3 Position-biased graph keyphrase extraction

* **Origin:** paper-inspired (Florescu & Caragea 2017).
* **What it does:** Builds a word co-occurrence graph over a post and runs
  position-biased PageRank weighting words by the inverse of their earliest
  position (favoring H1 and opening-paragraph terms) to score keyphrases
  without requiring GPU or embedding calls.
* **Sources:** Corina Florescu and Cornelia Caragea, *PositionRank: An
  Unsupervised Approach to Keyphrase Extraction from Scholarly Documents*,
  ACL 2017 (https://aclanthology.org/P17-1102/).
* **Clean-room note:** Standard position-biased PageRank over a sliding
  token window implemented cleanly in Java.
* **Settings:** `topics.positionrank_window` (default 5, limits 2 to 10).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Fast
  CPU lexical complement to C4.1.
* **Tests:** a keyphrase introduced in the H1 and opening paragraph
  outranks a phrase appearing only in the final paragraph.
* **Verified:** 2026-12-02.

### C4.4 Manifold dimensionality reduction (UMAP)

* **Origin:** paper-inspired (McInnes, Healy & Melville 2018; brief NLP
  technique 6).
* **What it does:** Projects full 1024-dimensional `Qwen3-Embedding-0.6B`
  vectors into a temporary low-dimensional space using Smile's UMAP
  implementation (ADR-0021) solely as an input to density clustering (C4.5).
  Stored vectors in OpenSearch remain full 1024 dimensions and are never
  truncated (handoff brief).
* **Sources:** Leland McInnes, John Healy, and James Melville, *UMAP:
  Uniform Manifold Approximation and Projection for Dimension Reduction*,
  arXiv 2018 (https://arxiv.org/abs/1802.03426).
* **Clean-room note:** Uses Smile's Java UMAP library in an overnight batch
  job within the memory cap (`resources.cap_gb`, part 34).
* **Settings:** `topics.umap_neighbors` (default 15, limits 5 to 50),
  `topics.umap_components` (default 10, limits 5 to 25).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Makes
  density clustering tractable on 60,000+ thread vectors.
* **Tests:** reduces a 500-vector fixture to 10 dimensions while preserving
  nearest-neighbor cluster structure.
* **Verified:** 2026-12-02.

### C4.5 Density-based topic clustering (HDBSCAN)

* **Origin:** paper-inspired (Campello, Moulavi & Sander 2013; brief NLP
  technique 6).
* **What it does:** Clusters reduced page embeddings from C4.4 into
  variable-density topic clusters without forcing a fixed cluster count `k`,
  labeling isolated off-topic threads as noise (`cluster = -1`) rather than
  contaminating real topic clusters.
* **Sources:** Ricardo J. G. B. Campello, Davoud Moulavi, and Joerg Sander,
  *Density-Based Clustering Based on Hierarchical Density Estimates*, PAKDD
  2013 (https://doi.org/10.1007/978-3-642-37456-2_14).
* **Clean-room note:** Uses Smile/Java hierarchical density clustering in
  overnight batch runs with configurable minimum cluster size.
* **Settings:** `topics.min_cluster_size` (default 15, limits 5 to 100).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Core
  clustering engine for the site's topic map.
* **Tests:** separates three synthetic dense clusters and marks isolated
  outlier points as noise.
* **Verified:** 2026-12-02.

### C4.6 Class-based TF-IDF topic labeling

* **Origin:** paper-inspired (Grootendorst 2022; brief NLP technique 6).
* **What it does:** Concatenates all documents inside each C4.5 cluster into
  one class document and computes class-based TF-IDF over Apache Lucene
  tokens (ADR-0025) to extract the top distinctive terms and form a clear,
  human-readable topic label.
* **Sources:** Maarten Grootendorst, *BERTopic: Neural topic modeling with
  a class-based TF-IDF procedure*, arXiv 2022
  (https://arxiv.org/abs/2203.05794).
* **Clean-room note:** Implements the published class-level TF-IDF weighting
  independently in Java over Lucene term frequencies.
* **Settings:** `topics.label_top_terms` (default 5, limits 3 to 10).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Produces
  transparent labels for the dashboard's topic-groups view.
* **Tests:** a cluster of heat-pump threads produces a label containing
  domain-specific terms rather than generic forum words.
* **Verified:** 2026-12-02.

### C4.7 Hierarchical topic tree construction

* **Origin:** paper-inspired (Grootendorst 2022).
* **What it does:** Merges fine-grained C4.5 clusters bottom-up by centroid
  cosine similarity into a topic hierarchy so subtopics roll up cleanly
  under the owner's configured top-level topic groups (C19.1).
* **Sources:** Maarten Grootendorst, *BERTopic*, arXiv 2022
  (https://arxiv.org/abs/2203.05794).
* **Clean-room note:** Standard agglomerative centroid linkage in Java over
  C4.5 cluster centroids.
* **Settings:** `topics.hierarchy_merge_cosine` (default 0.78, limits 0.60
  to 0.92).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Bridges
  fine-grained clusters and C19's top-level topic groups.
* **Tests:** two closely related sub-clusters merge under one parent node
  while unrelated clusters stay separate.
* **Verified:** 2026-12-02.

### C4.8 Query-to-topic cluster assignment

* **Origin:** paper-inspired (Angelov 2020).
* **What it does:** Embeds Search Console queries with `Qwen3-Embedding-0.6B`
  and assigns each query to its nearest C4.5 topic cluster centroid in
  OpenSearch (ADR-0009), grouping search demand directly into topic clusters
  for C13 opportunity discovery.
* **Sources:** Dimo Angelov, *Top2Vec: Distributed Representations of
  Topics*, arXiv 2020 (https://arxiv.org/abs/2008.09470).
* **Clean-room note:** Uses joint document-and-query embedding space
  assignment in Java over OpenSearch centroids.
* **Settings:** `topics.query_assign_min_cosine` (default 0.55, limits 0.35
  to 0.80).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Connects
  Search Console demand to forum topic clusters.
* **Tests:** assigns a query to the matching topic cluster; leaves an
  unrelated query unassigned below `query_assign_min_cosine`.
* **Verified:** 2026-12-02.

### C4.9 Temporal topic drift tracking

* **Origin:** paper-inspired (Blei & Lafferty 2006).
* **What it does:** Tracks how each topic cluster's centroid embedding and
  c-TF-IDF term distribution shift across rolling time windows (default 90
  days), flagging clusters whose Jensen-Shannon divergence or centroid drift
  exceeds the threshold so the owner can spot emerging subtopics.
* **Sources:** David M. Blei and John D. Lafferty, *Dynamic Topic Models*,
  ICML 2006 (https://doi.org/10.1145/1143844.1143859).
* **Clean-room note:** Uses the published temporal topic-evolution concept,
  computed independently in Java via rolling centroid cosine shift and
  term-distribution divergence rather than variational state-space LDA.
* **Settings:** `topics.drift_window_days` (default 90, limits 30 to 180),
  `topics.drift_alert_jsd` (default 0.25, limits 0.10 to 0.50).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Detects
  when a stable topic splits or shifts over time.
* **Tests:** injecting a new subtopic into recent threads raises the drift
  score above the alert threshold; a stable cluster stays near zero.
* **Verified:** 2026-12-02.

### C4.10 Topic coherence evaluation (NPMI)

* **Origin:** paper-inspired (Röder, Both & Hinneburg 2015).
* **What it does:** Computes Normalized Pointwise Mutual Information (NPMI)
  coherence over the top terms of each C4.6 topic label against the forum
  corpus, flagging low-coherence clusters that should be split or re-tuned.
* **Sources:** Michael Röder, Andreas Both, and Alexander Hinneburg,
  *Exploring the Space of Topic Coherence Measures*, ACM WSDM 2015
  (https://doi.org/10.1145/2684822.2685324).
* **Clean-room note:** Standard NPMI co-occurrence coherence computed in
  Java over Lucene term statistics.
* **Settings:** `topics.min_coherence_npmi` (default 0.10, limits 0.00 to
  0.40).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Quality
  gate preventing noisy clusters from polluting the topic map.
* **Tests:** a coherent topical cluster scores positively on NPMI; a random
  bag of unrelated threads scores near or below zero.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c4.<number>` (for example `methods.c4.5`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), cluster counts, noise-ratio shares, NPMI coherence distributions,
  and drift alerts.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for C4.1 to C4.10? Recommendation:
   approve them as starting points for the autotuner.
