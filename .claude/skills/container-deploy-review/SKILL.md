---
name: container-deploy-review
description: Use when a staged change touches Docker Compose, Buildpacks, Dagger CI, or host scripts to verify the 13 GB cap, pinned images, and no Python/WSL.
---

# Container and deployment review

Run this review whenever the staged change touches `docker-compose.yml`,
Buildpacks (`bootBuildImage`), Dagger TypeScript pipelines (ADR-0033), or
deployment configs. Read the whole staged diff first (`git diff --cached`).
Don't edit files during a review. Report findings only.

## Checklist

* Per-service Docker Compose memory limits and parent cgroup settings keep
  the entire stack inside the 13 GB RAM cap (ADR-0023, ADR-0034).
* Every pulled container image is pinned by version/digest (never `:latest`).
* Application image builds use Spring Boot Buildpacks (`bootBuildImage`,
  ADR-0026) on Amazon Corretto 25 (ADR-0035).
* Portable across Linux (Docker Engine on Dell) and Windows host (Docker
  Desktop WSL 2 backend only, ADR-0023); zero Python anywhere, and no agent
  script invokes `wsl` directly.
* Service updates support automatic rollback on health-check failure.

## What blocks

Any unpinned `:latest` image, memory-limit sum exceeding the 13 GB cap,
Python dependency, or direct `wsl` invocation is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW container-deploy-review: PASS` when there are no blocking findings, or
`REVIEW container-deploy-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
