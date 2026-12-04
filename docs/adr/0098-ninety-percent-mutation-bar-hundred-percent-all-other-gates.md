# ADR-0098: 90 percent mutation testing pass bar while keeping 100 percent on all other quality gates

Status: Accepted (amended in part by ADR-0100: GATE_VERSION 0.9.0 global heavy-run failure and fault blocking)
Date: 2026-12-04
Decided by: Owner (thulaen), who directed on 2026-12-04 that mutation testing
must pass at 90 percent while every other test and quality gate remains at 100
percent.

## Context

ADR-0032, ADR-0049, ADR-0070, ADR-0086, and ADR-0095 required a 100 percent
mutation score (zero surviving non-equivalent mutants) across all four
languages (Java PITest, TypeScript/React StrykerJS, PHP Infection, and shell
`mutate-hooks.sh`) and inside every `GanitEvolve` run. In real-world codebases,
the final 5 to 10 percent of surviving mutants are frequently benign logging
mutations, defensive null guards, or near-equivalent arithmetic boundaries that
consume disproportionate agent context and waiver overhead without improving
defect detection, whereas 90 percent mutation combined with 100 percent line,
branch, and MC/DC coverage plus 100 percent unit, property-based, fuzzing,
integration, and E2E tests maintains enterprise-grade assertion rigor.

## Decision

1. **90 percent mutation testing pass bar (`gates.mutation.min_score = 90`):**
   Set the canonical default of `gates.mutation.min_score` in Part 27 and
   Part 15 from `100` to **`90`** (limits `80 to 100`, Owner ADR) across all
   four language mutation runners:
   * Java 25 (`PITest`)
   * TypeScript and React (`StrykerJS`)
   * PHP XenForo add-on (`Infection`)
   * Shell hook scripts (`tools/hooks/tests/mutate-hooks.sh`)
   Score is computed over non-equivalent mutants:
   `mutants_killed * 100 >= 90 * (mutants_total - equivalent_count)`.
   Below 90 percent remains a hard failure requiring fix or owner waiver
   (ADR-0032).
2. **100 percent pass bar retained on everything else:** Every other test and
   quality gate remains strictly at **100 percent** with zero weakening:
   * Unit tests, integration tests, E2E tests, smoke tests, and contract tests
   * Line, branch, and MC/DC-equivalent code coverage (JaCoCo, Vitest, PCOV)
   * Property-based testing (`jqwik`, `fast-check`) and fuzzing
   * Static analysis (Error Prone, NullAway, Checkstyle, PMD, SpotBugs,
     ArchUnit, Spring Modulith `verify()`, TypeScript strict, ESLint, PHPStan
     max level)
   * Accessibility (axe-core, WCAG 2.2 AA, 200 to 400 percent zoom reflow)
   * Security/license scans, anti-cheating gates, and readiness rules R1 to R14
3. **`GanitEvolve` (`evidence.json` F4) and `GATE_VERSION` `0.8.0` update:**
   Grant `Owner-Approval: ADR-0098` to update `tools/hooks/readiness/rules-r13.sh`,
   `tools/hooks/tests/mutate-hooks.sh`, `.claude/skills/ganitevolve/SKILL.md`,
   and `AGENTS.md`:
   * Starting in `GATE_VERSION` `0.8.0`, `evidence.json` records
     `mutants_total`, `mutants_killed`, `surviving_mutants`, and
     `mutation_score_pct`, and Rule F4 / R13 requires `mutation_score_pct >= 90`
     (with integer consistency `mutants_killed * 100 >= 90 * (mutants_total -
     equivalent_count)`).
   * Historical commits stamped `commit@0.6.0` or `commit@0.7.0` carrying
     `surviving_mutants: 0` without `mutation_score_pct` remain valid during
     `--commit` verification.

## Alternatives considered

* **Keeping 100 percent mutation score everywhere:** Rejected by the owner due
  to diminishing returns and excessive agent token burn chasing equivalent or
  cosmetic mutants across 700 methods and four languages.
* **Lowering coverage or fuzzing/PBT below 100 percent:** Rejected by the owner;
  every test suite, coverage metric, fuzz target, and PBT invariant stays at
  100 percent.

## Consequences

* Amends in part ADR-0032, ADR-0038, ADR-0049, ADR-0070, ADR-0086, and ADR-0095.
* Updates `AGENTS.md`, Parts 15, 23, 24, 27, 29, 33, `.claude/skills/ganitevolve/SKILL.md`,
  `tools/hooks/readiness/rules-r13.sh`, and `tools/hooks/tests/mutate-hooks.sh`.
