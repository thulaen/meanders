---
name: security-review
description: Use before every commit to main to review the staged change for security, privacy and secrets handling.
---

# Security review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

* Secrets, tokens or keys in source, logs, tests, docs or build output.
* XSS, CSRF, CORS, SSRF, SQL and command injection, unsafe parsing.
* Authentication, authorization, permission tiers, row-level security.
* Personal data, logging of sensitive data, privacy and deletion handling.
* Supply chain: dependencies, signing, provenance, locked versions.
* For documentation: does it expose internal addresses, credentials or the
  owner's private details?

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, or makes a common, plausible action fail. Report other
findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW security-review: PASS` when there are no blocking findings, or
`REVIEW security-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
