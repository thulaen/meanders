---
name: adversarial-review
description: Use before every commit to main to have a subagent that did not write the change try to break it and find what the other reviews missed.
---

# Adversarial review

Run this review on the staged change before every commit to main, including
documentation commits. Read the whole staged diff first (`git diff --cached`).
Judge the change only against what it contains and the specification in
`docs/`. Don't edit files during a review. Report findings only.

## Checklist

The reviewer must be a fresh subagent (`adversarial-reviewer`) that did not
write or edit the change and has not seen its rationale. Give it only the
staged diff and the paths of the brief and ADRs.

* Assume the change is wrong. Look for hidden assumptions and contradictions.
* Check claims against primary sources and the files named in the diff.
* Look for what is missing: unhandled cases, unstated risks, skipped gaps.
* Try to defeat the rules in AGENTS.md (hook bypasses, skipped reviews).
* Re-check the findings of the other eight reviews for blind spots.

## What blocks

A finding is blocking when it states something false, contradicts the brief
or an accepted ADR, or makes a common, plausible action fail. Report other
findings as non-blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW adversarial-review: PASS` when there are no blocking findings, or
`REVIEW adversarial-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
