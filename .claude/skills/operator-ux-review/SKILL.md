---
name: operator-ux-review
description: Use when a staged change touches dashboard screens, settings UI, tooltips, progress bars, or the Error Center to verify GOV.UK/BBC GEL/Kraken clarity.
---

# Operator UX and design-system review

Run this review whenever the staged change touches dashboard pages, forms,
settings UI, tooltips, or Error Center flows. Read the whole staged diff
first (`git diff --cached`). Don't edit files during a review. Report findings
only.

## Checklist

* Follows the light-theme-only BBC GEL x GOV.UK Design System x Kraken
  direction using Source Sans 3 (ADR-0012); zero GOV.UK, BBC, or Kraken
  names, logos, crowns, or proprietary fonts, and zero cyberpunk styling.
* Usable point-and-click by a beginner: clear plain-language US English
  guidance, GOV.UK-style error summaries, and step-by-step flows.
* Every setting displays a generated tooltip (what it does, pros/cons,
  recommended value) from the single settings source.
* Long operations show real-time progress bars (SSE) with ETAs and clear
  cancel behavior.
* Errors surface in the Error Center with one-click "copy diagnostics" for
  agents.

## What blocks

Any dark-only/cyberpunk styling, restricted brand/font usage, setting
without a generated tooltip, or long operation without cancel/progress is
blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW operator-ux-review: PASS` when there are no blocking findings, or
`REVIEW operator-ux-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
