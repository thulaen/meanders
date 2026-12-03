---
name: aegis-lessons-review
description: Use before committing to verify Aegis lessons were checked before work, recorded mistakes are not repeated, and new findings are logged (ADR-0030, ADR-0032).
---

# Aegis lessons and quality-loop review

Run this review before committing to verify compliance with Meanders' defect
and lessons loop (ADR-0030, ADR-0032). Read the whole staged diff first
(`git diff --cached`). Don't edit files during a review. Report findings
only.

## Checklist

* Relevant Aegis lessons (or latest gate results and open P0/P1 GitHub
  Issues until Aegis is built) were checked before starting work in the
  touched area.
* The staged change does not repeat any previously recorded Aegis mistake.
* Any failed quality gate or review finding discovered during the task has
  its root cause, fix, and lesson recorded in Aegis (never ignored, retried
  until green, or bypassed).
* Zero unredacted Aegis data enters the repository (ADR-0030).

## What blocks

Repeating a recorded Aegis mistake, bypassing a failed quality gate without
an owner waiver (ADR-0032), or committing unredacted Aegis data is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW aegis-lessons-review: PASS` when there are no blocking findings, or
`REVIEW aegis-lessons-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
