---
name: database-rls-review
description: Use when a staged change touches Postgres schemas, Flyway migrations, Spring Data JDBC, jOOQ, or queries to verify RLS, indexes, and N+1 safety.
---

# Database and Row-Level Security review

Run this review whenever the staged change touches SQL, Flyway migrations,
Spring Data JDBC, jOOQ, or HikariCP configuration. Read the whole staged diff
first (`git diff --cached`). Don't edit files during a review. Report findings
only.

## Checklist

* Every Postgres 19 table belongs to its owning module's schema and has
  Row-Level Security (`ENABLE ROW LEVEL SECURITY` + policy) enabled.
* Every transaction binds `site_id` via PostgreSQL `SET LOCAL` on HikariCP
  connection borrow (ADR-0025).
* Flyway migrations are forward-only, idempotent on a fresh database, and
  preserve backward compatibility during upgrades.
* Queries have appropriate indexes, bounded pagination, and zero N+1 query
  patterns (verified with `datasource-proxy` in Tier 2 tests).
* No Hibernate/JPA introduced (Spring Data JDBC + jOOQ per ADR-0025).

## What blocks

Any table missing RLS, missing `SET LOCAL` tenant binding, broken Flyway
migration, or unindexed/N+1 hot query is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW database-rls-review: PASS` when there are no blocking findings, or
`REVIEW database-rls-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
