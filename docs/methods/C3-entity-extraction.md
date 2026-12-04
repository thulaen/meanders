# Family C3: entity extraction and coverage

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family extracts entities and relations from forum posts and submitted
drafts, resolves coreferences, links mentions to a filtered local Wikidata
subset, scores entity salience and centrality, and measures how well a page
covers the entities of its topic. It is the primary home of NLP techniques
1, 2, 3, and 4 and feeds the Apache AGE knowledge graph (ADR-0010).

Nine methods in this family are researched from primary patent and paper
sources (Appendix A step 2), and one (C3.8) ports the entity-breadth check
from `ranking-craft.md` section 2. Every researched method is implemented
clean-room from the published idea only. No claims, formulas, code, or
wording are copied, and this catalog never states that any search engine
uses any patent. Patent status is what Google Patents showed on 2026-12-02
and is not a legal opinion.

## Weight balance (ADR-0017)

Every method in C3 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C3.1 | Zero-shot named entity recognition (GLiNER) | Paper-inspired (Zaratiana et al. 2024) | 0.14 | 0.04 | 0.24 | 0.28 |
| C3.2 | Zero-shot entity relation extraction | Paper-inspired (Zaratiana et al. 2024) | 0.08 | 0.03 | 0.16 | 0.20 |
| C3.3 | CoreNLP statistical coreference resolution | Paper-inspired (Clark & Manning 2016; ADR-0092, ADR-0097) | 0.09 | 0.03 | 0.18 | 0.22 |
| C3.4 | Wikidata local-subset entity linking | Paper-inspired (Wu et al. 2020) | 0.11 | 0.04 | 0.20 | 0.24 |
| C3.5 | Knowledge-base candidate disambiguation | Patent-inspired (`US9864808B2`) | 0.08 | 0.03 | 0.16 | 0.20 |
| C3.6 | Salient entity scoring | Patent-inspired (`US9619457B1`) | 0.12 | 0.04 | 0.22 | 0.26 |
| C3.7 | Central entity graph centrality | Patent-inspired (`US9009192B1`) | 0.10 | 0.03 | 0.18 | 0.22 |
| C3.8 | Topic-cluster entity breadth coverage | Owner-designed (`ranking-craft.md` section 2) | 0.12 | 0.04 | 0.22 | 0.26 |
| C3.9 | Entity-context explanation completeness | Paper-inspired (Dunietz & Gillick 2014) | 0.08 | 0.03 | 0.16 | 0.20 |
| C3.10 | Knowledge-graph entity gap score | Paper-inspired (Hogan et al. 2021) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### C3.1 Zero-shot named entity recognition (GLiNER)

* **Origin:** paper-inspired (Zaratiana et al. 2024; brief NLP technique 1).
* **What it does:** Runs a local GLiNER-family zero-shot NER model through
  ONNX Runtime (Java) to detect entity spans (people, products, gear,
  concepts, places, units, organizations, standards) across arbitrary forum
  topics without retraining per domain.
