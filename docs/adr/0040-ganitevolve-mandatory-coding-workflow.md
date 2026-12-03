# ADR-0040: Make GanitEvolve a mandatory step in every coding workflow

Status: Accepted (amended in part by ADR-0070 and ADR-0086 — zero skips)
Date: 2026-12-02
Decided by: Owner

## Context

ADR-0038 added the full-fledged `GanitEvolve` evolutionary coding skill and
ADR-0039 enforced path-aware `Domain-Reviews:` in `tools/hooks/check-commit-msg.sh`.
The owner decided that `GanitEvolve` should be part of **every coding
workflow**, using a two-path rule so algorithmic code always runs full
evolution while pure plumbing/wiring code does not waste time on pointless
generations.

Per ADR-0031, editing a hook file requires a specification, test cases,
edge cases, and owner approval.

## Decision

1. **Two-path `GanitEvolve` workflow on every code task:**
   * **Algorithmic or performance-sensitive code:** Any change touching
     scoring, ranking, retrieval, NLP, graph algorithms, SIMD kernels,
     meta-algorithms, query/cache hot paths, or an `// EVOLVE-BLOCK-START`
     region must run full Ultra `GanitEvolve` before committing and record
     `GanitEvolve: <run-id>`.
   * **Pure plumbing or wiring code:** DTOs, Spring configuration beans,
     Flyway SQL, UI layout, or simple CRUD controllers record
     `GanitEvolve: skipped (plumbing)`.
2. **Mechanical hook enforcement:** Update `tools/hooks/check-commit-msg.sh`
   so any commit staging a code file (`*.java`, `*.ts`, `*.tsx`, `*.php`)
   is hard-blocked unless the commit message includes a valid
   `GanitEvolve: <run-id>` or `GanitEvolve: skipped (plumbing)` line. Also
   lowercase staged filenames (`${f,,}`) during path matching so PascalCase
   Java filenames match domain rules reliably.
3. **Documentation-only commits:** Commits that do not stage `*.java`,
   `*.ts`, `*.tsx`, or `*.php` do not require a `GanitEvolve:` line.

### Test cases and edge cases (ADR-0031)

* **Test cases:**
  1. A commit staging `Foo.java` with `GanitEvolve: run-20261202-01` passes.
  2. A commit staging `Foo.java` with `GanitEvolve: skipped (plumbing)`
     passes.
  3. A commit staging `Foo.java` without a `GanitEvolve:` line fails with
     exit code 1.
  4. A docs-only commit without `GanitEvolve:` passes.
* **Edge cases:**
  1. `OrderController.java` (PascalCase) triggers `api-contract` via
     lowercased path matching.
  2. Trailing spaces or `\r` line endings on `GanitEvolve:` are handled
     cleanly.

## Alternatives considered

* **Running full 40-generation `GanitEvolve` on every DTO/config edit.**
  Rejected; wastes compute and time on non-optimizable plumbing.
* **Leaving `GanitEvolve` optional with no hook check.** Rejected by the
  owner; agents could forget to run it.

## Consequences

* **Easier:** Every coding task explicitly decides and records whether
  `GanitEvolve` ran or was skipped as plumbing; no agent can silently skip
  evolution on algorithmic work.
* **Harder:** Agents must include `GanitEvolve:` on every code commit.
* **To revisit:** Add automated check in Tier 3 CI (Dagger, ADR-0033)
  verifying that `// EVOLVE-BLOCK-START` diffs never use `skipped (plumbing)`.
