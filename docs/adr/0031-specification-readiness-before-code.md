# ADR-0031: Specification readiness before any code

Status: Accepted (superseded in part by ADR-0084 for the method setting ownership item)
Date: 2026-12-02
Decided by: Owner (thulaen)

## Context

AGENTS.md rule 1 said no project code until the owner approves the
specification, with one exception (ADR-0015). The owner now wants a stricter
rule that applies to every change, with no exceptions, and that hook files
fall under it too.

## Decision

1. No code is written or edited unless the thing it implements has: a
   specification section, documentation, listed test cases and a list of edge
   cases to be careful of.
2. The specification involved has zero open questions, zero conflicts with other
   parts or ADRs, zero duplications and zero overlaps. A requirement that is
   not specified, documented and tested on paper does not get code.
3. There are no exceptions. The ADR-0015 exception for skills and hooks has
   ended. Edits to hook files and skills follow this rule and still need the
   owner's approval.
4. Part 23 defines the readiness check, requirement identifiers and the
   traceability from requirement to specification, test case and code.
5. A readiness check runs in the commit gate once the hook change is approved.
   Until then, the adversarial review checks it by hand.

## Alternatives considered

* Keeping exceptions for small fixes: the owner said no exceptions.
* Rule only in AGENTS.md without a check: agents could skip it unnoticed.

## Consequences

* Code cannot start until the open items listed in part 18 are closed and the
  requirement identifiers exist.
* Every change needs its paper trail first, so changes are slower and safer.
