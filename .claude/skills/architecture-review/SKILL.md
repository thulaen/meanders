---
name: architecture-review
description: Use before every commit to main to review the staged change against the modular monolith rules and accepted ADRs.
---

# Architecture review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

* Module boundaries, public contracts, one schema per module, no hidden coupling.
* Separation of concerns, circular dependencies, shared mutable state.
* Consistency with every accepted ADR in docs/adr/. A change that
  contradicts one needs a new ADR in the same commit.
* Compute-backend interface, multi-site identifier, backward compatibility.
* For documentation: design-doc structure with context, goals and non-goals,
  design, alternatives considered, and cross-cutting concerns.

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, or makes a common, plausible action fail. Report other
findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW architecture-review: PASS` when there are no blocking findings, or
`REVIEW architecture-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
