---
name: jit-tests-review
description: Use before every commit to main to verify that changed code has targeted just-in-time tests covering every new invariant, boundary/edge case, and failure path with mutation gaps closed (ADR-0104).
---

# Just-in-time tests review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

Verify that every changed behavior, invariant, and bug fix ships with targeted
just-in-time tests rather than shallow smoke coverage (ADR-0104):

* **Targeted invariant coverage:** Does every new or modified branch,
  validation rule, state transition, or security check have a dedicated test
  that fails when that specific invariant is broken?
* **Boundary and edge cases:** Are boundary inputs (empty, zero, exact limit,
  limit + 1, malformed encodings, null/missing fields, and historical version
  compatibility) tested directly?
* **Failure paths and fail-closed behavior:** Are error exits, rejection
  messages, and fail-closed guards asserted on both exit code and diagnostic
  text?
* **Zero tautological or mocked-DB assertions:** Reject tests that mock
  PostgreSQL, Flyway, or OpenSearch (use Testcontainers + WireMock), assert
  only `!= null` or `true`, or echo production constants without testing real
  behavior.
* **Mutation gaps closed:** Would targeted mutations (flipping comparisons,
  dropping conditions, weakening regex bounds, or bypassing guards) be killed
  by the added tests at or above the 90 percent mutation bar (ADR-0098)?
* **For documentation:** Are newly specified failure modes, limits, and
  acceptance criteria mapped to concrete, testable cases?

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, leaves a changed invariant, boundary, or failure path
untested, relies on tautological or mocked-DB assertions, or leaves an obvious
mutation gap open. Report other findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW jit-tests: PASS` when there are no blocking findings, or
`REVIEW jit-tests: FAIL (<count> blocking)` otherwise.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record --skill jit-tests` before committing
(ADR-0085, ADR-0104).

A review that did not read the whole diff must not report PASS.
