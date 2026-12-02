# ADR-0042: Readiness check and its hook changes

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "yes" on 2026-12-02. Drafted by an agent.

## Context

ADR-0031 requires a readiness check before any code, hook or skill change:
every requirement needs a specification section, test cases and edge cases, and
the part must have zero open questions, conflicts, duplications and overlaps.
Part 23 now specifies the check (rules R1 to R12, modes, exit codes, test cases,
edge cases and the hook changes). Hook files need the owner's approval.

## Decision

1. Part 23, "Readiness check specification", is approved. Part 23 becomes
   `Approved`.
2. The readiness check is a bash, awk, grep and sed script,
   `tools/hooks/check-readiness.sh`, with its tests in
   `tools/hooks/tests/test-readiness.sh`.
3. The hook changes listed in part 23 are approved: three commands in
   `lefthook.yml` (`readiness-staged`, `readiness-message` and `readiness-tests`),
   the `--commit` and `--all` calls in `check-push.sh` and GATE_VERSION 0.4.0.
4. R7 to R11 start from a baseline commit recorded in
   `tools/hooks/readiness/BASELINE`. Older history is not judged.
5. The script is written test first, as the first code under ADR-0031, citing
   REQ-23-063 to REQ-23-070 and carrying an `Owner-Approval: ADR-0042` trailer.

## Alternatives considered

* Checking by review only: agents could skip it unnoticed (ADR-0031).
* A TypeScript script in the Dagger pipeline: the check must run in the local
  hooks before the pipeline exists, so shell is the first implementation. A
  later ADR may move it.

## Consequences

* Code, hooks and skills need a paper trail in the commit itself.
* The hooks fail closed when the traceability files cannot be read.
* Known limit: the check cannot prove who typed an ADR; Tier 3 and the
  reviews are the backstop.
