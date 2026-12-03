---
name: ml-ranking-eval-review
description: Use when a staged change touches ML models, XGBoost4J, Tribuo, Smile, feature stores, or evaluation gates to verify parity, bias correction, and reproducibility.
---

# ML ranking and evaluation review

Run this review whenever the staged change touches ranking models, feature
stores, evaluation pipelines, or learning loops. Read the whole staged diff
first (`git diff --cached`). Don't edit files during a review. Report findings
only.

## Checklist

* Strict training/serving parity in the feature store (gap 61) with no
  target leakage or future-data peek (respects M1.9 data lags).
* Offline and online evaluation enforce nDCG@10 and Precision@6 release
  gates (ADR-0003) and shadow-mode validation before champion promotion.
* Feedback learning applies position-bias correction and ADR-0003 label
  safeguards (agent labeler != graded model; owner decisions outrank agent
  labels).
* Every run records seeds, model versions, data snapshots, and settings
  versions for reproducibility (M5.7).
* GPU-only jobs stay behind the compute-backend interface; CPU-only paths
  fit within the 13 GB RAM cap (ADR-0034).

## What blocks

Any training/serving skew, target leakage, bypassed evaluation gate, or
non-reproducible model promotion is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW ml-ranking-eval-review: PASS` when there are no blocking findings, or
`REVIEW ml-ranking-eval-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
