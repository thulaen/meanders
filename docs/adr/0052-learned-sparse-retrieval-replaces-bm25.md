# ADR-0052: Learned sparse retrieval replacing BM25 across OpenSearch hybrid search

Status: Accepted (amended in part by ADR-0097: OpenSearch rank_features clause cap and L1/L7.3/C14.4 zero-BM25 cleanup)
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

## Context

Existing specifications (`docs/handoff-brief.md`, `docs/spec/06-language-and-retrieval.md`,
and Appendix A methods `L1` and `L7`) referenced BM25 as the lexical signal in
OpenSearch hybrid retrieval. The owner permanently excluded BM25 scoring on
2026-12-02 and directed that Meanders replace BM25 with ONNX Learned Sparse
Retrieval combined with Dense Vector Search and exact/phrase/fuzzy filters via
Reciprocal Rank Fusion (RRF), while preserving ADR-0009 (OpenSearch as the sole
vector and search store).

## Decision

Permanently replace BM25 scoring across all Meanders retrieval specifications
(amending part 6, `L1`, `L7`, and superseding BM25 references in
`docs/handoff-brief.md`) with **Learned Sparse Retrieval** (`REQ-06-051` and
`REQ-06-052`):

1. **Hybrid retrieval architecture (strictly no BM25):** L1 candidate retrieval
   and OpenSearch hybrid search combine **Learned Sparse Retrieval (ONNX)** +
   **Dense Vector Search** + **Exact/Phrase/Fuzzy filters** (boolean/filter
   context only — strictly zero BM25 scoring).
2. **Dual operating modes:**
   - *Real-time hot paths* (e.g., composer-time duplicate checks): default to
     **doc-only inference-free mode** (such as OpenSearch Neural Sparse v3-gte
     / SPLADE-v3 doc-only) so query time performs zero neural inference.
   - *Offline batch link discovery:* optional **asymmetric mode** (such as
     `opensearch-neural-sparse-encoding-asym-v1`), configurable via
     `retrieval.sparse.batch_mode` and gated by OpenFeature flag
     `retrieval.sparse_asymmetric` (ADR-0028, off by default until offline
     evaluation passes the technique 14 gain rule).
3. **Ephemeral worker execution and native OpenSearch indexing:** All ONNX
   document encoding runs inside the **ephemeral batch worker** (never inside
   the core Spring Boot web JVM, preserving ADR-0034's 13 GB cap). Encoded
   sparse vectors are indexed natively in OpenSearch `rank_features` /
   `neural_sparse` fields (preserving ADR-0009).
4. **Reciprocal Rank Fusion (RRF):** Learned Sparse, Dense, and exact/phrase
   candidate lists are combined via **Reciprocal Rank Fusion (RRF)** feeding
   into the downstream LTR ranker (rather than raw score addition).

## Alternatives considered

* **Retaining BM25 alongside Learned Sparse:** Rejected by owner ("no BM25").
* **Running ONNX sparse encoding inside the core Spring Boot web JVM:**
  Rejected; violates process isolation (part 3) and the 13 GB RAM cap
  (ADR-0034).
* **Raw linear score addition across sparse and dense signals:** Rejected;
  uncalibrated score scales drift across corpora, whereas RRF is scale-invariant.

## Consequences

* Eliminates BM25 permanently while preserving sub-50 ms real-time composer
  duplicate checks via doc-only inference-free sparse retrieval.
* Amends `docs/spec/06-language-and-retrieval.md` and
  `docs/traceability/06-language-and-retrieval.md` (`REQ-06-051`, `REQ-06-052`),
  and supersedes BM25 references in `docs/handoff-brief.md`, `L1`, and `L7`.
* Open questions: none.
