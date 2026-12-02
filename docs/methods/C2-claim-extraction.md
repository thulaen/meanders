# Family C2: claim and fact extraction

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family pulls single, verifiable statements out of forum threads and
submitted drafts, attaches quantitative and temporal qualifiers, scores
factual check-worthiness, and merges semantically equivalent claims into
canonical units. It is the primary home of NLP technique 9 (claim and fact
extraction) and feeds family C1's information gain audit.

All ten methods in this family are researched from primary patent and paper
sources (Appendix A step 2). Every method is implemented clean-room from the
published idea only. No claims, formulas, code, or wording are copied, and
this catalog never states that any search engine uses any patent. Patent
status is what Google Patents showed on 2026-12-02 and is not a legal
opinion.

## Weight balance (ADR-0017)

Every method in C2 contributes a scored extraction or merge signal with a
proposed starting weight, floor, ceiling, and share cap. Starting weights
sum to 1.00 across all ten methods; no method can be set to zero or switched
off by an agent or meta-algorithm (only the owner may disable a method for
safety via M1.10). Starting weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C2.1 | Sentence-to-clause atomic decomposition | Paper-inspired (Min et al. 2023; Del Corro & Gemulla 2013) | 0.14 | 0.04 | 0.24 | 0.28 |
| C2.2 | Lexical-syntactic relation triple extraction | Paper-inspired (Fader et al. 2011) | 0.10 | 0.03 | 0.18 | 0.22 |
| C2.3 | Zero-shot relation extraction | Paper-inspired (Zaratiana et al. 2024) | 0.12 | 0.04 | 0.22 | 0.26 |
| C2.4 | Bootstrapped attribute-value pattern extraction | Patent-inspired (`US9558186B2`) | 0.08 | 0.03 | 0.16 | 0.20 |
| C2.5 | POS-chunked SVO extraction | Patent-inspired (`US10002129B1`) | 0.07 | 0.02 | 0.14 | 0.18 |
| C2.6 | Entity-proximity fact confidence scoring | Patent-inspired (`US9424524B2`) | 0.08 | 0.03 | 0.16 | 0.20 |
| C2.7 | Numeric, unit, and date-qualifier extraction | Paper-inspired (Min et al. 2023) | 0.10 | 0.03 | 0.18 | 0.22 |
| C2.8 | Check-worthy factual claim scoring | Paper-inspired (Hassan et al. 2017) | 0.11 | 0.03 | 0.20 | 0.24 |
| C2.9 | Dense-embedding claim clustering | Paper-inspired (Reimers & Gurevych 2019) | 0.12 | 0.04 | 0.22 | 0.26 |
| C2.10 | Bidirectional entailment claim merging | Paper-inspired (Bowman et al. 2015) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### C2.1 Sentence-to-clause atomic decomposition

* **Origin:** paper-inspired (Min et al. 2023; Del Corro & Gemulla 2013).
* **What it does:** Breaks compound and complex sentences into atomic,
  single-proposition statements using Apache OpenNLP sentence and clause
  boundaries so each claim carries one checkable fact rather than a bundle
  of unrelated assertions.
