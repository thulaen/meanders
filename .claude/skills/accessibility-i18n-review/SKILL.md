---
name: accessibility-i18n-review
description: Use when a staged change touches frontend UI, text formatting, dates, numbers, or Unicode handling to verify WCAG 2.2 AA and i18n/locale safety.
---

# Accessibility and i18n review

Run this review whenever the staged change touches React components, CSS,
FormatJS messages, dates, currencies, or Unicode text processing. Read the
whole staged diff first (`git diff --cached`). Don't edit files during a
review. Report findings only.

## Checklist

* Meets WCAG 2.2 AA: keyboard navigation, logical focus order, semantic
  HTML/React Aria primitives, valid ARIA attributes, and accessible contrast.
* Respects the reduced-motion setting (`prefers-reduced-motion` and app
  toggle).
* No hardcoded user-facing strings; all UI text uses FormatJS (`react-intl`)
  in US English, ready for other locales.
* Timezone, DST, date, currency, number formatting, Unicode normalization,
  and locale-safe casing (`Locale.ROOT` where needed) have no locale bugs.

## What blocks

Any WCAG 2.2 AA violation, keyboard trap, hardcoded user-facing string, or
timezone/Unicode/locale bug is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW accessibility-i18n-review: PASS` when there are no blocking findings, or
`REVIEW accessibility-i18n-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
