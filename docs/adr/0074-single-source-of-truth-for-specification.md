# ADR-0074: Single source of truth for the specification

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "Accept" on 2026-12-02. Drafted by an
agent from the Phase 0 audit.

## Context

The audit found one fact stated in several places with different values: the
memory cap (12 GB in the brief and in ADR-0001, 0002, 0018, 0023, 0025 and 0026, 13 GB in ADR-0034), the always-on
total and the admission ceiling in part 4, and retention numbers in parts 3 and
14. Each copy can drift. A change to one value then needs edits in many files.

## Decision

1. Every constraint, setting, budget, schema, state machine and error code has
   exactly one owning part or ADR, named in the owner table of part 27 (planned).
2. Every other document cites the owner by requirement ID (for example
   a requirement of part 34, planned) and never restates the value. A table of values exists only in
   the owning part.
3. A change to a value edits the owning part and its ADR only.
4. A readiness rule (R14, a whole-tree rule added to the table in part 23 when
   it is built) fails a commit that adds a number with a unit next to a setting name that
   another part owns. Until it exists, the documentation review checks this by
   hand.
5. ADRs keep their original text. A later ADR that changes a value adds a
   "Superseded in part by ADR-NNNN" note to the status line of the old ADR.

## Alternatives considered

* Allow restated values with a "see part N" note: values drift anyway.
* Generate all documents from one data file: heavy for a spec of this size.

## Consequences

* Parts 3, 4, 14, 15, 17 and 22 are edited to cite owners (part 4 cites part 34,
  which is planned).
* New parts must name their owned items in part 27.
* The brief's 12 GB lines are edited to cite ADR-0034 (the owner approved this
  on 2026-12-02).
