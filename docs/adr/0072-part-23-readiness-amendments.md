# ADR-0072: Part 23 readiness amendments from the build reviews

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "Approve amendments" on 2026-12-02.
Drafted by an agent.

## Context

ADR-0042 approved the readiness check and its hook changes. Building it test
first and reviewing it in five rounds showed places where the specification
was silent, false or too loose. The agent changed the text of part 23 and its
traceability file to match the behavior the reviews required. Part 17 says an
amended part waits for the owner's review.

## Decision

1. The owner approves the amendments to part 23 (rules R1, R4, R7, R9, R10,
   R11 and R12, the code list, the baseline and exemption text, the amend
   handling, the implementation reading and the known limits) and to
   REQ-23-063 to REQ-23-073, as clarifications that implement ADR-0042 and do
   not widen what the check is for.
2. Later amendments of the same kind need the owner's review again.
3. The readiness commits cite `Owner-Approval: ADR-0042` for the hook changes
   that ADR-0042 approved, and this ADR for the amended text.

## Alternatives considered

* Leave part 23 as "Amended, pending owner review": blocks the first code
  commit for text the owner has now read and approved.

## Consequences

* Part 23 keeps its Approved status and cites this ADR.
* The next review round compares the code with the text this ADR approves.
