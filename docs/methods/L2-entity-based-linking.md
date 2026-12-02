# Family L2: entity-based linking

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family generates and scores internal-link candidates from shared
entities (C3) and multi-hop paths in the Apache AGE knowledge graph
(ADR-0010), complementing lexical and dense retrieval (L1).

All ten methods in this family are researched from primary peer-reviewed
papers (Appendix A step 4). Every method is implemented clean-room in Java
over Apache AGE and OpenSearch from the published idea only, with no copied
code or wording.

## Weight balance (ADR-0017)

Every method in L2 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L2.1 | Shared salient entity Jaccard overlap | Paper-inspired (Xiong et al. 2017) | 0.14 | 0.04 | 0.24 | 0.28 |
| L2.2 | Inverse-document-frequency entity weighting | Paper-inspired (Dalton et al. 2014) | 0.12 | 0.04 | 0.22 | 0.26 |
| L2.3 | One-hop knowledge-graph relation bridge | Paper-inspired (Xiong et al. 2017) | 0.11 | 0.04 | 0.20 | 0.24 |
| L2.4 | Meta-path similarity (PathSim) | Paper-inspired (Sun et al. 2011) | 0.10 | 0.03 | 0.18 | 0.22 |
| L2.5 | Personalized PageRank over entity-page graph | Paper-inspired (Haveliwala 2002) | 0.10 | 0.03 | 0.18 | 0.22 |
| L2.6 | Wikidata taxonomic sibling and parent-child linking | Paper-inspired (Wu et al. 2020) | 0.07 | 0.02 | 0.14 | 0.18 |
| L2.7 | Primary-to-supporting entity focus match | Paper-inspired (Dunietz & Gillick 2014) | 0.13 | 0.04 | 0.24 | 0.28 |
| L2.8 | Entity-definition destination boost | Paper-inspired (Xiong et al. 2017 SIGIR) | 0.09 | 0.03 | 0.18 | 0.22 |
| L2.9 | Cross-entity co-occurrence PMI scoring | Paper-inspired (Church & Hanks 1990) | 0.07 | 0.02 | 0.14 | 0.18 |
| L2.10 | Entity-type compatibility scoring | Paper-inspired (Hogan et al. 2021) | 0.07 | 0.02 | 0.14 | 0.18 |

## Methods

### L2.1 Shared salient entity Jaccard overlap

* **Origin:** paper-inspired (Xiong, Power & Callan 2017).
* **What it does:** Scores candidate destination pages by salience-weighted
  Jaccard overlap between the source post's C3.6 entities and the
  destination page's C3.6 entities in Apache AGE (ADR-0010).
