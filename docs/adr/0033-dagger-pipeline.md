# ADR-0033: Dagger pipeline in TypeScript

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen)

## Context

The owner asked to add Dagger and wire it up in TypeScript, so the same checks
run on a developer machine, on the Dell and in GitHub Actions.

## Decision

1. Pipeline steps are written in TypeScript with the Dagger SDK, in a
   `pipeline/` folder. No Python and no Go.
2. GitHub Actions on the self-hosted runner on the Dell calls the Dagger
   pipeline. Each quality gate of part 15 is one Dagger function that Lefthook
   and the runner both call.
3. Dagger caches and its engine data live on the data drive (ADR-0013).
4. The engine runs in a rootless container with no host Docker socket (part 4).
5. The pipeline code follows the code limits and the readiness rule (ADR-0031).

## Alternatives considered

* Gradle tasks only: simpler, but the owner chose Dagger.
* A Jenkins server: needs an inbound path and more memory.

## Consequences

* Dagger's engine uses memory, so it runs inside the test cgroup of part 23.
* Node is already on the Dell for the frontend build.
