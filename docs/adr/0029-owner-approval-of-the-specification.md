# ADR-0029: Owner approval of the specification

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen)

## Context

The build agent finished the method catalog (45 families, 450 methods) and
specification parts 1 to 16 and 18 to 20. Parts 17, 21, 22 and Appendix A
already existed as drafts. It asked whether the owner approves
the specification or wants changes first, and pointed to part 18 for each
pending decision with a recommendation.

## Decision

The owner replied "Approve all". This ADR records what that covers:

1. The whole specification is approved as written: parts 1 to 22 and Appendix A.
2. ADR-0026, ADR-0027 and ADR-0028 are accepted.
3. Every recommendation in part 18 (items A to AI) is accepted. The open
   choices that part 18 leaves for later keep their stated timing: the NAS
   target is named before backups are built, and the Java vendor and the signing
   method are chosen when the build starts.
4. The agent-proposed method records C1.10, C6.10, L14.10, L18.10, L19.10,
   L20.10 and M2.10 are approved, with their starting weights as proposals that
   the autotuner moves only inside the ADR-0017 bands.
5. The ideas of ADR-0024 and part 22 are approved as written. The proposed answers to the open questions of part 22 are accepted.
6. Items that earlier ADRs left pending are approved: the labeling safeguards
   of ADR-0003 and the scoping of test-resource pruning in ADR-0011.

## Alternatives considered

Approving part by part. The owner chose to approve everything at once.

## Consequences

* AGENTS.md rule 1 no longer blocks project code. Agents may start code in the
  order of the phases in part 1, test first (part 15).
* Records that still say "proposed" in the method catalog are read as approved
  from this date. A later change to them follows the normal ADR process.
* The Java 25 toolchain install, the NAS name and the vendor choice remain
  actions for the owner or for the time stated above.