* **Sources:** Chenyan Xiong, Russell Power, and Jamie Callan, *Explicit
  Semantic Ranking for Academic Search via Knowledge Graph Embedding*, WWW
  2017 (https://doi.org/10.1145/3038912.3052558).
* **Clean-room note:** Computes weighted set overlap directly in Java over
  C3.6 salience scores without training a separate KG embedding model.
* **Settings:** `linking.entity_overlap_min_salience` (default 0.15, limits
  0.05 to 0.40).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Core
  direct entity-overlap signal.
* **Tests:** two pages sharing three high-salience entities score near 1.0;
  disjoint pages score 0.0.
* **Verified:** 2026-12-02.

### L2.2 Inverse-document-frequency entity weighting

* **Origin:** paper-inspired (Dalton, Dietz & Allan 2014).
* **What it does:** Weights each shared entity by its inverse page
  frequency across the 60,000+ thread forum so sharing a specific technical
  model or concept contributes far more than sharing a broad forum-wide term.
* **Sources:** Jeffrey Dalton, Laura Dietz, and James Allan, *Entity Query
  Feature Expansion using Knowledge Base Links*, ACM SIGIR 2014
  (https://doi.org/10.1145/2600428.2609628).
* **Clean-room note:** Standard IDF-weighted entity overlap in Java over
  PostgreSQL entity-frequency counts.
* **Settings:** `linking.entity_max_df_share` (default 0.25, limits 0.05
  to 0.50).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26.
  Prevents ubiquitous entities from generating noisy links.
* **Tests:** a rare shared entity outscores a common entity appearing on
  20% of threads.
* **Verified:** 2026-12-02.

### L2.3 One-hop knowledge-graph relation bridge

* **Origin:** paper-inspired (Xiong, Power & Callan 2017).
* **What it does:** Traverses `entity relates to entity` edges (from C3.2)
  in Apache AGE (ADR-0010) to find destination pages centered on entities
  directly related to the source post's central entities, even when the two
  pages share no exact entity.
* **Sources:** Chenyan Xiong et al., *Explicit Semantic Ranking*, WWW 2017
  (https://doi.org/10.1145/3038912.3052558).
* **Clean-room note:** Direct Cypher 1-hop traversal in Apache AGE with
  edge-confidence weighting in Java.
* **Settings:** `linking.kg_bridge_min_edge_score` (default 0.40, limits
  0.20 to 0.80).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24.
  Recovers topically adjacent links across related concepts.
* **Tests:** links a page about entity A to a page about related entity B
  connected by a high-confidence edge.
* **Verified:** 2026-12-02.

### L2.4 Meta-path similarity (PathSim)

* **Origin:** paper-inspired (Sun et al. 2011).
* **What it does:** Evaluates symmetric PathSim similarity over the
  `Page -> Entity -> Entity -> Page` meta-path in Apache AGE, favoring
  destination pages that share comparable entity connectivity rather than
  hub pages with thousands of generic edges.
* **Sources:** Yizhou Sun, Jiawei Han, Xifeng Yan, Philip S. Yu, and
  Tianyi Wu, *PathSim: Meta Path-Based Top-K Similarity Search in
  Heterogeneous Information Networks*, VLDB 2011
  (https://doi.org/10.14778/3402707.3402736).
* **Clean-room note:** Standard symmetric meta-path normalization computed
  in Java over Apache AGE adjacency lists.
* **Settings:** `linking.pathsim_max_degree` (default 500, limits 100 to
  2000).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
  Balances path recall against hub-page bias.
* **Tests:** penalizes an overly broad hub entity relative to a tightly
  matched peer entity.
* **Verified:** 2026-12-02.

### L2.5 Personalized PageRank over entity-page graph

* **Origin:** paper-inspired (Haveliwala 2002).
* **What it does:** Runs bounded-iteration Personalized PageRank seeded at
  the source post's salient entities over the Apache AGE entity-page
  bipartite graph to rank destination pages by multi-path topical proximity.
* **Sources:** Taher H. Haveliwala, *Topic-Sensitive PageRank*, WWW 2002
  (https://doi.org/10.1145/511446.511513).
* **Clean-room note:** Standard power-iteration Personalized PageRank in
  Java over a bounded local subgraph.
* **Settings:** `linking.ppr_damping` (default 0.85, limits 0.70 to 0.95),
  `linking.ppr_iterations` (default 15, limits 5 to 30).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Captures
  multi-path entity relatedness smoothly.
* **Tests:** converges within 15 iterations and ranks strongly connected
  entity neighbors above distant nodes.
* **Verified:** 2026-12-02.

### L2.6 Wikidata taxonomic sibling and parent-child linking

* **Origin:** paper-inspired (Wu et al. 2020).
* **What it does:** Uses the filtered local Wikidata subset (C3.4) to score
  links between pages whose linked QIDs share an `instance-of`,
  `subclass-of`, or `part-of` relationship (for example linking a specific
  component thread to its parent system guide).
* **Sources:** Ledell Wu et al., *Scalable Zero-shot Entity Linking with
  Dense Entity Retrieval*, EMNLP 2020
  (https://aclanthology.org/2020.emnlp-main.519/).
* **Clean-room note:** Looks up taxonomic edges in Meanders' local Wikidata
  subset table in PostgreSQL.
* **Settings:** `linking.wikidata_max_taxonomic_hops` (default 2, limits 1
  to 3).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Adds
  clean parent-child and sibling structure.
* **Tests:** links a child-entity page to its parent-class page when both
  are linked in the local Wikidata subset.
* **Verified:** 2026-12-02.

### L2.7 Primary-to-supporting entity focus match

* **Origin:** paper-inspired (Dunietz & Gillick 2014).
* **What it does:** Scores the asymmetric "learn more" pattern: high score
  when an entity mentioned with *moderate* salience in the source post is
  the *primary* salient entity (C3.6) of the destination page, giving
  readers a natural deep-dive link.
* **Sources:** Jesse Dunietz and Daniel Gillick, *A New Entity Salience
  Task with Millions of Training Examples*, EACL 2014
  (https://aclanthology.org/E14-4040/).
* **Clean-room note:** Computes asymmetric salience-ratio scoring in Java
  over C3.6 outputs.
* **Settings:** `linking.dest_primary_min_salience` (default 0.35, limits
  0.20 to 0.60).
* **Weight:** start 0.13, floor 0.04, ceiling 0.24, share cap 0.28. Directly
  models the most useful internal-link direction for readers.
* **Tests:** a destination whose primary entity (salience 0.70) is a
  secondary mention (0.15) in the source outscores the reverse direction.
* **Verified:** 2026-12-02.

### L2.8 Entity-definition destination boost

* **Origin:** paper-inspired (Xiong, Callan & Liu 2017).
* **What it does:** Boosts candidate destination pages that explain or
  define the shared entity (high C3.9 explanation completeness and C2 claim
  density) rather than merely mentioning it in passing.
* **Sources:** Chenyan Xiong, Jamie Callan, and Tie-Yan Liu, *Word-Entity
  Duet Representations for Document Ranking*, ACM SIGIR 2017
  (https://doi.org/10.1145/3077136.3080768).
* **Clean-room note:** Combines C3.9 completeness and C2 claim count per
  entity in Java.
* **Settings:** `linking.min_dest_entity_claims` (default 2, limits 1 to
  5).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Ensures
  links land on substantive reference pages.
* **Tests:** a page with 4 claims explaining the entity outscores a page
  that only mentions the entity's name once.
* **Verified:** 2026-12-02.

### L2.9 Cross-entity co-occurrence PMI scoring

* **Origin:** paper-inspired (Church & Hanks 1990).
* **What it does:** Scores destination pages whose primary entities have
  high Pointwise Mutual Information (PMI) with the source post's primary
  entities across the forum corpus, capturing strong domain associations even
  when no explicit relation edge was extracted.
* **Sources:** Kenneth Ward Church and Patrick Hanks, *Word Association
  Norms, Mutual Information, and Lexicography*, Computational Linguistics
  1990 (https://aclanthology.org/J90-1003/).
* **Clean-room note:** Standard positive PMI computed in Java over corpus
  entity co-occurrence counts.
* **Settings:** `linking.pmi_min_cooccurrences` (default 5, limits 2 to
  20).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Captures
  implicit forum-specific entity associations.
* **Tests:** strongly co-occurring domain entities yield positive PMI;
  independent entities yield zero.
* **Verified:** 2026-12-02.

### L2.10 Entity-type compatibility scoring

* **Origin:** paper-inspired (Hogan et al. 2021).
* **What it does:** Checks that the entity type of the source mention
  matches the entity type of the destination page's primary entity in Apache
  AGE, down-scoring false matches between homonyms of different types (for
  example a product name vs. a place name).
* **Sources:** Aidan Hogan et al., *Knowledge Graphs*, ACM Computing Surveys
  2021 (https://doi.org/10.1145/3447772).
* **Clean-room note:** Direct type-compatibility check in Java over C3.1
  entity types.
* **Settings:** `linking.type_mismatch_penalty` (default 0.50, limits 0.20
  to 0.90).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Prevents
  homonym-driven bad link suggestions.
* **Tests:** matching entity types score 1.0; mismatched types are penalized
  by `type_mismatch_penalty`.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l2.<number>` (for example `methods.l2.1`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), candidate counts returned, and graph-traversal depth stats.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for L2.1 to L2.10? Recommendation:
   approve them as starting points for the autotuner.
