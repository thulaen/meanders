# ADR-0083: Retry, late-approval and plan-expiry setting ownership

Status: Accepted (superseded in part by ADR-0084 for the expanded method setting ownership item)
Date: 2026-12-03
Decided by: Owner (thulaen), who answered the build agent's question on
2026-12-03. Drafted by the build agent.

## Context

The method records C6.9 and C19.9 state the ported plugin retry, late-approval
and plan-expiry rules with their own settings: `retry.max_tries`,
`retry.late_approval_hours`, `planning.late_approval_recheck_hours` and
`planning.plan_expiry_hours`, with the stricter limits the records give. Part
9 states the same rules with `ledger.dup.max_tries`,
`ledger.plan.late_approval_hours` and `ledger.plan.expiry_hours`, and part 27
gives those names wider ranges. ADR-0074 requires one owner per setting, so
the duplicate names and ranges cannot both stand before code implements these
methods.

## Decision

Keep the method records' names and limits for now. The part 9 names stay as
recorded until a later owner-approved record change, or a part 9 and part 27
correction, aligns the ownership. The item must close before code implements
C6.9 or C19.9.

## Alternatives considered

* Adopt the part 9 names and limits now: widens the plugin's stricter rule
  without evidence.
* Narrow part 27's ranges to the record values now: part 27 also owns other
  module settings and needs its own review.

## Consequences

* The C6.9 and C19.9 method records keep their names and limits for now.
* Part 18 tracks the alignment as an item to close before code, and the C6
  findings section names it.
* No code implementing these methods is written until the ownership is
  aligned.
