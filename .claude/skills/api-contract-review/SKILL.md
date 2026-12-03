---
name: api-contract-review
description: Use when a staged change touches REST controllers, OpenAPI specs, Kafka event schemas, or MCP tool definitions to verify contracts and compatibility.
---

# API and event contract review

Run this review whenever the staged change touches REST endpoints, OpenAPI
specs, Kafka event schemas, or Spring AI MCP tools. Read the whole staged
diff first (`git diff --cached`). Don't edit files during a review. Report
findings only.

## Checklist

* REST endpoints follow OpenAPI-first contracts and Spring Framework API
  versioning; generated TypeScript client stays in sync.
* Error responses use RFC 9457 `ProblemDetail` (ADR-0025) with structured
  diagnostics and no leaked stack traces or secrets.
* Kafka event schemas live in the repository and preserve backward
  compatibility across producer/consumer versions.
* MCP tools enforce permission tiers via OPA, optimistic version checks, and
  dry-run previews for mutating actions.
* External HTTP calls use Spring `RestClient` with `@HttpExchange` (ADR-0025).

## What blocks

Any breaking API/schema change without versioning, missing `ProblemDetail`
error contract, or unguarded mutating MCP tool is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW api-contract-review: PASS` when there are no blocking findings, or
`REVIEW api-contract-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
