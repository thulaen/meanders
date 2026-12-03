---
name: documentation-review
description: Use before every commit to main to review the staged change against the Google developer documentation style and the repository documentation rules.
---

# Documentation review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

* US English, sentence-case headings, second person, active voice, present tense.
* No em dashes used as pauses, no marketing words, descriptive link text.
* Design docs use context, goals and non-goals, design, alternatives
  considered, cross-cutting concerns.
* Every significant decision has an ADR. Facts match the brief and ADRs.
* Docs are not stale after this change. Markdown is valid and links work.
* No Python is introduced anywhere, and no secrets or private data appear.

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, or makes a common, plausible action fail. Report other
findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW documentation-review: PASS` when there are no blocking findings, or
`REVIEW documentation-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
