# ADR-0060: GraphRAG over the knowledge graph

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 6 (`docs/spec/06-language-and-retrieval.md`) stores entities and
bitemporal relations in Apache AGE (ADR-0010, ADR-0053), while the dashboard,
MCP toolkit, and coding agents frequently need global corpus-wide synthesis
(e.g., "which topic clusters are losing internal link equity?") as well as
entity-grounded local answers. Standard chunk retrieval misses multi-hop graph
structure and cannot answer global corpus questions reliably without
hallucination.

## Decision

Add **GraphRAG** (hierarchical community summaries + local and global search)
to part 6 (`docs/spec/06-language-and-retrieval.md`) and its traceability
matrix (`docs/traceability/06-language-and-retrieval.md`, `REQ-06-053` and
`REQ-06-054`):

1. **Owning module and lane:** Owned by `knowledge` (no new module).
   Hierarchical Leiden community detection and community-summary generation run
   in the **overnight** (or optional GPU worker) lane inside the ephemeral
   worker; local and global GraphRAG query serving runs **online** through the
   `knowledge` public API to the dashboard, MCP toolkit, and coding agents.
2. **Memory estimate (ADR-0034):** Overnight community-summary build <= 2.5 GB
   ephemeral RAM; online query serving <= 150 MB incremental heap inside the
   core JVM (reads precomputed summaries from PostgreSQL + OpenSearch hybrid
   retrieval per ADR-0052).
3. **Grounding citations and abstention rule:** Every GraphRAG answer must
   attach explicit grounding citations (post IDs, entity IDs, or community
   snapshot IDs). If supporting citation coverage falls below the configured
   confidence floor (`knowledge.graphrag.min_support_score`, default `0.60`),
   GraphRAG must **abstain** with an explicit insufficient-evidence response
   rather than fabricating an answer.
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `knowledge.graphrag` (ADR-0028, off by default); once shipped, the
   permanent kill switch lives in dashboard M1.10 (ADR-0028). Disabling it
   reverts dashboard/MCP queries to standard OpenSearch hybrid search; prior
   community summary snapshots remain versioned for instant rollback.
5. **Evaluation evidence plan:** Evaluated on a golden local-and-global QA
   benchmark measuring citation precision, faithfulness, and abstention
   accuracy before enabling.
6. **Data stored and retention:** Versioned community hierarchy and summaries
   stored in the `knowledge` schema in PostgreSQL, keeping the latest 3
   snapshots (or 90 days) per ADR-0044 retention conventions.
7. **Licence check (ADR-0021):** Leiden community detection implemented in
   clean-room Java 25 over JGraphT (EPL-2.0 / LGPL-2.1, GPL-3.0-or-later
   compatible per ADR-0021); summary generation uses an Apache-2.0 / MIT local
   LLM verified from primary sources before first use per ADR-0021.

## Alternatives considered

* **Chunk-only RAG without community summaries:** Fails global corpus-level
  aggregation queries.
* **External graph RAG SaaS:** Violates the home-network privacy rule (part 13,
  ADR-0019).

## Consequences

* Enables cited, abstention-safe local and global reasoning over the forum
  knowledge graph for the dashboard, MCP toolkit, and coding agents.
* Amends `docs/spec/06-language-and-retrieval.md` and
  `docs/traceability/06-language-and-retrieval.md`.
* Open question: Should the default GraphRAG abstention support floor be `0.60`
  (`knowledge.graphrag.min_support_score = 0.60`) (proposed: yes, `0.60` to
  strongly prefer abstention over unsupported claims; owner to confirm on ADR
  acceptance)?
