---
name: spec-compliance-review
description: Use before committing any code, hook, or skill change to verify 1:1 traceability to an approved specification, test cases, and edge cases (ADR-0031).
---

# Specification compliance review

Run this review on the staged change before committing any code, hook, or
skill. Read the whole staged diff first (`git diff --cached`). Don't edit
files during a review. Report findings only.

## Checklist

* Does every implemented behavior map 1:1 to an approved specification section
  in `docs/spec/` and a requirement ID in `docs/traceability/` (ADR-0031)?
* Are all listed test cases and edge cases for that requirement implemented?
* Does the governing specification section have zero open questions,
  conflicts, duplications, or overlaps?
* For hook or skill edits: did the owner explicitly approve the edit?

## What blocks

A finding is blocking when code, a hook, or a skill implements behavior
without an approved specification, missing test/edge cases, or missing owner
approval. Report other findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW spec-compliance-review: PASS` when there are no blocking findings, or
`REVIEW spec-compliance-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
