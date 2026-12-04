# Language and retrieval

Status: Approved by the owner on 2026-12-03 (ADR-0092, ADR-0096)
Part: 6 of the Meanders specification
Related: [part 3](03-architecture.md), [part 4](04-infrastructure.md),
[part 5](05-data-and-integrations.md),
[ADR-0009](../adr/0009-opensearch-only-for-vectors.md),
[ADR-0010](../adr/0010-apache-age-for-knowledge-graph.md),
[ADR-0021](../adr/0021-library-licences-and-versions.md),
[ADR-0025](../adr/0025-enterprise-spring-apache-and-java-additions.md),
[handoff brief](../handoff-brief.md)

## Context

Meanders must understand 60,000 or more forum pages well enough to find
duplicates, choose link sources and destinations, and plan content. The brief
decides all 28 NLP techniques and requires this part to say which run online,
which run overnight and which wait for a GPU worker. It also decides the
retrieval stack, the knowledge graph and the link graph.

## Goals and non-goals

### Goals

1. Place each of the 28 techniques in one of three lanes: online, overnight, or
   GPU worker.
2. Keep vectors in OpenSearch only (ADR-0009) with 1024 dimensions, never
   truncated.
3. Build the knowledge graph in Apache AGE inside PostgreSQL (ADR-0010) and run
   graph algorithms with JGraphT.
4. Keep every model behind process isolation (part 3).

### Non-goals

* Training models on the CPU that need a GPU. They wait for a GPU worker.
* A separate graph database or a separate vector database.

## Design

### Models

| Role | Model | Where it runs |
|---|---|---|
| Embedding | Qwen3-Embedding-0.6B, 1024 dimensions, instruction-aware queries | `llm-embed` container, CPU |
| Daily reranker | Qwen3-Reranker-0.6B | `llm-rerank` container, CPU |
| Entities and relations | A GLiNER-family zero-shot model | `onnx` container |
| Classifiers | Small ONNX models for toxicity, adult content, personal data, quality | `onnx` container |
| Classic NLP | Apache OpenNLP, Lucene analyzers with ICU | In the application and worker JVMs (no native code) |
| Deep linguistic NLP (ADR-0092) | Stanford CoreNLP (GPLv3, pinned in part 33) | `worker` (`Heavy-JVM` override, staged Pass 1 & Pass 2, part 34 / REQ-34-020) |

Model licenses are checked against ADR-0021 and ADR-0019 before a model enters
the hub (part 12 specifies the hub page). Each
role is a setting that points at a model in the hub.

### The 28 techniques and their lanes

**Online** means the technique can answer within the dashboard or an MCP call,
in a target of 2 seconds at p95 for one item. **Overnight** means it runs as a
batch when the scheduler has room. **GPU worker** means it waits (part 3).

Each technique has exactly one lane in the table. Techniques 1 and 16 have
an online mode that runs the same code for one new item, and the 2-second
target applies to that online mode only. Their lane is Overnight, because the
backlog and the whole forum run there. Technique 14 has the lane GPU worker and
stays off until the gain rule below is met. Technique 10 is the classifier step
of family C15 (question and answer detection).

