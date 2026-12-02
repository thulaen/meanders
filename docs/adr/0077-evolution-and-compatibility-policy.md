# ADR-0077: Evolution and compatibility policy

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "Accept" on 2026-12-02. Drafted by an
agent from the Phase 0 audit.

## Context

The owner wants v2, v3 and v4 to ship without regressions. The specification has
a rollback plan per migration (part 4) and a generation alias for the search
index (part 22 item 9), but no rule for event versions, model artifacts, the
HTTP API, flags or a permanent regression suite.

## Decision

1. **Database.** Every migration is expand and contract: add, backfill, switch,
   then drop in a later release. No destructive change in one step.
2. **Search index.** Versioned index names behind an alias. A reindex builds a
   new index, checks it, then swaps the alias atomically. The old index stays
   for the rollback window.
3. **Models and features.** A registry stores each artifact with a version, a
   hash, its training data snapshot and its feature schema. A query reads a
   pinned version.
4. **Events.** Every event has a `schemaVersion`. A consumer reads old versions
   through a deterministic upcaster. A replay test runs old events through the
   current code.
5. **APIs.** REST and MCP paths carry a version (`/api/v1`). A breaking change
   adds a new version and keeps the old one for one release. Consumer-driven
   contract tests run against `reference/plugin`.
6. **Flags.** A flag has a lifecycle: introduce, verify, promote, remove. A flag
   older than its removal date fails a gate.
7. **Regression suite.** A permanent golden suite (sealed holdout sets, replay
   snapshots, approval files, performance and memory benchmarks) must pass with
   zero regressions before any release is promoted.

## Alternatives considered

* Break and migrate in place: risks data loss and downtime.

## Consequences

* Part 32 (planned) specifies each rule with test cases and edge cases.
