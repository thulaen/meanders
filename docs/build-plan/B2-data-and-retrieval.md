# Stage B2 Build Plan: Data and Retrieval

Status: Approved by the owner on 2026-12-04 (ADR-0052, ADR-0088, ADR-0089, ADR-0092, ADR-0097, ADR-0098, ADR-0099)
Parent: [Build Plan Index](README.md), [Part 33](../spec/33-build-order-and-maintenance.md)
Entry gate: `B1-EXIT` passed at 100 percent.
Exit gate: `B2-EXIT` (Slice 2 and Slice 3 BDD green, WireMock/Testcontainers 100 percent, mutation `>= 90%`, Stage B2 measurement report green).

## Parallelism Map

* `B2-01`..`B2-02` (`modelhub`), `B2-03`..`B2-06` (`xenforo`), `B2-07`..`B2-10` (`google`), and `B2-21` (`policy`) can run in parallel once `B1-EXIT` passes.
* `B2-11`..`B2-15` (`nlp`) follow `B2-01` and `B2-04`.
* `B2-16` (`embedding`) follows `B2-02` and `B2-12`.
* `B2-17`..`B2-18` (`knowledge`) follow `B2-15` and `B2-16`; `B2-19` (`linkgraph`) follows `B2-06` and `B2-17`; `B2-20` (`retrieval`) follows `B2-16`, `B2-17`, and `B2-19`.
* `B2-22` (`searchmodel`) follows `B2-06`, `B2-10`, `B2-15`, `B2-17`, `B2-19`, `B2-20`, and `B2-21` per Part 25's DAG; `B2-23` (`policy` ADR-0056 owner preference model + ADR-0063 process reward verifier) follows `B2-21`.
* `B2-24`..`B2-26` (Slice 2/3 BDD + B2 measurement report) and `B2-EXIT` close the stage.

---

### B2-01 Implement `modelhub` registry schema, sealed lifecycle, and SHA-256 weight verifier

* **Stage:** `B2`
* **Depends On:** `B1-EXIT`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/modelhub/registry/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/modelhub/registry/`
* **Required Reading:** `docs/spec/08-ranking-learning-evaluation.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/32-evolution-strategy.md`
* **REQ IDs:** `REQ-08-042`, `REQ-08-064`, `REQ-32-003`, `REQ-32-013`
* **Deliverable:** PostgreSQL `modelhub` schema owning all model versions (`STAGED`, `SHADOW`, `ACTIVE`, `RETIRED`), embedding-space metadata, atomic base-model + LoRA adapter pinning (retaining 5 prior adapters), and startup SHA-256 verification on local GGUF, ONNX, and CoreNLP weight files (Gap 180).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.modelhub.registry.*' -PtargetPackage='org.meanders.modelhub.registry' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-02 Implement `modelhub` HTTP clients for `llama.cpp` (`llm-embed`, `llm-rerank`, heavy LLM) and `onnx`

* **Stage:** `B2`
* **Depends On:** `B2-01`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/modelhub/client/`, `backend/src/test/java/org/meanders/modelhub/client/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/spec/28-failure-analysis.md`, `docs/spec/34-operating-profile-and-resource-budget.md`
* **REQ IDs:** `REQ-06-043`, `REQ-28-007`, `REQ-28-010`
* **Deliverable:** Size-limited, timeout-bounded, circuit-broken HTTP clients returning typed `ModelError` failures, including streaming `JsonParser` client support for `llama.cpp` `--pooling none` (Gap 242), verified with WireMock fault stubs.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.modelhub.client.*' -PtargetPackage='org.meanders.modelhub.client' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `205k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-03 Implement `xenforo` API client, guest-equivalent key canary, and SSRF-safe `crawl` guard

