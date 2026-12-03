---
name: frontend-state-review
description: Use when a staged change touches React, TypeScript, TanStack Query/Router, Zustand, or Vite to check strict types, UI states, leaks, and bundle budgets.
---

# Frontend state and lifecycle review

Run this review whenever the staged change touches `frontend/` TypeScript,
React components, hooks, stores, or Vite config. Read the whole staged diff
first (`git diff --cached`). Don't edit files during a review. Report findings
only.

## Checklist

* Strictest TypeScript settings pass with zero `any` escapes and clean
  React Compiler compatibility.
* Every async view handles all six states cleanly: loading, empty, error,
  retry, offline, and unsaved-change protection.
* No dangling event listeners, SSE subscriptions, timers, or memory leaks on
  unmount.
* Feature-folder boundaries enforced by `dependency-cruiser`; no dead code
  (`knip`), no SSR/Next.js introduced.
* Frontend bundle size (`size-limit`) and Core Web Vitals budgets pass.

## What blocks

Any missing error/loading/unsaved state, leaked subscription/timer,
`dependency-cruiser` boundary violation, or bundle-budget breach is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW frontend-state-review: PASS` when there are no blocking findings, or
`REVIEW frontend-state-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
