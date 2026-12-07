---
name: code-review
description: Use before every commit to main to review the staged change for correctness, clarity, and the 300-line class / 400-line script / 80-character code limits (ADR-0069).
---

# Code review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

* Does the change do what its commit message says, and nothing else?
* Bugs, bad paths, undefined behavior, and swallowed errors.
* Runtime errors and crash paths: unhandled exceptions or uncaught runtime
  crashes, null or missing-field dereferences, division by zero, arithmetic
  overflow or bad type conversions, resource leaks (unclosed files,
  connections, locks, or temp files without cleanup traps or
  `try-with-resources`), missing timeouts or cancellation, and fail-closed
  error handling (ADR-0109).
* Class files over 300 lines (`*.java`, `*.ts`, `*.tsx`, `*.php`), non-class
  scripts over 400 lines, code lines over 80 characters, functions over 40
  lines, cyclomatic complexity over 10, or more than 5 parameters (ADR-0069).
* Hardcoded values that should be settings with defaults and tooltips.
* Duplication, dead code, misleading names or comments.
* For documentation: wrong facts, broken links, contradictions with the
  brief or an accepted ADR.

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, or makes a common, plausible action fail. Report other
findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW code-review: PASS` when there are no blocking findings, or
`REVIEW code-review: FAIL (<count> blocking)` otherwise.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).

A review that did not read the whole diff must not report PASS.