* **Stage:** `B2`
* **Depends On:** `B1-EXIT`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/xenforo/client/`, `backend/src/test/java/org/meanders/xenforo/client/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/13-security-and-privacy.md`, `docs/spec/28-failure-analysis.md`
* **REQ IDs:** `REQ-05-036`, `REQ-05-037`, `REQ-05-043`, `REQ-05-048`, `REQ-05-069`, `REQ-13-029`, `REQ-28-004`
* **Deliverable:** Pull-only XenForo REST client enforcing zero-privilege guest-equivalent API key or startup negative private-node canary with `XF-Api-User: 0` (Gap 247), `message_state = visible` & `discussion_state = visible`, sanctioned WAF `BlockedByWaf` handling (Gap 186), staggered ISP-outage reconnect queue (Gap 179), and per-hop DNS-pinned SSRF/RFC-1918 redirect guard (Gap 191).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.xenforo.client.*' -PtargetPackage='org.meanders.xenforo.client' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-04 Implement `xenforo` forgiving BBCode AST parser and UTF-8 byte-offset normalizer

* **Stage:** `B2`
* **Depends On:** `B1-EXIT`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/xenforo/bbcode/`, `backend/src/fuzz/java/org/meanders/xenforo/BbcodeFuzzTest.java`, `backend/src/test/java/org/meanders/xenforo/bbcode/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/10-xenforo-add-on.md`, `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-05-012`, `REQ-06-017`, `REQ-10-018`, `REQ-10-058`, `REQ-13-041`, `REQ-29-004`
* **Deliverable:** Forgiving Java BBCode parser mirroring XenForo unclosed/misnested tag rules (Gap 105), `\n`-normalized UTF-8 byte-offset calculator (Gap 98), unsafe-zone detector (`[QUOTE]`, `[CODE]`, `[HEADING]`, `[PLAIN]`, `[SPOILER]`, `[USER]`, `[ATTACH]`, `[TABLE]`, `[HIDE]`, signatures, dynamic `xf_bb_code` registry; Gaps 104, 247, 255), and Jazzer fuzz target.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.xenforo.bbcode.*' -PtargetPackage='org.meanders.xenforo.bbcode' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-05 Implement `xenforo` multi-page schema, initial backfill workflow, and completeness gate

* **Stage:** `B2`
* **Depends On:** `B2-03`, `B2-04`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/xenforo/sync/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/xenforo/sync/`
* **Required Reading:** `docs/spec/02-domain-model-and-glossary.md`, `docs/spec/05-data-and-integrations.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`
* **REQ IDs:** `REQ-02-031`, `REQ-02-049`, `REQ-05-038`, `REQ-05-069`, `REQ-26-017`
* **Deliverable:** PostgreSQL `xenforo` tables keyed on `(site_id, content_type, xenforo_id, page_number)` (Gap 246) storing `thread_type`, `solution_post_id`, XRM `companion_thread_id`, reaction counts, attachment/image-alt/unfurl metadata, Temporal `ContinueAsNew` newest-first backfill, and `100%` backfill-completeness gate (Gap 121).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.xenforo.sync.*' -PtargetPackage='org.meanders.xenforo.sync' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `245k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-06 Implement `xenforo` signed delta polling, merge/split reconciliation, and privacy deletion purges

* **Stage:** `B2`
* **Depends On:** `B2-05`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/xenforo/reconcile/`, `backend/src/test/java/org/meanders/xenforo/reconcile/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/10-xenforo-add-on.md`, `docs/spec/13-security-and-privacy.md`
* **REQ IDs:** `REQ-05-039`, `REQ-05-040`, `REQ-05-041`, `REQ-05-042`, `REQ-05-069`, `REQ-13-052`
* **Deliverable:** Incremental signed add-on delta + `xf_bb_code` poller (Gap 247), daily catch-up recomputing `(post_id -> page_number)` on shifts (Gap 246), HTTP 301 moderator-merge history transfer (Gap 100), thread-split self-link flagging (Gap 101), placed-link context-rot detection (Gap 228), and immediate deletion/restricted-node text purge + privacy tombstone emission.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.xenforo.reconcile.*' -PtargetPackage='org.meanders.xenforo.reconcile' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `240k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-07 Implement `google` OAuth loopback, encrypted token storage, and callback log scrubbing

* **Stage:** `B2`
* **Depends On:** `B1-EXIT`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/google/auth/`, `backend/src/test/java/org/meanders/google/auth/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/13-security-and-privacy.md`, `docs/spec/28-failure-analysis.md`
* **REQ IDs:** `REQ-05-014`, `REQ-05-016`, `REQ-05-018`, `REQ-05-020`, `REQ-13-069`, `REQ-13-071`, `REQ-28-005`
* **Deliverable:** Loopback OAuth flow encrypting refresh tokens via `security` KEK/DEK envelope, scrubbing `code=`/`state=` from access logs & OTel URL spans (Gap 194), and isolating `invalid_grant` P1 halts per connector.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.google.auth.*' -PtargetPackage='org.meanders.google.auth' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `185k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-08 Implement `google` Search Console adapter: split query sets, `dataState`, sub-partitioning, URL Inspection, and sitemap check

