---
name: xenforo-addon-review
description: Use when a staged change touches the PHP XenForo 2.3.14 add-on to verify signatures, BBCode safe zones, reversible edits, GA4 tags, and PHP gates.
---

# XenForo add-on review

Run this review whenever the staged change touches the PHP XenForo 2.3.14
add-on. Read the whole staged diff first (`git diff --cached`). Don't edit
files during a review. Report findings only.

## Checklist

* Verifies Ed25519 signatures on every incoming suggestion batch from
  Meanders before processing (part 10).
* Enforces L10 placement safety in PHP before writing BBCode: never inside
  `[QUOTE]`, `[CODE]`, `[ICODE]`, `[URL]`, `[IMG]`, `[MEDIA]`, or
  signatures; never twice to the same canonical destination; optimistic
  post-edit hash check (L10.9).
* Writes an immutable reversible edit record on every accepted link (L17.5)
  and attaches the configured GA4 tracking tag (L10.10).
* Templates escape all output properly; no SQL injection, XSS, or CSRF gaps.
* Passes PHPStan (max), Psalm taint analysis, PSR-12/XenForo conventions,
  Deptrac, and PHPUnit.

## What blocks

Any missing signature check, unsafe BBCode insertion, missing reversible
edit record or GA4 tag, or template-escaping bug is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW xenforo-addon-review: PASS` when there are no blocking findings, or
`REVIEW xenforo-addon-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
