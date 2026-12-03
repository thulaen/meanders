# ADR-0066: Agentic episodic memory for coding agents in Aegis

Status: Accepted (online lookup placement superseded in part by ADR-0076; consolidation moved to worker by ADR-0087)
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

## Context

Part 23 (`docs/spec/23-aegis-and-quality-loop.md`) and ADR-0030 establish
Aegis as the defect and lessons system, while ADR-0037, ADR-0038, and ADR-0040
mandate 28 autonomous review skills and `GanitEvolve` across every agent
session. Without structured cross-session episodic memory, agents lose subtle
architectural context, repeated failure modes, and verified fix trajectories
between sessions.

## Decision

Add **agentic episodic memory** owned by `aegis` in part 23
(`docs/spec/23-aegis-and-quality-loop.md`) and its traceability matrix
(`docs/traceability/23-aegis-and-quality-loop.md`, `REQ-23-074` and
`REQ-23-075`):

1. **Owning module and lane:** Owned by `aegis` (no new module). Episode
   retrieval and recording run **online** via the `aegis` MCP/API surface
   (using the 15-minute local cache TTL from ADR-0044 when Aegis is
   unavailable); overnight consolidation/deduplication runs in the **overnight**
   batch lane.
2. **Memory estimate (ADR-0034):** Online serving <= 64 MB incremental heap
   inside the core JVM (PostgreSQL + OpenSearch hybrid search per ADR-0052);
   overnight consolidation <= 256 MB ephemeral RAM.
3. **Structured episodes feeding skills and `GanitEvolve`:** Each episode
   records redacted `defect_class`, `affected_paths`, `decision_summary`,
   `fix_outcome`, `lesson`, and `skill_tags`. The 28 review skills (ADR-0037)
   and `GanitEvolve` (ADR-0038) query top-k relevant episodes by path and defect
   class before reviewing or evolving code. Per AGENTS.md rule 11 and ADR-0019,
   unredacted Aegis data never enters the repository.
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `aegis.episodic_memory` (ADR-0028, off by default); once shipped, the
   permanent kill switch lives in dashboard M1.10 (ADR-0028). Disabling it
   reverts agents to static Aegis lesson reads without disrupting reviews or
   `GanitEvolve`.
5. **Evaluation evidence plan:** Measured by reduction in repeat defect rate
   and review-round count across agent sessions on the same codebase modules.
6. **Data stored and retention:** Redacted episode records stored in the
   `aegis` schema in PostgreSQL and indexed in OpenSearch, retained for 365
   days (`aegis.episodic.retention_days`, default `365`; superseded episodes
   archived to Parquet per ADR-0025).
7. **Licence check (ADR-0021):** Uses existing approved PostgreSQL, OpenSearch,
   and Java 25 stack; no new third-party runtime dependency or licence required.

## Alternatives considered

* **Storing raw agent transcripts in git:** Violates ADR-0019 privacy rules and
  bloats repository history.
* **External hosted agent-memory SaaS:** Violates the home-network privacy rule
  (part 13, ADR-0019).

## Consequences

* Gives all coding agents (Claude Code, Antigravity, and others) shared,
  redacted cross-session memory that directly sharpens the 28 review skills and
  `GanitEvolve`.
* Amends `docs/spec/23-aegis-and-quality-loop.md` and
  `docs/traceability/23-aegis-and-quality-loop.md`.
* Default active retention is `aegis.episodic.retention_days = 365` before
  Parquet archival (confirmed by owner on 2026-12-02). Open questions: none.
