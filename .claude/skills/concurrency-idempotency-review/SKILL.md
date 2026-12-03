---
name: concurrency-idempotency-review
description: Use when a staged change touches Java 25 virtual threads, ScopedValue, StructuredTaskScope, transactions, or background jobs to check races and idempotency.
---

# Concurrency and idempotency review

Run this review whenever the staged change touches concurrent code, virtual
threads, transactions, Kafka consumers, or Temporal/Spring Batch jobs. Read
the whole staged diff first (`git diff --cached`). Don't edit files during a
review. Report findings only.

## Checklist

* Uses Java 25 `ScopedValue` (not `ThreadLocal`) on virtual threads for
  `site_id`, RLS context, and trace IDs (ADR-0025, ADR-0036).
* Uses `StructuredTaskScope` (`--enable-preview` on Java 25, ADR-0036) for
  bounded fan-out concurrency; no unbounded thread pools or leaked tasks.
* No virtual-thread pinning inside `synchronized` blocks over I/O.
* Database writes are transactionally safe with no partial writes; Spring
  Modulith event publication registry (outbox) is used for Kafka events.
* Retries, job leases, and webhook/sync handlers are strictly idempotent and
  guarded against concurrent edits (optimistic locking / version checks).

## What blocks

Any race condition, `ThreadLocal` leak on virtual threads, partial-write
risk, or non-idempotent retry path is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW concurrency-idempotency-review: PASS` when there are no blocking findings, or
`REVIEW concurrency-idempotency-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