| # | Technique | Lane | Notes |
|---|---|---|---|
| 1 | Zero-shot entity recognition | Overnight | Online mode for one new post. GLiNER through `onnx` |
| 2 | Zero-shot relation extraction | Overnight | Batches of posts |
| 3 | Entity linking to Wikidata | Overnight | Filtered local subset plus cached lookups, never the full dump |
| 4 | Statistical coreference resolution | Overnight | Runs on English-gated posts via isolated Stanford CoreNLP Pass 2 subprocess (`coref.algorithm=statistical`, `coref.md.type=dep`) inside the `Heavy-JVM` subprocess profile (ADR-0092, ADR-0097, Gaps 241 & 259, part 34) |
| 5 | Embedding-based keyphrase extraction | Online | Uses stored chunk vectors |
| 6 | Embedding-based topic modeling | Overnight | Clustering over vectors, then labels |
| 7 | Semantic segmentation | Overnight | Splits long posts at topic shifts |
| 8 | Late chunking | Overnight | The model must accept the 8k-token window (8,192 tokens). Short posts embed whole |
| 9 | Claim and fact extraction | Overnight | Feeds the information gain audit (C1) |
| 10 | Question and answer-post detection | Online | Small classifier |
| 11 | Language identification | Online | Runs first on every post |
| 12 | Binary-quantized first pass with full-dimension rescoring | Online | OpenSearch binary quantization, then rescoring |
| 13 | Query and term expansion | Online | From the knowledge graph and embeddings |
| 14 | Late-interaction rescoring | GPU worker | Flag off. Brief: only if evaluation shows a gain (see the gain rule) |
| 15 | Multilingual and cross-lingual matching | Online | Same embedding space |
| 16 | Near-duplicate detection (MinHash, SimHash) | Overnight | Online mode for one item, overnight for the whole forum. SIMD through the Java Vector API where hot |
| 17 | Query intent classification | Overnight | Search Console queries in batches |
| 18 | Best-sentence selection | Online | Rerank candidate sentences |
| 19 | Anchor selection | Online | From words in that sentence only |
| 20 | Site-wide anchor diversity scoring | Online | Reads the L9 counters |
| 21 | Extractive snippets for the add-on | Online | |
| 22 | Toxicity and adult-content classification | Online at ingestion | Part of C17 safety |
| 23 | Personal-data detection | Online at ingestion | Result decides what is stored (part 13) |
| 24 | Text quality scoring | Overnight | C8 |
| 25 | Score calibration | Overnight | Fitted weekly, applied online |
| 26 | Contrastive fine-tuning | GPU worker | Not before a GPU worker is present and passes its compatibility check (part 3) |
| 27 | Distillation from 4B to 0.6B | Removed | The 4B reranker was removed (ADR-0076), so there is nothing to distill |
| 28 | Continual learning with drift checks | Overnight | Drift checks daily, retraining weekly |

**Gain rule for technique 14.** Late-interaction rescoring turns on only when
the evaluation set (part 8) shows an nDCG gain of at least 0.01 over the
current ranking, with the lower bound of the paired bootstrap interval above
zero. The setting is `retrieval.late_interaction.min_gain`, default 0.01
(confirmed by the owner in ADR-0041). With the flag off, no late-interaction score is
produced.

A technique that is deferred or on the GPU lane has a CPU fallback that is
either "skip and say so" or a reduced version, and the dashboard shows the
state. No method silently uses a weaker technique.

### Text pipeline

1. **Fetch and clean.** Text comes from part 5. Tika with strict resource
   limits extracts text from submitted pages (ADR-0025). Forum markup is
   converted to plain text with quotes, code and signatures kept separate.