* **Stage:** `B2`
* **Depends On:** `B2-07`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/google/gsc/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/google/gsc/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/32-evolution-strategy.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-05-022`, `REQ-05-023`, `REQ-05-024`, `REQ-05-025`, `REQ-05-026`, `REQ-05-070`, `REQ-32-013`
* **Deliverable:** Monthly partitioned non-mixable page-total vs `(page, query)` tables (Gap 130), 3 bounded query sets (`[date,page]`, `[date,page,query]`, `[date,country,device]`), build-verified page size/daily cap paging with `dimensionFilterGroups` URL-prefix sub-partitioning, explicit `dataState: "final"` vs `"all"` lag handling (Gap 256), URL Inspection API, and XML sitemap verifier (Gaps 122, 124).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.google.gsc.*' -PtargetPackage='org.meanders.google.gsc' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `250k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-09 Implement `google` GA4 Data API adapter, `(other)` metadata detector, and `google / organic` capture ratio

* **Stage:** `B2`
* **Depends On:** `B2-07`, `B2-08`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/google/ga4/`, `backend/src/test/java/org/meanders/google/ga4/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/10-xenforo-add-on.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-05-029`, `REQ-05-030`, `REQ-05-031`, `REQ-05-032`, `REQ-05-068`
* **Deliverable:** Token-quota GA4 Data API poller inspecting sampling, Signals thresholding, and `dataLossFromOtherRowGrouping` metadata, integrating first-party aggregate click fallback from `/feedback`, and computing rolling per-cluster capture ratio strictly on `google / organic` sessions divided by GSC clicks (Gaps 131, 256).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.google.ga4.*' -PtargetPackage='org.meanders.google.ga4' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-10 Implement Bing Webmaster, PageSpeed/CrUX fallback, sanitized access-log importer, and Search Status feed parser

* **Stage:** `B2`
* **Depends On:** `B2-07`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/google/external/`, `backend/src/test/java/org/meanders/google/external/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/21-search-model.md`
* **REQ IDs:** `REQ-05-033`, `REQ-05-034`, `REQ-05-035`, `REQ-05-070`, `REQ-28-005`
* **Deliverable:** Bing Webmaster poller (core-update control baseline, Gap 128), PageSpeed/CrUX poller with template-grouped `NoFieldData` fallback (Gap 135), optional IP-stripped crawler-verified access-log importer (Gap 133), and 4-state Google Search Status feed parser (`PRE_ANNOUNCED`, `ROLLING_OUT`, `COMPLETE`, `UNCONFIRMED` per Parts 21 and 26).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.google.external.*' -PtargetPackage='org.meanders.google.external' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-11 Implement `nlp` exact Java Qwen BPE / WordPiece tokenizers, per-paragraph language ID, and safety/trust gate

* **Stage:** `B2`
* **Depends On:** `B2-01`, `B2-04`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/nlp/preprocess/`, `backend/src/test/java/org/meanders/nlp/preprocess/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/adr/0092-stanford-corenlp-and-two-speed-chunking.md`
* **REQ IDs:** `REQ-06-015`, `REQ-06-018`, `REQ-06-019`, `REQ-06-020`, `REQ-06-044`
* **Deliverable:** Exact Qwen BPE and ONNX WordPiece tokenizers in Java (zero silent truncation, Gap 137), per-paragraph language identification (Gap 116), fail-closed PII/safety gate before storage, and author-trust / sleeper-spam weighting (Gap 113).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.nlp.preprocess.*' -PtargetPackage='org.meanders.nlp.preprocess' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-12 Implement `nlp` two-speed chunker: daytime `day_max_tokens`, `C20.6` streaming `--pooling none`, and `C20.7` oversized block sub-chunking

* **Stage:** `B2`
* **Depends On:** `B2-02`, `B2-11`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/nlp/chunking/`, `backend/src/test/java/org/meanders/nlp/chunking/`
* **Required Reading:** `docs/spec/02-domain-model-and-glossary.md`, `docs/spec/06-language-and-retrieval.md`, `docs/methods/C20-structure-and-segmentation.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-02-048`, `REQ-06-020`, `REQ-06-022`, `REQ-06-048`, `REQ-C20-006`, `REQ-C20-007`
* **Deliverable:** Daytime bounded chunker (`chunking.day_max_tokens`), `Heavy-Native-AI` `8,192`-token late chunking accumulating `--pooling none` token vectors via streaming `JsonParser` (`< 8 MB` heap, Gap 242), and line-aligned sub-chunking fallback for oversized `[CODE]`/`[QUOTE]` blocks.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.nlp.chunking.*' -PtargetPackage='org.meanders.nlp.chunking' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `245k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-13 Implement isolated Stanford CoreNLP Gradle subproject and `Heavy-JVM` subprocess runner (Pass 1 & Pass 2 statistical coref)

