# ADR-0113: Build Apache AGE for PostgreSQL 19 from a pinned source commit

Status: Proposed
Date: 2026-12-07
Decided by: working agent (proposed; needs owner acceptance). Drafted by an
agent following the standing rule that significant decisions are recorded.

## Context

In plain words: the database needs PostgreSQL 19 with the Apache AGE graph
extension, but the AGE project has no stable release for PostgreSQL 19 yet.
The newest AGE release line targets PostgreSQL 18, and for PostgreSQL 19 only
a release-candidate branch and a developer snapshot tag exist.

Example: asking the container registry for a ready-made `apache/age` image
for PostgreSQL 19 returns only `dev_snapshot_PG19`, while the explicit
`release/PG19/1.8.0` branch (commit
`d03d1cb07aab5919bb6b6019863143d0e46db024`, tag `PG19/v1.8.0-rc0`) is the
newest reviewed cut of that line.

## Decision

Build AGE from source inside `compose/postgres/Dockerfile`, pinned to the
`PG19/v1.8.0-rc0` commit above, on top of the digest-pinned `postgres:19`
base image. The Dockerfile verifies the checkout is clean right after
`git checkout`, removes compilers and sources after `make install`, and the
B1-15 shell suite asserts the commit pin. The same base image (plus
pgBackRest and the SSH client) backs the `backup` service image, so client
and server versions always agree.

The rejected alternative is pinning the `dev_snapshot_PG19` registry image:
simpler, but a snapshot tag can be overwritten and carries no release review,
so it is weaker evidence for a database extension than a pinned commit plus
a clean-tree check.

## Consequences

* Accepting this ADR keeps B1-15 unblocked without trusting a snapshot image.
* When AGE publishes a stable PostgreSQL 19 release, a follow-up slice
  switches the Dockerfile to that release commit and records the bump here.
* Until the owner accepts this ADR, the B1-15 Compose files treat the pin as
  provisional and say so in their headers.
