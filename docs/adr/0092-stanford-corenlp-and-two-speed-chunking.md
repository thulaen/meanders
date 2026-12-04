# ADR-0092: Stanford CoreNLP in Heavy-JVM and two-speed chunking for llm-embed

Status: Accepted (amended in part by ADR-0097: isolated CoreNLP subprocess, statistical coref, messy-post timeouts, and C20.6 streaming pooling)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the expansion and hardening plan on
2026-12-03 after the design interview. Drafted by an agent.

## Context

Two NLP and embedding requirements needed explicit memory-safe placement inside
Part 34's `13.00 GB` cap:
1. The owner mandated **Stanford CoreNLP** (GPLv3, 100% compatible with
   Meanders' GPL-3.0-or-later license under ADR-0019 and ADR-0021) for deep
   linguistic understanding of forum discussions (pronoun coreference, OpenIE
   fact triples, Universal Dependencies grammar/negation, and fine-grained NER).
   Loading all CoreNLP English models simultaneously can reach `1.8–2.5 GB` RAM,
   whereas Part 34 (`ADR-0076`, `ADR-0087`) reserves `307 MB` of `Heavy-JVM`'s
   `2,560 MB` `-Xmx` for online lookup stubs, leaving **`2,253 MB` (`2.20 GB`)**
   of job heap.
2. Gap 136 (#40) identified a direct specification contradiction: Part 34
   budgeted `llm-embed` at `0.80 GB` assuming a `1,024`-token context window,
   whereas Part 2 (`chunking.max_tokens`), Part 6, and `C20.6` specified
   `8,192`-token late chunking (which requires ~`1.15–1.20 GB` RAM and would
   silently truncate or OOM inside `0.80 GB`).

## Decision

This ADR amends ADR-0021, ADR-0081, ADR-0087, Parts 2, 6, 33, 34, and `C20.6`:

1. **Full Stanford CoreNLP inside `Heavy-JVM` (`<= 2,253 MB` job heap via two
   sequential passes).**
   * Pin Stanford CoreNLP (GPLv3) and the matching Java Qwen BPE subword
     tokenizer (Apache-2.0/MIT) in Part 33's locked version table (ADR-0021,
     ADR-0081).
   * Execute the full CoreNLP pipeline exclusively inside the scheduled
     `Heavy-JVM` worker window (`3.70 GB` override, `2,560 MB` `-Xmx`, preserving
     the `307 MB` online-lookup heap so job heap stays strictly `<= 2,253 MB`,
     ADR-0076 / ADR-0087) using **two sequential staged passes** that release
     annotator models between passes:
     * **Pass 1 (`<= 1,100 MB` peak job heap):** `tokenize, ssplit, pos, lemma,
       ner, depparse, openie` — writes tokens, lemmas, entities, Universal
       Dependencies parse/negation scopes, and OpenIE fact triples to PostgreSQL
       (`nlp` / `knowledge` schemas), then closes and releases Pass 1 annotators.
     * **Pass 2 (`<= 1,600 MB` peak job heap):** `coref` (statistical/neural
       coreference over persisted Pass 1 annotations) — writes coreference chains
       to PostgreSQL, then releases Pass 2 annotators.
   * Both passes stay well below `2,253 MB` job heap and are verified by a
     mandatory Stage B1/B2 walking-skeleton JFR/heap measurement gate (Part 33
     & Part 34) before Release 1. Durable Temporal checkpointing ensures zero
     posts are skipped.
   * Fast daytime live post ingestion (`< 2s` p95) continues to use lightweight
     Apache OpenNLP + Lucene ICU + ONNX GLiNER, adding `0 MB` extra daytime RAM
     and `0` OOM risk.
2. **Two-speed chunking resolving Gap 136 (#40) (`llm-embed` 1k daytime / 8k
   `Heavy-Native-AI`).**
   * During daytime live indexing, `llm-embed` remains strictly capped at
     `0.80 GB` and `1,024`-token context (`chunking.day_max_tokens = 1024`),
     using exact Qwen BPE subword tokenization in Java (Gap 137 (#41)) with
     overlapping `512`-token windows (`64`-token overlap) so zero sentences are
     ever silently truncated.
   * For long posts exceeding `1,024` tokens, a durable Temporal job runs full
     `8,192`-token late chunking (`C20.6`, `chunking.max_tokens = 8000`) inside
     the `Heavy-Native-AI` worker window (`2.90 GB` pure-native RSS budget,
     ADR-0087; `~1.20 GB` RSS for 8k context) and atomically replaces the
     provisional daytime chunk vectors with full 8k late-chunk vectors.

## Alternatives considered

* **Load all CoreNLP annotators simultaneously in `Heavy-JVM`:** Rejected; peak
  `2.5 GB` CoreNLP + `307 MB` online lookup stubs (`2,867 MB`) risks exceeding
  `-Xmx2560m` and triggering `-XX:+ExitOnOutOfMemoryError`.
* **Load CoreNLP into the daytime `worker` container:** Rejected; exceeds the
  `13.00 GB` cap or requires cutting ~`550 MB` from daytime caches.
* **Expand daytime `llm-embed` to `1.20 GB`:** Rejected; shrinks the daytime
  extra-job ceiling from `1.50 GB` to `1.10 GB`.
* **Retire `8,192`-token late chunking (`C20.6`):** Rejected; long technical
  forum guides benefit materially from full-document late chunking when run
  safely inside `Heavy-Native-AI`.

## Consequences

* Every post receives full Stanford CoreNLP coreference, OpenIE, and dependency
  enrichment (inside `<= 2,253 MB` staged `Heavy-JVM` heap) plus exact Qwen BPE
  zero-truncation chunking, with long posts upgraded to full 8k late chunking
  in `Heavy-Native-AI`.
* Daytime memory stays untouched and Part 34's `13.00 GB` proof holds exactly.
