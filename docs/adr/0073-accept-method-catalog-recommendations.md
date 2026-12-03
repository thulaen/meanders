# ADR-0073: Accept the method catalog recommendations

Status: Accepted (amended in part by ADR-0091 — expanded to 700 methods)
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "Accept all" on 2026-12-02.
Drafted by an agent.

## Context

ADR-0029 approved the specification and the starting weights of the method
catalog. The 45 family files still carried a "Draft for owner review" status
and an "Open questions" section of 93 questions, each with a recommendation
(L16, L19 and L20 each had an item already closed by ADR-0029 or ADR-0035). The
readiness check (ADR-0031, ADR-0042) does not let a part with an open question
reach code.

## Decision

1. The owner accepts every recommendation stated in the "Open questions"
   sections of the 45 family files (C1 to C20, L1 to L20, M1 to M5).
2. Each file renames the section "Decisions on the open questions", records
   that ADR-0073 closed it, and changes its status to Approved.
3. Accepting an answer about an active patent (C2 item 2, C3 item 2) accepts a
   clean-room design choice. It is not legal clearance or a legal opinion
   (Appendix A). C1 item 4 stays a research task for the C4 and C7 work.
4. A later change to a recorded decision (a weight, a limit, a schedule) follows
   the normal ADR process. The autotuner still moves weights only inside the
   ADR-0017 bands.

## Alternatives considered

* Review the 93 questions one by one: the owner chose to accept all.

## Consequences

* The method catalog has no open question and no draft status.
* The next step is a traceability file per family, with a requirement for each
  method, its test cases and its edge cases.
