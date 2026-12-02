# ADR-0049: Mutation testing gate in Tier 2

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 15 (`docs/spec/15-quality-gates.md`) and ADR-0032 establish a 100 percent
pass bar across quality gates, including mutation score with owner waivers, but
do not yet lock in the mutation-testing toolchain, its Tier 2 enforcement
contract, or its licence compatibility under ADR-0021. Line and branch coverage
alone can pass with weak assertions; mutation testing verifies that tests
actually detect injected faults.

## Decision

Specify and enforce the **Tier 2 mutation testing gate** in part 15
(`docs/spec/15-quality-gates.md`) and its traceability matrix
(`docs/traceability/15-quality-gates.md`, `REQ-15-113` and `REQ-15-114`):

1. **Tool choice and licence check (ADR-0021):**
   - **Java 25 backend:** **PITest** (`org.pitest:pitest-maven` /
     `pitest-junit5-plugin`), licensed under **Apache-2.0** (compatible with
     GPL-3.0-or-later per ADR-0019/ADR-0021; build/test-time only, zero runtime
     footprint).
   - **TypeScript dashboard and Dagger pipeline:** **StrykerJS**
     (`@stryker-mutator/core`), licensed under **Apache-2.0** (build/test-time
     only).
   - **PHP XenForo add-on:** **Infection** (`infection/infection`), licensed
     under **BSD-3-Clause** (compatible with GPL-3.0-or-later; test-time only).
2. **Tier 2 enforcement and floor (ADR-0032):** The mutation gate runs in
   **Tier 2** on changed classes/modules (incremental/SCM-diff mode to stay
   within Tier 2 time budgets) and in full-repo mode in Tier 3. The enforced
   mutation score floor is **100 percent** (`gates.mutation.min_score`, default
   `100`) per ADR-0032.
3. **Equivalent mutants and waivers:** Surviving equivalent mutants or
   untestable boilerplate are never silently ignored; each exception requires
   an explicit, time-bounded owner waiver recorded under ADR-0032 with a
   justification comment.
4. **Module ownership:** Part of the existing build/CI gate toolchain (no new
   application module).

## Alternatives considered

* **Line/branch coverage only:** Allows assertion-free tests to reach 100%
  coverage without catching logic regressions.
* **Running full-repo mutation testing on every pre-commit (Tier 1):** Too slow
  for local commits; incremental Tier 2 + full Tier 3 balances speed and rigor.
* **Commercial mutation tools:** Rejected for licence incompatibility
  (ADR-0019/ADR-0021).

## Consequences

* Guarantees test-suite assertion strength at the 100% ADR-0032 bar for both
  Java 25 and TypeScript code.
* Amends `docs/spec/15-quality-gates.md` and
  `docs/traceability/15-quality-gates.md`.
* Open question: Should Tier 2 incremental mutation testing target only
  git-changed files while Tier 3 runs full-repo mutation testing (proposed:
  yes, to keep Tier 2 under its time budget while Tier 3 enforces the whole tree;
  owner to confirm on ADR acceptance)?
