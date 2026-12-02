# ADR-0045: RotatE and ComplEx knowledge graph embeddings (techniques 29 and 30)

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 6 (`docs/spec/06-language-and-retrieval.md`) specifies the Apache AGE
knowledge graph (ADR-0010) and 28 language, retrieval, and graph techniques.
Structural graph link prediction — inferring missing entity relations and
identifying semantically compatible link targets that lack lexical overlap —
requires relation-aware knowledge graph embeddings capable of modeling
symmetric, antisymmetric, inverse, and compositional relations.

## Decision

Add **RotatE** (technique 29) and **ComplEx** (technique 30) to part 6
(`docs/spec/06-language-and-retrieval.md`) and its traceability matrix
(`docs/traceability/06-language-and-retrieval.md`, `REQ-06-049` and
`REQ-06-050`):

1. **Shared graph snapshot and training:** Both RotatE (complex-space rotation
   for composition/inversion/antisymmetry) and ComplEx (Hermitian dot product
   for symmetry/antisymmetry) train offline on the same immutable Apache AGE
   graph snapshot using self-adversarial negative sampling inside the ephemeral
   batch worker (never in the core Spring Boot web JVM).
2. **Module ownership and serving:** Entity and relation embeddings are owned
   by the `knowledge` module schema and served exclusively through its public
   module API (no cross-schema reads).
3. **Learned fusion via feature store:** Link-prediction scores from techniques
   29 and 30 are exposed as versioned features in the ranking feature store
   (part 8) so the downstream LTR ranker learns their weights rather than using
   hand-tuned linear fusion.
4. **Feature flags and gain rule:** Both techniques are gated by OpenFeature
   flags (`knowledge.rotate_embeddings`, `knowledge.complex_embeddings`) set to
   **off by default** per ADR-0028, and may only be enabled when offline
   evaluation satisfies the technique 14 gain rule.
5. **Clean-room note:** Implements the published RotatE (Sun et al., ICLR 2019)
   and ComplEx (Trouillon et al., ICML 2016) scoring ideas in clean-room Java
   without copying external code or wording.

## Alternatives considered

* **TransE alone:** Cannot model symmetric or 1-to-N forum entity relations.
* **Hand-weighted score blending:** Fragile across domains; learned fusion in
  the LTR feature store adapts automatically from search outcomes.
* **Dedicated graph embedding service:** Rejected to preserve the 13 GB memory
  cap (ADR-0034) and modular-monolith boundaries (part 3).

## Consequences

* Adds two offline, flag-gated graph link-prediction features to the ranking
  pipeline without adding a new module or new always-on container.
* Amends `docs/spec/06-language-and-retrieval.md` and
  `docs/traceability/06-language-and-retrieval.md`.
* Open question: Should initial embedding dimension default to `d = 128`
  (proposed: yes, `d = 128` with `knowledge.embeddings.dim` configurable in
  settings; owner to confirm on ADR acceptance)?
