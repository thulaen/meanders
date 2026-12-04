# ADR-0099: Atomic 400k-token self-contained build task decomposition for Stages B0.5 to B5

Status: Accepted
Date: 2026-12-04
Decided by: Owner (thulaen), who directed on 2026-12-04 that all build stages
be broken into numerous small, self-contained tasks that each complete cleanly
inside a 400k-token context window.

## Context

Part 33 (`docs/spec/33-build-order-and-maintenance.md`, ADR-0089) defines the
seven coarse build stages `B0`, `B0.5`, `B1`, `B2`, `B3`, `B4`, and `B5`.
Attempting to execute an entire stage or multi-family subsystem inside one agent
session exceeds practical context windows, causes context compaction loss,
exceeds ADR-0069's 400 non-test changed lines limit, and leads to sprawling
multi-day tasks that are hard to review and roll back.

## Decision

1. **Mandatory `<= 400k`-token self-contained task ceiling:** Decompose every
   build stage from `B0.5` through `B5` into atomic, self-contained tasks in a
   canonical build task catalog under `docs/build-plan/` (`README.md` plus
   `B0.5-pipeline-and-host.md`, `B1-walking-skeleton.md`,
   `B2-data-and-retrieval.md`, `B3-engines-and-decisions.md`,
   `B4-surfaces-and-aegis.md`, and `B5-hardening-and-release.md`), linked
   authoritatively from Part 33.
2. **Per-task size and independence invariants:** Every task card in
   `docs/build-plan/` must satisfy all six rules:
   * **Context budget:** Fits comfortably inside a single `<= 400,000`-token
     session (targeting `80k to 280k` tokens including reading required specs
     and contracts, authoring code and tests, running `GanitEvolve`, and running
     all 10 core + required domain reviews, leaving at least 30 percent context
     headroom).
   * **Single-commit scope:** Produces exactly one focused commit on `main`
     within ADR-0069's `<= 400` non-test changed lines cap (and `<= 300` lines
     per class / `<= 400` lines per non-class script).
   * **One method family per task in Stage B3:** Each of the 70 method families
     (`C1`–`C20`, `L1`–`L30`, `M1`–`M20`; 10 methods per family) is scheduled as
     its own single atomic task so no agent ever bundles multiple families into
     one oversized session.
   * **Zero hidden context:** Every task card explicitly lists `Task ID`,
     `Stage`, `Depends On`, `Owning Module / Paths`, `Required Reading` (exact
     spec/method files to read), `REQ IDs`, `Deliverable`, `Verification
     Commands` (`100%` tests/coverage + `>= 90%` mutation per ADR-0098), and
     `Est. Context Budget`.
   * **Fresh-session resumability:** Any agent (Claude Code, Antigravity, or
     another tool) can start a fresh session, claim one task as a GitHub Issue,
     read only the files listed on the card, implement and verify it, and push
     cleanly with zero dependency on prior chat history.
   * **Stage-gate discipline preserved:** Every stage still finishes with its
     explicit stage exit-gate task (`B0.5-EXIT`, `B1-EXIT`, `B2-EXIT`,
     `B3-EXIT`, `B4-EXIT`, `B5-EXIT`); no task in stage `N+1` starts until stage
     `N`'s exit gate passes at 100 percent (with mutation at `>= 90%` per
     ADR-0098).

## Alternatives considered

* **Keeping only coarse stage tables in Part 33:** Rejected; leads to oversized
  sessions that overflow context windows, exceed 400 changed lines, and lose
  coherence across multi-day work.
* **Bundling 2 to 5 method families per task in Stage B3:** Rejected; 20 to 50
  methods plus tests and `GanitEvolve` Mode B runs risk exceeding both 400
  non-test lines and the 400k-token budget.

## Consequences

* Amends in part ADR-0089 and updates Part 33 and its traceability matrix.
* Adds `docs/build-plan/` (~200 atomic tasks across `B0.5`–`B5`) as the
  day-to-day execution checklist once Stage `B0` closes.
