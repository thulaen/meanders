---
name: qa-review
description: Use before every commit to main to review the staged change for failure states, edge cases, accessibility and operability.
---

# Quality assurance review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

* Loading, empty, error, retry, offline and unsaved-change states.
* Runtime errors and crash paths: unhandled exceptions or uncaught runtime
  crashes, null or missing-field dereferences, division by zero, arithmetic
  overflow or bad type conversions, resource leaks (unclosed files,
  connections, locks, or temp files without cleanup traps or
  `try-with-resources`), missing timeouts or cancellation, and fail-closed
  error handling (ADR-0109).
* Edge cases: time zones, Unicode, locale, large inputs, partial failure.
* Idempotency, rollback, backup and restore assumptions, migrations.
* Accessibility and localization (WCAG 2.2 AA, no hardcoded text).
* Operator and support workflows, and clear handoff state.
* For documentation: can a beginner follow it, and does it match the
  actual behavior?

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, or makes a common, plausible action fail. Report other
findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW qa-review: PASS` when there are no blocking findings, or
`REVIEW qa-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