* **Stage:** `B2`
* **Depends On:** `B2-01`, `B2-11`
* **Owning Module / Paths:** `backend/settings.gradle.kts` (`:corenlp-worker` include), `backend/corenlp-worker/`, `backend/src/main/java/org/meanders/nlp/corenlp/`, `backend/src/test/java/org/meanders/nlp/corenlp/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/adr/0092-stanford-corenlp-and-two-speed-chunking.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-06-025`, `REQ-06-057`, `REQ-34-020`
* **Deliverable:** Isolated Gradle subproject (eliminating Lucene/Protobuf classpath clashes, Gap 241) launched by `worker` as a bounded child JVM (`<= 1,900 MB` RSS alongside `816 MB` thin parent), pre-stripping `[CODE]`/`[QUOTE]`/logs/URLs, gating on `nlp.corenlp.english_min_confidence`, enforcing `max_sentence_tokens`/`max_mentions_per_post`/`post_timeout_seconds` with poison-pill dead-lettering (Gap 259), and running checkpointed Pass 1 + Pass 2 (`coref.algorithm=statistical`, `coref.md.type=dep`).
* **Verification Commands:** `./gradlew -p backend :corenlp-worker:check :corenlp-worker:pitest && ./gradlew -p backend :test --tests 'org.meanders.nlp.corenlp.*' -PtargetPackage='org.meanders.nlp.corenlp' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `265k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-14 Implement `nlp` reply correction debunking, acronym glossary, and `nlp.api` local-LLM summarization facade

* **Stage:** `B2`
* **Depends On:** `B2-02`, `B2-13`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/nlp/discourse/`, `backend/src/main/java/org/meanders/nlp/api/`, `backend/src/test/java/org/meanders/nlp/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/spec/25-module-topology-and-drift-control.md`
* **REQ IDs:** `REQ-06-053`, `REQ-06-057`, `REQ-25-002`
* **Deliverable:** CoreNLP-backed cross-reply claim contradiction detector preventing myths in Post #1 from being treated as facts when later replies debunk them (Gap 111), owner-editable appositive acronym/slang/model-number alias glossary (`"Full Term (ACR)"`, Gap 115), and a bounded `nlp.api` local-LLM summarization facade backed by `modelhub` (Part 25 allows `nlp -> modelhub`) for `knowledge` GraphRAG community summarization.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.nlp.discourse.*' --tests 'org.meanders.nlp.api.*' -PtargetPackage='org.meanders.nlp.discourse,org.meanders.nlp.api' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `220k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-15 Implement `nlp` GLiNER entity/relation extraction and privacy-filtered local Wikidata linker

* **Stage:** `B2`
* **Depends On:** `B2-02`, `B2-13`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/nlp/entities/`, `backend/src/test/java/org/meanders/nlp/entities/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/06-language-and-retrieval.md`, `docs/methods/C3-entity-extraction.md`
* **REQ IDs:** `REQ-05-046`, `REQ-06-011`, `REQ-06-026`, `REQ-06-027`, `REQ-C3-001`, `REQ-C3-004`
* **Deliverable:** ONNX container GLiNER entity & relation client, overnight filtered local Wikidata subset linker honoring ADR-0019 privacy blocklist and `wikidata.min_distinct_threads` (Gap 114), and WireMock/golden fixture tests.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.nlp.entities.*' -PtargetPackage='org.meanders.nlp.entities' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `220k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-16 Implement `embedding` module: 1024-dim dense batching, ONNX Learned Sparse encoder, and LoRA continual-learning pipeline

