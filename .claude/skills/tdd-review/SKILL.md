---
name: tdd-review
description: Use before every commit to main to check that behavior changes start from tests and specification and that tests prove behavior.
---

# Test-driven development review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

* Does a behavior change have a test or a specification change first?
* Do tests prove behavior with meaningful assertions, or only run code?
* Branch, MC/DC and mutation coverage on core logic. Flaky or unrealistic tests.
* Test fixtures: hermetic (self-contained, independent of host repository
  state, live `.git`, or outside files; temp fixtures under `/srv/data` or
  allowed CI temp roots with cleanup on exit), realistic and schema-aligned
  (matching real schemas and contracts rather than stale or drifting fake
  payloads, never mocking PostgreSQL, Flyway, or OpenSearch), deterministic
  (injected fixed clocks and explicit seeds, never wall-clock `now()` or
  unseeded randomness), and redacted (zero owner site names, identifying
  details, or real secrets per ADR-0019) (ADR-0110).
* Contract, integration and end-to-end tests where the change needs them.
* For documentation: are the acceptance criteria testable?

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, or makes a common, plausible action fail. Report other
findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW tdd-review: PASS` when there are no blocking findings, or
`REVIEW tdd-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
