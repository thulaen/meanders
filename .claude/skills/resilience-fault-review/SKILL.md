---
name: resilience-fault-review
description: Use when a staged change touches external HTTP calls, Resilience4j, Temporal workflows, Kafka dead-letter queues, or shutdown lifecycle.
---

# Resilience and fault-tolerance review

Run this review whenever the staged change touches network clients,
Resilience4j policies, Temporal workflows, queues, or shutdown hooks. Read
the whole staged diff first (`git diff --cached`). Don't edit files during a
review. Report findings only.

## Checklist

* Every network call has explicit connect and read timeouts and a
  Resilience4j retry/circuit-breaker/bulkhead policy.
* No unbounded queues or retry storms; failed messages route cleanly to
  dead-letter queues with actionable metadata.
* Temporal workflows obey determinism rules (no direct `Instant.now()`,
  `UUID.randomUUID()`, or non-deterministic I/O inside workflow code).
* Native-library processes (`llama.cpp`, ONNX Runtime) remain isolated so a
  native crash cannot take down the Spring Boot JVM.
* Spring Boot graceful shutdown and Actuator readiness/liveness probes drain
  in-flight MCP calls, Kafka consumers, and Temporal workers cleanly.

## What blocks

Any missing network timeout, non-deterministic Temporal workflow code,
unbounded queue, or unsafe shutdown path is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW resilience-fault-review: PASS` when there are no blocking findings, or
`REVIEW resilience-fault-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