* **Stage:** `B2`
* **Depends On:** `B2-02`, `B2-12`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/embedding/`, `backend/src/test/java/org/meanders/embedding/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/adr/0052-learned-sparse-retrieval-replaces-bm25.md`, `docs/adr/0064-lora-adapter-continual-learning.md`
* **REQ IDs:** `REQ-06-009`, `REQ-06-021`, `REQ-06-051`, `REQ-06-052`, `REQ-06-055`, `REQ-06-056`
* **Deliverable:** Un-truncated 1024-dimension Qwen3 dense batch embedder, ONNX Learned Sparse (`rank_features`/`neural_sparse`, doc-only online + optional asymmetric batch, strictly inside `onnx`/`worker`), vector-version/settings-digest tracking, and heavy-window LoRA adapter training/TIES-merge harness with immutable base weights.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.embedding.*' -PtargetPackage='org.meanders.embedding' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `245k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-17 Implement `knowledge` module: Apache AGE bitemporal graph, JGraphT fallback, and RotatE/ComplEx embeddings

* **Stage:** `B2`
* **Depends On:** `B2-15`, `B2-16`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/knowledge/graph/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/knowledge/graph/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`, `docs/adr/0010-apache-age-for-knowledge-graph.md`, `docs/adr/0045-rotate-and-complex-kg-embeddings.md`, `docs/adr/0053-temporal-knowledge-graph.md`
* **REQ IDs:** `REQ-06-007`, `REQ-06-035`, `REQ-06-038`, `REQ-06-049`, `REQ-06-050`, `REQ-14-077`, `REQ-32-009`
* **Deliverable:** Bitemporal (`valid_from`, `valid_to`, `recorded_at`) Apache AGE graph API with automatic Postgres-tables + JGraphT fallback, pool `ROLE`/`search_path` reset and Cypher depth `<= 3` guard (Gap 153), and heavy-window RotatE/ComplEx trainers behind OpenFeature flags.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.knowledge.graph.*' -PtargetPackage='org.meanders.knowledge.graph' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `260k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-18 Implement `knowledge` GraphRAG hierarchical community summaries and citation-abstention search

* **Stage:** `B2`
* **Depends On:** `B2-14`, `B2-17`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/knowledge/graphrag/`, `backend/src/test/java/org/meanders/knowledge/graphrag/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/adr/0060-graphrag-over-knowledge-graph.md`
* **REQ IDs:** `REQ-06-053`, `REQ-06-054`
* **Deliverable:** Heavy-window hierarchical community summarizer (`Heavy-Native-AI`, calling the `nlp.api` local-LLM summarization facade built in `B2-14` without importing `modelhub` per Part 25), online local/global GraphRAG query service behind `knowledge` public API (`knowledge.graphrag` flag + M1.10 kill switch), explicit post/entity/community grounding citations, and abstention below `knowledge.graphrag.min_support_score`.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.knowledge.graphrag.*' -PtargetPackage='org.meanders.knowledge.graphrag' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `225k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-19 Implement `linkgraph` module: incremental page-link graph, hub/cluster metrics, and bounded browser sampler

* **Stage:** `B2`
* **Depends On:** `B2-06`, `B2-17`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/linkgraph/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/linkgraph/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/spec/05-data-and-integrations.md`
* **REQ IDs:** `REQ-06-039`, `REQ-06-040`, `REQ-06-041`
* **Deliverable:** Incremental internal link graph excluding template/sidebar/similar-threads boilerplate links (Gap 112), computing in-link/out-link counts, click depth, and hub/cluster structure with JGraphT, plus bounded neighborhood sampling API for the dashboard (`60,000+` nodes).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.linkgraph.*' -PtargetPackage='org.meanders.linkgraph' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-20 Implement `retrieval` module: OpenSearch 3.x blue/green aliases, zero-BM25 Learned Sparse + dense RRF, reranker, and PG fallback

* **Stage:** `B2`
* **Depends On:** `B2-16`, `B2-17`, `B2-19`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/retrieval/`, `backend/src/test/java/org/meanders/retrieval/`
* **Required Reading:** `docs/spec/06-language-and-retrieval.md`, `docs/spec/32-evolution-strategy.md`, `docs/adr/0009-opensearch-only-for-vectors.md`, `docs/adr/0052-learned-sparse-retrieval-replaces-bm25.md`
* **REQ IDs:** `REQ-05-061`, `REQ-06-028`, `REQ-06-029`, `REQ-06-030`, `REQ-06-051`, `REQ-06-052`, `REQ-32-002`
* **Deliverable:** OpenSearch 3.x index templates (`dynamic: strict`, `rank_features`/`neural_sparse`, 1-bit binary-quantized + 1024-dim vectors), zero-downtime blue/green alias swap preserving privacy deletion tombstones, zero-BM25 hybrid RRF (Learned Sparse + Dense + Exact/Phrase/Fuzzy + KG/linkgraph neighbors + `Qwen3-Reranker-0.6B` top-N), and PostgreSQL fallback during OpenSearch outage.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.retrieval.*' -PtargetPackage='org.meanders.retrieval' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `260k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-21 Implement `policy` module: fail-closed OPA client, Rego bundles, Z3 SMT invariant verifier, and plain-English translator

