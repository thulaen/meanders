---
name: fuzz-parser-review
description: Use when a staged change adds or modifies any parser of outside data (BBCode, HTML/Tika, JSON, URLs) to verify Jazzer fuzz targets and resource limits.
---

# Fuzzing and parser-safety review

Run this review whenever the staged change adds or edits a parser for
external or untrusted input (BBCode, HTML/Apache Tika, XenForo/Search
Console/GA4 JSON, URLs, CSV/Parquet imports). Read the whole staged diff
first (`git diff --cached`). Don't edit files during a review. Report
findings only.

## Checklist

* Every parser of outside data has a Jazzer fuzz target (gap 81, ADR-0025)
  and property-based tests (`jqwik`, test-only EPL-2.0) covering malformed,
  truncated, and adversarial inputs.
* Parsers enforce strict input-size caps, nesting-depth caps, and Apache
  Tika parser resource limits (no zip-bomb, ReDoS, or stack-overflow risks).
* Regexes over untrusted text are linear-time or bounded (no catastrophic
  backtracking).
* Parse errors fail closed cleanly without throwing unhandled exceptions or
  corrupting partial state.

## What blocks

Any new external-data parser without a Jazzer fuzz target, missing
size/depth limits, or catastrophic-backtracking regex is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW fuzz-parser-review: PASS` when there are no blocking findings, or
`REVIEW fuzz-parser-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