* **Sources:**
  * Sewon Min et al., *FActScore: Fine-grained Atomic Evaluation of Factual
    Precision in Long Form Text Generation*, EMNLP 2023
    (https://arxiv.org/abs/2305.14251).
  * Luciano Del Corro and Rainer Gemulla, *ClausIE: Clause-Based Open
    Information Extraction*, WWW 2013
    (https://doi.org/10.1145/2488388.2488420).
* **Clean-room note:** Uses the published idea of decomposing sentences into
  minimal atomic clauses. Implemented independently in Java with Apache
  OpenNLP chunking and deterministic clause-splitting rules (no LLM API
  calls, per non-goals).
* **Settings:** `claims.max_atomic_tokens` (default 35, limits 15 to 60).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Foundational
  step for every downstream claim comparison in C1.
* **Tests:** a two-clause compound sentence splits into two atomic claims
  preserving the shared subject. A simple single-fact sentence stays intact.
* **Verified:** 2026-12-02.

### C2.2 Lexical-syntactic relation triple extraction

* **Origin:** paper-inspired (Fader, Soderland & Etzioni 2011).
* **What it does:** Extracts `(subject, relation, object)` triples from
  verb-centered phrases using syntactic POS constraints and lexical
  coherence filters over Apache OpenNLP tags, avoiding incoherent or
  uninformative relation strings.
* **Sources:** Anthony Fader, Stephen Soderland, and Oren Etzioni,
  *Identifying Relations for Open Information Extraction*, EMNLP 2011
  (https://aclanthology.org/D11-1142/).
* **Clean-room note:** Uses the published syntactic-and-lexical constraint
  approach for verb-mediated relation phrases. Implemented independently in
  Java over OpenNLP POS tags.
* **Settings:** `claims.reverb_min_relation_freq` (default 2, limits 1 to
  10).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Fast,
  transparent CPU-friendly triple extraction.
* **Tests:** "A 6 kW unit heats a 120 m² home" extracts `(6 kW unit, heats,
  120 m² home)`. Vague filler verbs are filtered out.
* **Verified:** 2026-12-02.

### C2.3 Zero-shot relation extraction

* **Origin:** paper-inspired (Zaratiana et al. 2024; brief NLP technique 2).
* **What it does:** Runs a local GLiNER-family zero-shot span/relation model
  through ONNX Runtime (Java) to extract typed entity-relation pairs across
  arbitrary forum topics without requiring a fixed, pre-trained schema.
* **Sources:** Urchade Zaratiana et al., *GLiNER: Generalist Model for Named
  Entity Recognition using Bidirectional Transformer*, NAACL 2024
  (https://aclanthology.org/2024.naacl-long.300/).
* **Clean-room note:** Uses the published zero-shot span representation
  approach via ONNX Runtime in Java, consuming entity spans from C3 and
  configurable relation labels from settings.
* **Settings:** `claims.zeroshot_min_score` (default 0.50, limits 0.30 to
  0.85).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. High
  recall across broad forum topics where syntactic patterns miss implicit
  relations.
* **Tests:** extracts a typed relation between two entities in an unseen
  domain above the confidence threshold; drops low-confidence noise.
* **Verified:** 2026-12-02.

### C2.4 Bootstrapped attribute-value pattern extraction

* **Origin:** patent-inspired (`US9558186B2`).
* **What it does:** Uses known seed attribute-value facts from structured
  forum threads to discover recurring surface patterns across other threads
  in the same topic group, extracting additional attribute-value facts (such
  as specs, dimensions, or costs) into the claim store.
* **Sources:** Patent `US9558186B2`, *Unsupervised extraction of facts*,
  assignee Google LLC, filed 2014-08-14, granted 2017-01-31, status on
  2026-12-02: Expired - Lifetime (expired 2025-11-07). Claims cover
  identifying an attribute-value fact in one document, finding contextual
  patterns around it in another document, and using those patterns to extract
  new attribute-value facts into a repository. (Read claims 1–5 on Google
  Patents; did not read claims 6–20 or the specification body.)
* **Clean-room note:** Uses the published idea of bootstrapping contextual
  patterns from seed attribute-value pairs. Implemented independently in Java
  over Meanders' forum index with configurable pattern precision thresholds.
* **Settings:** `claims.pattern_min_support` (default 3, limits 2 to 10).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Strong
  for recurring spec-sheet and product-comparison threads.
* **Tests:** a pattern discovered from 3 seed spec threads extracts the same
  attribute from a 4th thread.
* **Verified:** 2026-12-02.

### C2.5 POS-chunked SVO extraction

* **Origin:** patent-inspired (`US10002129B1`).
* **What it does:** Segments POS-tagged sentences into subject, verb, and
  object chunks to capture canonical declarative statements even when clauses
  contain appositives or modifiers.
* **Sources:** Patent `US10002129B1`, *System and method for extracting
  information from unstructured text*, assignee Wipro Ltd, filed 2017-03-30,
  granted 2018-06-19, status on 2026-12-02: Active. Claims cover tagging PoS
  tokens and applying a BIO-annotated ML chunker trained on SVO span data.
  (Read claims 1–3 on Google Patents; did not read claims 4–15 or the
  specification body.)
* **Clean-room note:** Inspired by the published idea of direct SVO chunking
  over POS tags. Because `US10002129B1` is Active, Meanders implements this
  independently using deterministic Apache OpenNLP noun/verb-phrase chunk
  grammars rather than a BIO-annotated SVO-trained ML chunker.
* **Settings:** `claims.svo_max_chunk_tokens` (default 12, limits 6 to 24).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Complements
  C2.2 on modifier-heavy sentences.
* **Tests:** extracts subject, verb, and object chunks cleanly on a fixture
  of declarative forum sentences.
* **Verified:** 2026-12-02.

### C2.6 Entity-proximity fact confidence scoring

* **Origin:** patent-inspired (`US9424524B2`).
* **What it does:** Scores the topical relevance and extraction confidence
  of each candidate claim based on its token distance to the page's primary
  entities (from C3) and topic anchor, down-weighting tangential side remarks.
* **Sources:** Patent `US9424524B2`, *Extracting facts from unstructured
  text*, assignee Qbase LLC, filed 2014-12-02, granted 2016-08-23, status on
  2026-12-02: Active. Claims cover extracting entity, topic, and fact
  identifiers via a weighted fact-template database and scoring confidence
  using spatial distance between them. (Read claims 1–4 on Google Patents;
  did not read claims 5–17 or the specification body.)
* **Clean-room note:** Inspired by the published idea of weighting extracted
  facts by proximity to key entities. Because `US9424524B2` is Active,
  Meanders does not use a fact-template keyword database; it computes a
  simple exponential token-distance decay from C3 entity spans in Java.
* **Settings:** `claims.proximity_decay_tokens` (default 40, limits 15 to
  100).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Keeps
  off-topic forum banter out of the core claim map.
* **Tests:** a claim adjacent to the primary entity scores higher than a
  claim 150 tokens away in an unrelated footnote.
* **Verified:** 2026-12-02.

### C2.7 Numeric, unit, and date-qualifier extraction

* **Origin:** paper-inspired (Min et al. 2023).
* **What it does:** Extracts structured numbers, measurement units, ranges,
  and date or version qualifiers attached to each atomic claim. Feeds C1's
  precision comparison (a precise primary-source figure beats a rounded
  consensus claim) and C12's freshness checks.
* **Sources:** Sewon Min et al., *FActScore*, EMNLP 2023
  (https://arxiv.org/abs/2305.14251).
* **Clean-room note:** Independently designed Java regex and ICU unit/date
  normalizer attached to atomic claims.
* **Settings:** `claims.normalize_units` (default true).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Directly
  powers information-gain precision checks in C1.
* **Tests:** "costs \$120 per month as of 2026" extracts value `120`, unit
  `USD/month`, and qualifier `2026`.
* **Verified:** 2026-12-02.

### C2.8 Check-worthy factual claim scoring

* **Origin:** paper-inspired (Hassan et al. 2017).
* **What it does:** Scores each atomic statement on whether it makes a
  checkable factual claim (concrete numbers, specs, causal effects, or
  verifiable conditions) versus filler, opinion, or rhetorical fluff.
  Statements below the threshold are excluded from C1's claim map.
* **Sources:** Naeemul Hassan et al., *Toward Automated Fact-Checking:
  Detecting Check-worthy Factual Claims by ClaimBuster*, ACM KDD 2017
  (https://doi.org/10.1145/3097983.3098131).
* **Clean-room note:** Uses the published concept of scoring factual
  check-worthiness. Implemented independently in Java using Tribuo features
  (POS, entity count, numeric presence, hedging markers).
* **Settings:** `claims.checkworthy_min_score` (default 0.45, limits 0.25
  to 0.75).
* **Weight:** start 0.11, floor 0.03, ceiling 0.20, share cap 0.24. Prevents
  non-factual filler from inflating or diluting claim counts.
* **Tests:** a concrete spec sentence scores above 0.70; a vague opinion
  scores below 0.30.
* **Verified:** 2026-12-02.

### C2.9 Dense-embedding claim clustering

* **Origin:** paper-inspired (Reimers & Gurevych 2019).
* **What it does:** Embeds atomic claims with `Qwen3-Embedding-0.6B` (full
  1024 dimensions, per the handoff brief) and clusters claims whose cosine
  similarity exceeds the merge threshold so paraphrased versions of the same
  fact group together before deduplication.
* **Sources:** Nils Reimers and Iryna Gurevych, *Sentence-BERT: Sentence
  Embeddings using Siamese BERT-Networks*, EMNLP 2019
  (https://aclanthology.org/D19-1410/).
* **Clean-room note:** Uses published bi-encoder cosine clustering over
  Meanders' local `llama.cpp` embedding server and OpenSearch (ADR-0009).
* **Settings:** `claims.cluster_cosine_threshold` (default 0.86, limits
  0.75 to 0.94).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Essential
  for merging paraphrased consensus claims across pages.
* **Tests:** two paraphrases of the same heat-pump sizing fact cluster
  together; two distinct facts stay separate.
* **Verified:** 2026-12-02.

### C2.10 Bidirectional entailment claim merging

* **Origin:** paper-inspired (Bowman et al. 2015).
* **What it does:** Verifies candidate claim pairs inside a C2.9 cluster
  using a lightweight local NLI classifier (ONNX Runtime) or `Qwen3-Reranker-0.6B`
  entailment check. Merges two claims only when they mutually entail each
  other; flags asymmetric entailment as a refinement (more specific gain
  claim) and flags opposition as a contradiction (feeding L17.3).
* **Sources:** Samuel R. Bowman et al., *A large annotated corpus for
  learning natural language inference*, EMNLP 2015
  (https://aclanthology.org/D15-1075/).
* **Clean-room note:** Uses the published bidirectional-entailment equivalence
  principle, implemented independently on Meanders' local ONNX/reranker
  inference stack.
* **Settings:** `claims.entailment_min_score` (default 0.70, limits 0.55 to
  0.90).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  false merges of contradicting or more-precise claims.
* **Tests:** mutually entailing paraphrases merge into one canonical claim;
  contradicting numeric claims are flagged as a contradiction instead of
  merged.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c2.<number>` (for example `methods.c2.1`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), claims extracted per document, merge rates, and contradiction
  counts.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for C2.1 to C2.10? Recommendation:
   approve them as starting points for the autotuner.
2. **Active patents (`US10002129B1`, `US9424524B2`) in C2.5 and C2.6.** Both
   methods use independent clean-room designs (OpenNLP chunk grammars and
   simple exponential token-distance decay). Do you want to keep both as
   designed? Recommendation: keep them.