* **Stage:** `B2`
* **Depends On:** `B1-EXIT`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/policy/`, `contracts/opa/`, `backend/src/test/java/org/meanders/policy/`
* **Required Reading:** `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/spec/28-failure-analysis.md`, `docs/adr/0054-smt-checked-policy-invariants.md`
* **REQ IDs:** `REQ-11-026`, `REQ-11-027`, `REQ-11-032`, `REQ-11-070`, `REQ-11-071`, `REQ-28-007`, `REQ-28-010`
* **Deliverable:** Fail-closed OPA HTTP client (`integration.opa.timeout_ms`), versioned Rego policy bundle (tier permissions, taint barriers, non-body field caps), Z3 Java bindings SMT solver (bounded within `256 MB` headroom, Gap 252), and deterministic plain-English unsat-core / statistics translator with concrete numeric examples (Gap 198, `AGENTS.md` rule 13).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.policy.*' -PtargetPackage='org.meanders.policy' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-22 Implement `searchmodel` module: Core Update models, leakage-free forecasting, MCTS, and synthetic cold-start retirement

* **Stage:** `B2`
* **Depends On:** `B2-06`, `B2-10`, `B2-15`, `B2-17`, `B2-19`, `B2-20`, `B2-21`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/searchmodel/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/searchmodel/`
* **Required Reading:** `docs/spec/21-search-model.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`, `docs/adr/0018-search-model-module.md`, `docs/adr/0020-search-model-decisions.md`
* **REQ IDs:** `REQ-21-001`, `REQ-21-006`, `REQ-21-021`, `REQ-21-025`, `REQ-26-009`, `REQ-29-018`
* **Deliverable:** Canonical Part 26 4-state sealed record-state `Search Status update` lifecycle (`PRE_ANNOUNCED`, `ROLLING_OUT`, `COMPLETE`, `UNCONFIRMED`), preliminary vs final update-window models (never pausing linking/tuning), forward-in-time leakage-free forecasting publishing `signal-weights.updated` via `outbox`, bounded MCTS rollouts verified by Z3 SMT (`policy`), SQL/ArchUnit `SYNTHETIC_COLD_START` quarantine (Gap 146), and clock-driven synthetic retirement.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.searchmodel.*' -PtargetPackage='org.meanders.searchmodel' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `265k` tokens (`<= 400k` cap; Mode B `OpenEvolve`).

### B2-23 Implement `policy` owner preference model (ADR-0056) and Process Reward Verifier (ADR-0063)

