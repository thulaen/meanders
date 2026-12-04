# ADR-0095: Tenth mandatory core review (maintainability-review), GATE_VERSION 0.7.0, FAM_RE expansion, and multi-language mutation gates

Status: Accepted (amended in part by ADR-0097, ADR-0098, and ADR-0100: GATE_VERSION 0.8.0/0.9.0 hook hardening, 90 percent mutation score bar, and global heavy-run blocking)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the expansion and hardening plan on
2026-12-03 after the design interview. Drafted by an agent.

## Context

ADR-0037, ADR-0039, and ADR-0085 mandated nine core reviews on every commit. On
2026-12-03 the owner mandated adding a tenth core review — **`maintainability`**
(`maintainability-review`) — running on every commit (both code and
documentation) to enforce 14 clean-code principles plus readability,
scalability/extendability, and safe rollback. In addition:
1. Expanding the catalog to 700 methods (`ADR-0091`) adds families `L21`–`L30`
   and `M6`–`M20`, requiring `FAM_RE` in `tools/hooks/readiness/common.sh`
   (originally locked to `L1`–`L20` and `M1`–`M5` by ADR-0082) to expand.
2. Gap 207 (#111) revealed a wiring and budget gap under ADR-0086 (`R13`):
   although ADR-0049 and Part 15 already approved `PITest` (Java), `StrykerJS`
   (`@stryker-mutator/core`, Apache-2.0, TypeScript/Dagger), and `Infection`
   (PHP), Parts 29 and 33 lacked `StrykerJS` / `Infection` wiring and memory
   budgets, and `tools/hooks/**/*.sh` had no defined shell mutation harness.

## Decision

This ADR amends ADR-0037, ADR-0039, ADR-0049, ADR-0082, ADR-0085, and ADR-0086,
and grants explicit owner approval under ADR-0031 (`Owner-Approval: ADR-0095`)
for the matching skill, hook, and test updates once their specification sections
are updated:

1. **Tenth mandatory core review: `maintainability` (`maintainability-review`).**
   * Create `.claude/skills/maintainability-review/SKILL.md` checking every
     change (code and docs) against:
     * Easy to read and understand, easy to scale and extend, easy to roll back.
     * All 14 owner clean-code principles: (1) clarity over cleverness,
       (2) small focused units, (3) meaningful names, (4) separation of
       concerns, (5) loose coupling and high cohesion, (6) judicious DRY without
       premature abstraction, (7) explicit and honest error handling,
       (8) consistency with project conventions, (9) testability as a design
       signal, (10) immutable data and controlled state, (11) minimal
       dependencies and public surface area, (12) comments explaining why rather
       than what, (13) continuous small refactors, and (14) avoiding premature
       optimization and abstraction.
   * Update `tools/hooks/review-receipt.sh` (`CORE` list) and
     `tools/hooks/check-commit-msg.sh` so `maintainability` is required in both
     the diff-bound review receipt (`ADR-0085`) and the `Reviews:` trailer
     (`code,performance,architecture,security,tdd,observability,qa,docs,maintainability,adversarial`)
     on every commit (code and documentation).
   * Bump `tools/hooks/GATE_VERSION` from `0.6.0` to `0.7.0`.
   * **Clean `0.6.0 -> 0.7.0` push transition (`verify-commit`):** Update
     `tools/hooks/review-receipt.sh verify-commit` to inspect each commit's
     `Gates-Passed: commit@<version>` trailer so unpushed `0.6.0` commits are
     verified against the 9-skill `0.6.0` core set while `0.7.0+` commits
     require all 10 core skills (including `maintainability`).
2. **Method family regex expansion (amending ADR-0082).**
   * Update `FAM_RE` in `tools/hooks/readiness/common.sh` (and matching hook
     tests and Part 23 `REQ-23-081`) to
     `C([1-9]|1[0-9]|20)|L([1-9]|[12][0-9]|30)|M([1-9]|1[0-9]|20)` so
     `docs/traceability/methods/L21.md`–`L30.md` and `M6.md`–`M20.md` validate
     cleanly under `check-readiness.sh`.
3. **Complete multi-language mutation-testing gates for `GanitEvolve` (Gap 207
   (#111)).**
   * Wire and memory-budget **StrykerJS** (`@stryker-mutator/core`, TypeScript /
     React under `frontend/` and `pipeline/`) and **Infection** (PHP under
     `xenforo/`) inside Parts 29 and 33 (bounded inside
     `resources.day_job_ceiling_gb` and weekend stage ceiling `2.40 GB`), and
     add a deterministic **bash/shell mutation harness**
     (`tools/hooks/tests/mutate-hooks.sh` mutating conditionals, exit codes,
     regex anchors, and arithmetic operators across `tools/hooks/**/*.sh`),
     alongside `PITest` (Java).
   * All four languages now have an unambiguous, memory-bounded `0`-surviving-mutant
     proof for `GanitEvolve` (`R13`).

## Alternatives considered

* **Run `maintainability` only on code commits:** Rejected by the owner; docs
  and specs must also stay clear, non-duplicated, easy to navigate, and easy to
  evolve.
* **Skip mutation testing on shell hooks or leave TS/PHP unbudgeted:** Rejected;
  contradicts zero-skip `GanitEvolve` (`ADR-0086`) and Part 34's `13.00 GB` proof.

## Consequences

* Commits under `Owner-Approval: ADR-0095` add `maintainability-review`, expand
  `FAM_RE` to 70 families, add version-aware `verify-commit`, bump
  `GATE_VERSION` to `0.7.0`, add `tools/hooks/tests/mutate-hooks.sh`, and update
  all hook tests to pass at 100%.
* Every commit after the `0.7.0` hook update requires 10 core reviews (plus
  path-required domain reviews) recorded in its diff-bound receipt.