2. **Language and safety first (Gaps 113, 116 / #17, #20).** Per-paragraph
   language identification (so quoted foreign-language logs or manuals inside a
   post do not misclassify the whole post), personal-data detection, author-trust
   / sleeper-spam weighting (account age, post count, moderation history), and
   content safety run before anything is stored for a post. A post that fails
   safety is kept with a flag and is never used as a link source or a snippet.
3. **Chunk (two-speed, exact tokenizer parity, streaming late chunking;
   ADR-0092, ADR-0097, Gaps 136–137 / #40–#41, Gap 242).** Posts split into
   chunks at topic shifts using exact Qwen BPE / ONNX WordPiece subword
   vocabularies in Java (zero silent truncation). Daytime indexing runs inside
   `chunking.day_max_tokens` (part 2; daytime `llm-embed` budget in part 34),
   while long posts exceeding `chunking.day_max_tokens` are upgraded
   asynchronously inside `Heavy-Native-AI` (part 34) via full `8,192`-token
   context late chunking (`C20.6`, bounded by `chunking.max_tokens`,
   `chunking.target_tokens`, and `chunking.min_tokens` in part 2). To prevent
   JVM OOM when `llama.cpp` `--pooling none` streams per-token float vectors
   for an `8,192`-token post (`~205 MB` uncompressed JSON), `C20.6` accumulates
   chunk-span mean vectors in a single streaming `JsonParser` pass holding `< 8
   MB` of JVM heap without materializing the full response body. For `C20.7`
   structured blocks, if a single `[CODE]` or `[QUOTE]` block exceeds
   `chunking.day_max_tokens` (or `chunking.max_tokens` in `Heavy-Native-AI`), it
   falls back to line-aligned sub-chunks carrying the parent block metadata so
   chunk token caps are never violated.
4. **Embed.** Chunks are embedded in batches at 1024 dimensions, never
   truncated. The vector version and the settings digest are stored (part 22
   item 1).
5. **Index.** Chunk text, metadata and vectors go to OpenSearch through an
   idempotent write with a generation (part 22 item 9).
6. **Enrich & Stanford CoreNLP in `Heavy-JVM` (ADR-0092, ADR-0097, Gaps
   110–111, 115, 241, 259):** Daytime enrichment writes lightweight entities,
   claims, keyphrases, attachment/caption signals, and near-duplicate hashes.
   Inside the scheduled `Heavy-JVM` window (memory and heap caps owned by part
   34 / `REQ-34-020`), **Stanford CoreNLP** (GPLv3, pinned in part 33) runs in a
   dedicated Gradle subproject / isolated Java subprocess launched by `worker`
   (eliminating Lucene 4.x/7.x and legacy `protobuf-java` classpath collisions
   with the monolith and freeing 100 percent of OS memory and static
   `AnnotatorPool` state automatically on exit, Gap 241). CoreNLP English model
   JARs live on `{DATA_ROOT}/models/corenlp/` verified by SHA-256 at startup
   (Gap 180). Before invoking CoreNLP, the preprocessor strips `[CODE]`,
   `[QUOTE]`, raw log/stack-trace blocks, and long URLs, skips posts whose
   `C16.1` English language confidence falls below
   `nlp.corenlp.english_min_confidence` (default `0.85`), caps sentence length
   at `nlp.corenlp.max_sentence_tokens` (default `120`) and mentions per post
   at `nlp.corenlp.max_mentions_per_post` (default `250`), and enforces
   `nlp.corenlp.post_timeout_seconds` (default `30` s) routing hanging inputs
   to a poison-pill dead-letter state without stalling the nightly batch
   (Gap 259). Two sequential subprocess passes run with durable Temporal
   checkpointing:
   * **Pass 1:** `tokenize, ssplit, pos, lemma, ner, depparse, openie, mention`
     persists Universal Dependencies grammar/negation scopes, fine-grained NER,
     OpenIE `(subject, relation, object)` fact triples, and serialized mention
     annotations into PostgreSQL (`nlp` / `knowledge`) and exits cleanly.
   * **Pass 2:** `coref` pinned to `coref.algorithm=statistical` with
     `coref.md.type=dep` resolves pronouns and anaphora from Pass 1 annotations
     across forum discussions inside `Heavy-JVM`'s isolated subprocess budget
     (`<= 1,900 MB` child RSS alongside the `816 MB` thin parent profile inside
     part 34's `3.7 GB` container cap) and exits cleanly.
   CoreNLP outputs also power reply-correction / debunking detection across
   thread replies (Gap 111 / #15, preventing myths in Post #1 from being treated
   as facts when later replies correct them) and bootstrap an owner-editable
   local community acronym, slang, and model-number alias glossary from
   appositive forum phrases (`"Full Term (ACR)"`, Gap 115 / #19).

### Retrieval

OpenSearch is the single store for vectors, keyword search and hybrid search.

* **Candidate generation.** Four sources feed the link and duplicate methods:
  dense vector search, ONNX learned sparse retrieval with exact/phrase/fuzzy
  filters (no BM25, ADR-0052), knowledge-graph entity overlap and link-graph
  neighbors. GA4 co-visitation adds a fifth where data exists.
* **Hybrid.** A hybrid query combines dense, learned sparse, and exact/phrase
  candidates via Reciprocal Rank Fusion (RRF) into the downstream LTR ranker
  (ADR-0052).
* **Two passes.** A binary-quantized first pass retrieves a bounded number of
  candidates (`retrieval.first_pass.candidates`, default 200), then full 1024-dimension vectors rescore them.
* **Rerank.** The 0.6B reranker scores the top candidates (`retrieval.rerank.top_n`, default 50).
* **Bounded work.** Candidate generation is bounded per item, so the cost does
  not grow with the square of the forum size. The report states the coverage
  reached (part 22 item 8).
* **Filters.** Every query filters by `site_id` and by permission class.
  Restricted content is never a candidate.

### Knowledge graph (ADR-0010)

* **Store.** Apache AGE in PostgreSQL. Nodes are pages, posts, queries, topics,
  entities, written articles and sources. Edges are mentions, lands-on,
  relates-to, supports and links-to.
* **Ownership.** The `knowledge` module owns the graph. Other modules read
  through its public API (part 3).
* **Algorithms.** JGraphT runs centrality, communities, shortest paths and
  neighbor expansion over a bounded subgraph that the module loads into memory.
  A memory estimate gates the load (M1.8).
* **Uses.** Entity coverage and information gain, cannibalization by entity
  overlap, link suggestions by shared entities, topic maps and next-question
  prediction.
* **AGE risk.** Apache AGE support for PostgreSQL 19 was beta at the time of
  the brief. ADR-0010 chose it. The build verifies compatibility. If it fails,
  the fallback is Postgres tables with JGraphT, which the module's interface
  already allows, because callers use the graph API and not Cypher.
* **Entity linking.** A filtered local subset of Wikidata, sized by a setting,
  plus a cache of lookups. The subset holds the Wikidata classes that match
  the forum's topic groups, chosen in settings after the first import.
  Lookups run overnight, and the cache has a time-to-live.

### Link graph

The link graph holds page-to-page links as they exist on the forum, including
links the add-on placed. It is rebuilt incrementally from the sync and
verified by reconciliation. It supplies the in-link and out-link counts, depth,
hub and cluster structure (L16), and link health (L17). The dashboard's link
graph view reads a bounded sample, because a full view of 60,000 nodes does not
fit a browser (part 12).

### Techniques 29 and 30: RotatE and ComplEx knowledge graph embeddings (ADR-0045)

* **Technique 29 (RotatE)** and **Technique 30 (ComplEx)** train in the
  long-lived `worker` container during the heavy window (ADR-0075, part 34) on
  the same immutable Apache AGE graph snapshot using self-adversarial negative
  sampling.
* Entity and relation embeddings have `knowledge.embeddings.dim` dimensions
  (default 1024, ADR-0045, confirmed by the owner on 2026-12-02) and are owned by the `knowledge` module schema and
  served only through its public API.
* Link-prediction scores are published to the ranking feature store (part 8) so
  the LTR ranker learns their weights rather than using hand-tuned fusion.
* OpenFeature flags `knowledge.rotate_embeddings` and
  `knowledge.complex_embeddings` default to **off** (ADR-0028) and are enabled
  only when offline evaluation satisfies the technique 14 gain rule.

### Learned sparse retrieval replacing BM25 (ADR-0052)

* BM25 scoring is permanently removed from OpenSearch hybrid retrieval, `L1`,
  `L7` (`L7.3`), and `C14.4` (ADR-0052, Gap 243 / ADR-0097). Hybrid retrieval
  combines **Learned Sparse Retrieval (ONNX)** + **Dense Vector Search** +
  **Exact/Phrase/Fuzzy filters** via **Reciprocal Rank Fusion (RRF)** into the
  downstream LTR ranker (preserving ADR-0009).
* Real-time hot paths (such as composer-time duplicate checks) default to
  **doc-only inference-free mode** (e.g., OpenSearch Neural Sparse v3-gte /
  SPLADE-v3 doc-only); offline batch link discovery supports optional
  **asymmetric mode** (`retrieval.sparse.batch_mode`, gated off by default via
  `retrieval.sparse_asymmetric` under ADR-0028 and the technique 14 gain rule).
* All ONNX document encoding runs inside the `onnx` and `worker` containers
  (never in the core Spring Boot web JVM, ADR-0075) and indexes natively into
  OpenSearch `rank_features` / `neural_sparse` fields.

### Temporal knowledge graph (ADR-0053)

* Every `mentions`, `links_to`, and `relates_to` edge in Apache AGE carries
  bitemporal properties (`valid_from`, nullable `valid_to`, `recorded_at`),
  closing `valid_to` on link removal or edit instead of deleting history
  (aligned with ADR-0044 `REQ-14-077`).
* The `knowledge` module serves point-in-time queries and entity/edge trend
  and decay signals to `search_model` (part 21) via its public API, gated during
  development by OpenFeature flag `knowledge.temporal_graph` (ADR-0028, default
  off until graduating at Stage B2 exit per part 27 and ADR-0091).

### GraphRAG over the knowledge graph (ADR-0060)

* Owned by `knowledge`: the `worker` container builds hierarchical Leiden
  community summaries in the heavy window (`Heavy-Native-AI` override, within
  `resources.heavy_job_ceiling_gb`, part 34, ADR-0087), while online local and
  global search runs on `worker` behind an internal interface (ADR-0076,
  part 34) serving the dashboard, MCP toolkit, and coding agents via the
  `knowledge` public API.
* Every answer carries explicit grounding citations (post, entity, or community
  IDs); answers below `knowledge.graphrag.min_support_score` (default `0.60`)
  abstain explicitly rather than hallucinating.
* Gated during rollout by OpenFeature flag `knowledge.graphrag` (ADR-0028, off
  by default), with permanent kill switch in dashboard M1.10; latest 3
  community snapshots retained for instant rollback.

### LoRA adapter continual learning (ADR-0064)

* Replaces wholesale retraining in techniques 26 to 28: owned by `retrieval` in
  the heavy window (`Heavy-Native-AI` override, chunked within
  `resources.heavy_job_ceiling_gb` and the `Heavy-Native-AI` pure-native RSS
  cap of part 34, ADR-0087; pure `llama.cpp` MIT tooling, zero Python).
* Base model weights stay immutable; incremental LoRA adapters
  (`retrieval.lora.rank`, default `16`) combine via TIES or soup merging,
  require paired bootstrap gain before activation, and support instant pointer
  rollback across the latest 5 validated adapters.
* Gated during rollout by OpenFeature flag `retrieval.lora_continual_learning`
  (ADR-0028, off by default), with permanent kill switch in dashboard M1.10.

## Alternatives considered

* **pgvector next to OpenSearch.** Rejected by ADR-0009: two vector stores
  double storage and complicate consistency.
* **A dedicated graph database.** Rejected: memory.
* **Running models inside the JVM.** Rejected: a native crash would end the
  application (part 3).
* **Skipping late chunking for all posts.** Possible, but long posts would
  lose context. Short posts skip it already.

## Cross-cutting concerns

* **Security.** Models are checksummed on download. Inputs to the model
  servers are size-limited. Post text is never sent outside the home
  network. Only extracted entity strings go to Wikidata lookups (part 5).
* **Privacy.** Personal-data detection runs before storage (part 13).
* **Testing.** Golden tests for each technique on a fixed corpus, with a
  quality threshold, and fuzz targets for the text parsers.
* **Observability.** Each technique reports items per second, queue age and the
  error rate (part 14).
* **Rollout.** Online and heavy-window CPU/CoreNLP techniques build in Release 1
  (`Stage B2`, ADR-0089, ADR-0091, ADR-0092); GPU-only techniques wait for a
  future GPU worker (`v2+`, part 32).

## Open questions

Open questions: none. Resolved by ADR-0029, ADR-0092, and ADR-0097. The accepted
decisions are in the design: the entity subset (Knowledge graph), isolated
Stanford CoreNLP Pass 1 and Pass 2 subprocesses (`coref.algorithm=statistical`)
on English-gated posts inside `Heavy-JVM`'s subprocess profile (technique 4,
ADR-0092, ADR-0097), and late interaction deferred until evaluation shows a gain
(technique 14 and its gain rule).
