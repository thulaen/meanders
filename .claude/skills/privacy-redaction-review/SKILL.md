---
name: privacy-redaction-review
description: Use before every commit to verify zero owner site names, identifying details, or unredacted Aegis data appear in the staged diff (ADR-0019, ADR-0030).
---

# Privacy and redaction review

Run this review on the staged change before committing. Read the whole staged
diff first (`git diff --cached`). Don't edit files during a review. Report
findings only.

## Checklist

* Zero owner site names, domains, subdomains, other owned hosts, or hosting
  providers (use `{SITE_DOMAIN}`, `{FORUM_ROOT}`, `{OTHER_OWNED_HOSTS}`).
* Zero audience countries, regional language names, or real forum topic lists.
* Zero unredacted Aegis defect logs or personal data (ADR-0030).
* Staged diff passes the forbidden-string pattern (`pat` in
  `/srv/data/meanders/tools/scrub-history.sh`, read-only grep; never copied
  into the repo).
* All examples use neutral topics.

## What blocks

Any identifying owner detail, real domain/topic/country/language, or
unredacted Aegis data in the staged diff is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW privacy-redaction-review: PASS` when there are no blocking findings, or
`REVIEW privacy-redaction-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
