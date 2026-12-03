---
name: caching-consistency-review
description: Use when a staged change touches Caffeine caches, OpenSearch indexing, Apache AGE sync, or vector versioning to verify invalidation and consistency.
---

# Caching and cross-store consistency review

Run this review whenever the staged change touches Caffeine caching,
OpenSearch indexes, Apache AGE graphs, or vector re-embedding jobs. Read the
whole staged diff first (`git diff --cached`). Don't edit files during a
review. Report findings only.

## Checklist

* Every Caffeine cache has explicit maximum size, TTL/TTI eviction, and
  deterministic invalidation on underlying writes.
* Cache keys include `site_id` (and permission scope where relevant) so
  cached entries never leak across sites or roles.
* PostgreSQL remains the system of record; OpenSearch and Apache AGE stay
  eventually consistent via transactional outbox events and catch-up jobs.
* Embedding model swaps use vector versioning and pausable background
  re-embedding without mixing incompatible vector spaces.
* Stale-data age limits (`ingest.max_age_hours`, M1.9 data lags) are
  enforced fail-closed.

## What blocks

Any unbounded cache, missing invalidation on write, cross-site cache key
collision, or mixed-version vector index is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW caching-consistency-review: PASS` when there are no blocking findings, or
`REVIEW caching-consistency-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
