# Traceability: family L1, candidate retrieval

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L1](../../methods/L1-candidate-retrieval.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L1-001 | L1.1 retrieves the top `retrieval.bm25_top_k` lexical candidate destination threads from OpenSearch. | L1.1 BM25 lexical candidate retrieval | A query containing a rare model number retrieves the exact matching thread in the top 5. | Index contains fewer threads than `retrieval.bm25_top_k`, expect all matching threads returned (derived). | none yet |
| REQ-L1-002 | L1.2 encodes the source post's link-context query with `Qwen3-Embedding-0.6B` and retrieves the top `retrieval.dense_top_k` dense HNSW candidates. | L1.2 Dense HNSW vector retrieval | A paraphrased query with zero shared content words retrieves the target thread in the top 10. | Embedding service times out, expect typed `ModelError` without crashing lexical fallback (derived). | none yet |
| REQ-L1-003 | L1.3 executes a fast binary-quantized first pass with `retrieval.bq_oversample_factor` oversampling followed by full-precision rescoring. | L1.3 Binary-quantized first pass with full rescoring | Achieves at least 95 percent recall@20 relative to exact float brute-force search. | Oversampled candidate count exceeds corpus size, expect clamped cleanly to corpus size (derived). | none yet |
| REQ-L1-004 | L1.4 merges ranked lexical and dense candidate lists via Reciprocal Rank Fusion configured by `retrieval.rrf_k`. | L1.4 Reciprocal Rank Fusion (RRF) hybrid merge | Thread ranked top-3 in both lexical and dense outranks a thread ranked high in only one list. | One input list is empty, expect non-empty list order preserved (derived). | none yet |
| REQ-L1-005 | L1.5 min-max normalizes lexical and dense scores per query and fuses them linearly with `retrieval.hybrid_alpha`. | L1.5 Normalized linear hybrid score fusion | Handles single-result or constant-score lists without division by zero. | All candidate scores are identical, expect normalized score 1.0 or 0.0 without NaN (derived). | none yet |
| REQ-L1-006 | L1.6 expands short technical queries using RM3 pseudo-relevance feedback from the top `retrieval.rm3_fb_docs` initial hits. | L1.6 Pseudo-relevance feedback term expansion (RM3) | Expands a short technical query with corpus feedback terms and improves recall. | Zero initial hits returned, expect original query used unchanged (derived). | none yet |
| REQ-L1-007 | L1.7 expands multi-term query phrases with up to `retrieval.synonym_max_expansions` corpus-derived synonym phrases. | L1.7 Multi-term phrase synonym expansion | Expands a multi-word phrase with a verified synonym phrase and retrieves matching threads. | Phrase has no verified synonyms, expect original phrase kept unchanged (derived). | none yet |
| REQ-L1-008 | L1.8 applies multi-field BM25F-style weighting across thread title (`retrieval.boost_title`), headings, and body. | L1.8 Multi-field title and heading boost retrieval | Thread matching query in title outranks thread matching only in body. | Thread has empty headings, expect title and body fields scored cleanly (derived). | none yet |
| REQ-L1-009 | L1.9 searches indexed 8k-token chunks (C20) returning up to `retrieval.maxp_top_chunks` and aggregates document scores by MaxP. | L1.9 Chunk-level MaxP passage retrieval | 50-post thread with one highly relevant chunk scores on par with a focused short thread. | Single-chunk thread, expect MaxP equals that chunk's score (derived). | none yet |
| REQ-L1-010 | L1.10 retrieves destination candidates whose Search Console queries match the source context and meet `retrieval.gsc_bridge_min_impressions`. | L1.10 Search Console query-bridge retrieval | Retrieves a destination page whose Search Console queries match the source context above threshold. | No Search Console data available for topic, expect empty bridge list without error (derived). | none yet |
| REQ-L1-011 | Each L1 method is gated by an OpenFeature flag `methods.l1.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L1-012 | Each L1 method emits telemetry reporting call count, p50 and p95 duration, candidate counts returned, and overlap between lexical and dense candidate sets. | Feature flags and telemetry | Execute L1 retrieval and verify call count, p50 and p95 duration, candidate counts returned, and lexical/dense candidate overlap metrics update (derived). | High-cardinality query strings excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