* **Stage:** `B2`
* **Depends On:** `B2-21`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/policy/learning/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/policy/learning/`
* **Required Reading:** `docs/spec/11-mcp-toolkit-and-policy.md`, `docs/adr/0056-owner-preference-model.md`, `docs/adr/0063-process-reward-verifier-for-plans.md`
* **REQ IDs:** `REQ-11-072`, `REQ-11-073`, `REQ-11-074`, `REQ-11-075`
* **Deliverable:** Per-site owner preference model (`policy.owner_preference_model` flag + M1.10 kill switch, never weakening hard safety/SMT/privacy invariants) and heavy-window-trained step-level Process Reward Verifier (`policy.process_reward_verifier` flag + M1.10 kill switch, strictly subordinate to Z3 `UNSAT`/`UNKNOWN` verdicts with persisted step scores).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.policy.learning.*' -PtargetPackage='org.meanders.policy.learning' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-24 Implement Slice 2 BDD scenarios (Journeys 2 & 3: XenForo sync and Google/GA4 ingest)

* **Stage:** `B2`
* **Depends On:** `B2-06`, `B2-09`, `B2-10`
* **Owning Module / Paths:** `backend/src/test/java/org/meanders/bdd/Slice2IngestionBddTest.java`
* **Required Reading:** `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-29-008`, `REQ-29-009`
* **Deliverable:** Executable Given/When/Then BDD suite covering Journey 2 (HTTP 429 retry, edits, moves, merges, splits, deletion text purge, restricted-node exclusion) and Journey 3 (OAuth loopback, 16-month backfill, `dataState` lag replacement, GA4 metadata lineage, 429 backoff, isolated `invalid_grant` P1 halt) via Testcontainers + WireMock.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bdd.Slice2*'` (`100%` pass).
* **Est. Context Budget:** `185k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-25 Implement Slice 3 (Journey 4) and Search Model (Journey 12, Part 29 Slice 4) BDD scenarios

* **Stage:** `B2`
* **Depends On:** `B2-18`, `B2-20`, `B2-22`, `B2-23`
* **Owning Module / Paths:** `backend/src/test/java/org/meanders/bdd/Slice3RetrievalSearchModelBddTest.java`
* **Required Reading:** `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-29-010`, `REQ-29-018`
* **Deliverable:** Executable Given/When/Then BDD suite covering Journey 4 (Slice 3: OpenSearch blue/green alias swap, zero-BM25 Learned Sparse + dense RRF, PostgreSQL fallback on OpenSearch outage, AGE bitemporal graph) and early verification of Journey 12 (Part 29 Slice 4: Search Status update feed, non-pausing flags, leakage-free forecasting, MCTS + Z3 SMT + PRV, synthetic cold-start retirement).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bdd.Slice3*'` (`100%` pass).
* **Est. Context Budget:** `190k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-26 Repeat Stage B2 walking-skeleton measurement report (including OpenSearch, ONNX, and CoreNLP subprocesses)

* **Stage:** `B2`
* **Depends On:** `B2-24`, `B2-25`
* **Owning Module / Paths:** `tools/measure/run-b2-measurements.sh`, `tools/measure/tests/test-b2-measurements.sh`, `docs/spikes/B2-measurement-report.md`
* **Required Reading:** `docs/spec/33-build-order-and-maintenance.md`, `docs/spec/34-operating-profile-and-resource-budget.md`
* **REQ IDs:** `REQ-33-003`, `REQ-33-005`, `REQ-34-020`
* **Deliverable:** Re-run Part 33 measurements with live `xenforo`, `google`, `nlp` (CoreNLP Pass 1/Pass 2 JFR subprocess RSS proof), `embedding`, `knowledge`, `retrieval` (OpenSearch Faiss `256mb` breaker), and `searchmodel` under the synthetic bootstrap corpus confirming every limit stays within Part 34.
* **Verification Commands:** `bash tools/measure/tests/test-b2-measurements.sh && bash tools/measure/run-b2-measurements.sh` (`100%` pass within Part 34 ceilings).
* **Est. Context Budget:** `150k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B2-EXIT Stage B2 Exit Gate Verification

* **Stage:** `B2`
* **Depends On:** `B2-01` through `B2-26`
* **Owning Module / Paths:** `docs/spikes/B2-exit-gate-report.md`
* **Required Reading:** `docs/spec/27-configuration-registry.md`, `docs/spec/29-test-strategy.md`, `docs/spec/33-build-order-and-maintenance.md`
* **REQ IDs:** `REQ-32-006`, `REQ-33-001`, `REQ-33-003`
* **Deliverable:** Verify Slice 2 and Slice 3 BDD green, graduate the 3 Stage B2 build-rollout OpenFeature flags (`knowledge.temporal_graph`, `knowledge.graphrag`, `retrieval.lora_continual_learning`, Part 27) with M1.10 kill-switch handoffs where required by Part 27, verify WireMock/Testcontainers 100 percent, `>= 90` percent mutation score (`gates.mutation.min_score`, ADR-0098), Stage B2 measurement report green, Modulith/ArchUnit green, and zero open P0/P1 issues before opening Stage `B3`.
* **Verification Commands:** `./gradlew -p backend check pitest`, `bash tools/hooks/check-readiness.sh --all`.
* **Est. Context Budget:** `95k` tokens (`<= 400k` cap).
