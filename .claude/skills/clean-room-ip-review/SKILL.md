---
name: clean-room-ip-review
description: Use when a staged change adds or edits method catalog entries or patent/paper-inspired code to verify primary sources, clean-room notes, and labels.
---

# Clean-room IP and source review

Run this review whenever the staged change touches `docs/methods/` or code
implementing patent- or paper-inspired methods. Read the whole staged diff
first (`git diff --cached`). Don't edit files during a review. Report findings
only.

## Checklist

* Every patent or paper is verified from its primary source (Google Patents
  / patent office page, or publisher/arXiv/ACM/IEEE page) with accurate
  title, number, assignee, dates, status on check date, and what was read vs.
  not read (ADR-0014).
* Zero copied patent claims, formulas, code, or wording; every method has a
  clean-room note explaining independent design.
* Active patents have explicit independent clean-room design-arounds noted
  and surfaced to the owner.
* Methods are labeled "inspired by"; never states a search engine uses a
  patent and never calls a method a "ranking factor".
* Proposed methods without a source are marked `proposed` and never counted
  without owner approval.

## What blocks

Any copied patent wording/claims, fabricated or unverified primary citation,
or "Google ranking factor" claim is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW clean-room-ip-review: PASS` when there are no blocking findings, or
`REVIEW clean-room-ip-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
