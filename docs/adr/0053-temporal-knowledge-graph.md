# ADR-0053: Temporal knowledge graph with valid-time edges

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 6 (`docs/spec/06-language-and-retrieval.md`) and ADR-0010 store the forum
knowledge graph in Apache AGE, while part 21 (`docs/spec/21-search-model.md`)
models search trends and content decay. Without valid-time intervals on graph
edges, the graph conflates historical mentions and superseded links with
current structure, preventing accurate trend velocity and decay signals.

## Decision

Add **valid-time temporal intervals** to the Apache AGE knowledge graph in part
6 and feed trend and decay signals to part 21 (`REQ-21-071` and `REQ-21-072`),
aligning with ADR-0044's bitemporal timestamp contract (`REQ-14-077`):

1. **Valid-time edge properties:** Every `mentions`, `links_to`, and
   `relates_to` edge in Apache AGE carries `valid_from` (required ISO-8601 UTC
   timestamp), `valid_to` (nullable; `null` means currently active), and
   `recorded_at` (system assertion time). Removing a link or editing a post
   closes `valid_to` rather than deleting historical edges.
2. **Trend and decay signals to `search_model`:** The `knowledge` module
   exposes point-in-time graph snapshots and computed entity/edge velocity and
   half-life decay features through its public module API to `search_model`
   (part 21; no cross-schema reads per `REQ-21-069`).
3. **Module ownership and feature flag:** Owned by `knowledge` (graph storage)
   and consumed by `search_model` (no new module); gated by OpenFeature flag
   `knowledge.temporal_graph` (ADR-0028), off by default until phase 2.

## Alternatives considered

* **Overwrite edges in place:** Destroys historical link topology and prevents
  leakage-free point-in-time backtesting.
* **Separate temporal graph database:** Rejected for memory cap (ADR-0034) and
  ADR-0010 (Apache AGE is the sole graph store).

## Consequences

* Enables point-in-time graph queries, leakage-free backtesting, and entity
  trend/decay features in `search_model`.
* Amends `docs/spec/06-language-and-retrieval.md`, `docs/spec/21-search-model.md`,
  and `docs/traceability/21-search-model.md`.
* Open question: Should the default decay half-life for entity trend velocity
  be `90` days (`knowledge.temporal.decay_half_life_days = 90`) (proposed: yes,
  90 days to balance seasonal forum topics against stale threads; owner to
  confirm on ADR acceptance)?