* **Sources:** Urchade Zaratiana et al., *GLiNER: Generalist Model for Named
  Entity Recognition using Bidirectional Transformer*, NAACL 2024
  (https://aclanthology.org/2024.naacl-long.300/).
* **Clean-room note:** Uses the published zero-shot span-matching NER
  approach executed in Java via ONNX Runtime with configurable entity type
  labels from settings.
* **Settings:** `entities.ner_min_score` (default 0.45, limits 0.25 to
  0.80).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Core
  entity extractor feeding the knowledge graph and all downstream C3 methods.
* **Tests:** extracts product, unit, and concept spans from a technical forum
  post; drops spans below the confidence floor.
* **Verified:** 2026-12-02.

### C3.2 Zero-shot entity relation extraction

* **Origin:** paper-inspired (Zaratiana et al. 2024; brief NLP technique 2).
* **What it does:** Identifies typed relationships between entity spans from
  C3.1 and writes `entity relates to entity` edges into the Apache AGE
  knowledge graph (ADR-0010), supporting C2's claim extraction and L2's
  entity-based linking.
* **Sources:** Urchade Zaratiana et al., *GLiNER*, NAACL 2024
  (https://aclanthology.org/2024.naacl-long.300/).
* **Clean-room note:** Implemented independently in Java via ONNX Runtime
  over C3.1 entity pairs and configurable relation labels.
* **Settings:** `entities.relation_min_score` (default 0.50, limits 0.30 to
  0.85).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Builds
  typed edges in the knowledge graph.
* **Tests:** extracts a typed relation between two co-occurring entities and
  records it in the graph fixture.
* **Verified:** 2026-12-02.

### C3.3 CoreNLP statistical coreference resolution

* **Origin:** paper-inspired (Clark & Manning 2016; brief NLP technique 4,
  ADR-0092, Gap 241 / ADR-0097).
* **What it does:** Links pronouns and nominal references ("it", "the unit",
  "that model") back to their antecedent entity spans so entity mention
  counts, salience scores (C3.6), and extracted claims (C2) attribute
  references to the right entity. Runs exclusively inside Stanford CoreNLP
  Pass 2 (`coref.algorithm=statistical`, `coref.md.type=dep`) in the isolated
  `Heavy-JVM` Java subprocess (Part 6, Part 34; zero ONNX coreference model)
  so 100 percent of native/heap memory frees on subprocess exit.
* **Sources:** Kevin Clark and Christopher D. Manning, *Improving Coreference
  Resolution by Learning Entity-Level Distributed Representations*, ACL 2016
  (https://aclanthology.org/P16-1061/).
* **Clean-room note:** Invokes Stanford CoreNLP (GPLv3, ADR-0021) Pass 2
  statistical coreference inside the isolated `Heavy-JVM` subprocess over
  Pass 1 persisted mentions, bounded by `nlp.corenlp.max_mentions_per_post`
  (Part 27, Gap 259) and `entities.coref_max_sentence_distance`.
* **Settings:** `entities.coref_max_sentence_distance` (default 5, limits 2
  to 10).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Prevents
  under-counting entities referred to by pronouns.
* **Tests:** resolves "it" in sentence 2 to the named product in sentence 1
  using CoreNLP Pass 2 statistical coref with zero ONNX dependency.
* **Verified:** 2026-12-04.

### C3.4 Wikidata local-subset entity linking

* **Origin:** paper-inspired (Wu et al. 2020; brief NLP technique 3).
* **What it does:** Links extracted entity mentions to canonical Wikidata
  QIDs using a filtered local Wikidata subset and cached lookups (never the
  full dump, per the handoff brief). Computes bi-encoder cosine similarity
  between the mention context and local entity descriptions using
  `Qwen3-Embedding-0.6B` and OpenSearch (ADR-0009).
* **Sources:** Ledell Wu et al., *Scalable Zero-shot Entity Linking with
  Dense Entity Retrieval*, EMNLP 2020
  (https://aclanthology.org/2020.emnlp-main.519/).
* **Clean-room note:** Uses the published dense bi-encoder entity-retrieval
  approach over Meanders' local `llama.cpp` embeddings and OpenSearch index.
* **Settings:** `entities.linking_min_cosine` (default 0.72, limits 0.55 to
  0.90).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Gives
  entities stable canonical IDs across 60,000+ threads.
* **Tests:** links an ambiguous product name to the matching local Wikidata
  entry; leaves unknown forum-only jargon unlinked rather than force-linking.
* **Verified:** 2026-12-02.

### C3.5 Knowledge-base candidate disambiguation

* **Origin:** patent-inspired (`US9864808B2`).
* **What it does:** When a surface form matches multiple candidate entities
  in the local knowledge base, ranks the candidates by contextual overlap
  with the other entities already detected on the same page and selects the
  top disambiguated entity.
* **Sources:** Patent `US9864808B2`, *Knowledge-based entity detection and
  disambiguation*, assignee Microsoft Technology Licensing LLC, filed
  2017-01-31, granted 2018-01-09, status on 2026-12-02: Expired - Fee
  Related. Claims cover enumerating candidate entities from a knowledge
  repository, ranking potential targets by match level, and selecting top
  matching entities. (Read claim 1 on Google Patents; did not read claims
  2–20 or the specification body.)
* **Clean-room note:** Uses the published idea of enumerating and ranking KB
  candidates by contextual fit. Implemented independently in Java using
  co-occurrence scores from the Apache AGE knowledge graph (ADR-0010).
* **Settings:** `entities.disambig_min_margin` (default 0.10, limits 0.05
  to 0.30).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Resolves
  polysemous terms across broad forum categories.
* **Tests:** disambiguates a shared acronym differently in a finance thread
  versus a technical hardware thread.
* **Verified:** 2026-12-02.

### C3.6 Salient entity scoring

* **Origin:** patent-inspired (`US9619457B1`).
* **What it does:** Scores each entity's salience (0.0 to 1.0) within a
  page based on its coreference cluster size (C3.3), early appearance in the
  H1 and opening paragraph, grammatical subject role, and bucketed mention
  frequency. Separates the page's primary subject entities from passing
  mentions.
* **Sources:** Patent `US9619457B1`, *Techniques for automatically
  identifying salient entities in documents*, assignee Google LLC, filed
  2014-07-16, granted 2017-04-11, status on 2026-12-02: Expired - Fee
  Related. Claims cover aligning document and abstract entity clusters to
  label salient entities and training a classifier using bucketed mention
  and head-word count features. (Read claim 1 on Google Patents; did not read
  claims 2–20 or the specification body.)
* **Clean-room note:** Uses the published idea of scoring entity salience
  from position, syntactic role, and mention-count features. Implemented
  independently in Java using Tribuo without document-abstract alignment
  corpora.
* **Settings:** `entities.salience_primary_threshold` (default 0.25, limits
  0.15 to 0.50).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Crucial
  for distinguishing what a page is *about* from incidental mentions.
* **Tests:** an entity in the H1 and repeated in every section scores higher
  than a one-off example entity in the last paragraph.
* **Verified:** 2026-12-02.

### C3.7 Central entity graph centrality

* **Origin:** patent-inspired (`US9009192B1`).
* **What it does:** Projects a page's detected entities onto the site's
  Apache AGE entity co-occurrence graph (ADR-0010) and computes weighted
  degree and PageRank centrality within the page's induced entity subgraph
  to identify the page's central entities.
* **Sources:** Patent `US9009192B1`, *Identifying central entities*,
  assignee Google LLC, filed 2011-06-03, granted 2015-04-14, status on
  2026-12-02: Active (expires 2031-11-26). Claims cover building an entity
  co-occurrence graph, filtering it to a resource's candidate entities,
  pruning disconnected nodes, and generating search queries for central
  entities. (Read claim 1 on Google Patents; did not read claims 2–33 or the
  specification body.)
* **Clean-room note:** Inspired by the published idea of using an entity
  co-occurrence subgraph to identify central entities. Because `US9009192B1`
  is Active, Meanders does not prune disconnected nodes into a second graph
  or generate search queries; it computes weighted PageRank directly over
  the page's Apache AGE entity neighborhood.
* **Settings:** `entities.centrality_damping` (default 0.85, limits 0.70 to
  0.95).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Captures
  graph-level topical centrality across the forum.
* **Tests:** tightly connected topical entities outscore isolated off-topic
  mentions.
* **Verified:** 2026-12-02.

### C3.8 Topic-cluster entity breadth coverage

* **Origin:** owner-designed (port of `ranking-craft.md` section 2, adapted
  per ADR-0005).
* **What it does:** Builds the expected core entity set for a topic from
  top-performing forum pages in the same topic cluster (and any external
  reference pages Claude submits through MCP tools, since Meanders has no
  live SERP). Scores what fraction of those core entities a draft covers in
  one pass, returning missing high-salience entities.
* **Sources:** `ranking-craft.md` section 2.
* **Clean-room note:** Not applicable. The method is the owner's own design,
  adapted for first-party data (ADR-0005).
* **Settings:** `entities.breadth_min_peer_share` (default 0.50, limits
  0.40 to 0.80; an entity appearing in at least this share of peer pages is
  considered core).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Directly
  measures completeness against peer coverage.
* **Tests:** a draft covering 8 of 10 core cluster entities scores 0.80 and
  lists the 2 missing entities.
* **Verified:** 2026-12-02.

### C3.9 Entity-context explanation completeness

* **Origin:** paper-inspired (Dunietz & Gillick 2014).
* **What it does:** Checks that each core entity mentioned in a draft is
  introduced with explanatory context (a defining clause, attribute, or
  relation in C2/C3.2) rather than dropped into a bare list of names.
* **Sources:** Jesse Dunietz and Daniel Gillick, *A New Entity Salience
  Task with Millions of Training Examples*, EACL 2014
  (https://aclanthology.org/E14-4040/).
* **Clean-room note:** Uses the published insight that meaningful entity
  coverage pairs mentions with predicative context; implemented
  independently in Java by checking each core entity against C2 claim
  participation.
* **Settings:** `entities.min_context_claims_per_core` (default 1, limits 1
  to 3).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Prevents
  keyword-stuffed entity name-dropping from inflating C3.8.
* **Tests:** an entity appearing in an explanatory claim scores 1.0; an
  entity listed without any predicate scores 0.0.
* **Verified:** 2026-12-02.

### C3.10 Knowledge-graph entity gap score

* **Origin:** paper-inspired (Hogan et al. 2021).
* **What it does:** Queries 1-hop neighbors of a page's central entities in
  the Apache AGE knowledge graph (ADR-0010) to find strongly related
  entities that the page omits, producing a normalized gap score and a
  ranked list of missing related concepts.
* **Sources:** Aidan Hogan et al., *Knowledge Graphs*, ACM Computing Surveys
  2021 (https://doi.org/10.1145/3447772).
* **Clean-room note:** Standard 1-hop neighborhood difference query over
  Meanders' Apache AGE knowledge graph.
* **Settings:** `entities.kg_gap_min_edge_weight` (default 0.30, limits
  0.15 to 0.70).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Surfaces
  structural topic gaps beyond single-page peers.
* **Tests:** a page covering entity A but omitting its high-weight neighbor
  entity B reports B as a top entity gap.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c3.<number>` (for example `methods.c3.1`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), entities extracted and linked per document, and entity-coverage
  score distributions.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for C3.1 to C3.10? Recommendation:
   approve them as starting points for the autotuner.
2. **Active patent (`US9009192B1`) in C3.7.** `US9009192B1` is Active until
   2031-11-26. C3.7 uses an independent PageRank centrality calculation over
   Apache AGE without pruning into a second graph or generating search
   queries. Do you want to keep C3.7 as designed? Recommendation: keep it.
