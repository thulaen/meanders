---
name: performance-review
description: Use before every commit to main to review the staged change for speed, memory and the 13 GB RAM budget.
---

# Performance review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

* Hot paths, N+1 queries, missing indexes, unbounded loops or queues.
* Memory growth, buffer sizes, OOM risk, and fit inside the 13 GB cap.
* Blocking calls on virtual threads, missing pagination, cache misuse.
* Are p50 and p95 targets stated and measurable?
* For documentation: does the described design stay inside the RAM budget
  and the scheduler rules?

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, or makes a common, plausible action fail. Report other
findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW performance-review: PASS` when there are no blocking findings, or
`REVIEW performance-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
