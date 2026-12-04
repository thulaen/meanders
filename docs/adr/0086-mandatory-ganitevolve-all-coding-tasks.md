# ADR-0086: Mandatory GanitEvolve on every coding task and hook/skill enforcement updates

Status: Accepted (amended in part by ADR-0095, ADR-0097, and ADR-0098: Tier 3 CI mode and 90 percent mutation score bar)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the specification completion and
pipeline hardening plan on 2026-12-03. Drafted by an agent.

## Context

ADR-0040 made `GanitEvolve` mandatory on code commits but allowed
`GanitEvolve: skipped (plumbing)` for DTOs, configuration, SQL, UI, and wiring
code. ADR-0070 added evidence records (`evidence.json`, rule R13) to bind runs
to the staged tree. On 2026-12-03 the owner decided that `GanitEvolve` must run
on **every** coding task with zero skips, and approved updating the hooks,
skills, and `lefthook.yml` to enforce R13, R14, the 300-line class limit
(ADR-0069), `pipeline/*` domain triggers, `*.gradle.kts` readiness markers,
full hook-test execution, and `{DATA_ROOT}` placeholders in skills.

## Decision

This ADR amends ADR-0039, ADR-0040, and ADR-0070 in part and grants owner
approval under ADR-0031 for the corresponding hook, skill, and `lefthook.yml`
changes once their specification sections, test cases, and edge cases are
updated. Those commits carry `Owner-Approval: ADR-0086` (superseding ADR-0070
item 8's `Owner-Approval: ADR-0070` for R13 and hook/skill updates).

1. **Zero skips on code commits.** `GanitEvolve: skipped (plumbing)` is removed
   and rejected by `tools/hooks/check-commit-msg.sh`. Every commit staging a
   code file (`*.java`, `*.ts`, `*.tsx`, `*.php`, or `tools/hooks/**/*.sh`
   excluding `tools/hooks/tests/*`) MUST execute `GanitEvolve` and carry
   `GanitEvolve: <run-id>` backed by
   `{DATA_ROOT}/ganitevolve/<run-id>/evidence.json`.
2. **Two mandatory depth modes (both real runs):**
   * **Mode A — Standard Evolution** (DTOs, configuration beans, controllers,
     UI layout, Flyway SQL, hooks, scripts, and wiring): reads Aegis lessons
     (F6), declares pre-flight expected mutants per edge case (F8), evaluates
     at least 2–3 distinct candidate implementations against clarity,
     complexity, allocation/latency, 100% test pass (F3), zero surviving
     mutants (F4), and all required reviews (F5), and records the winning
     candidate in `evidence.json`.
   * **Mode B — Full Ultra Evolution** (scoring, ranking, retrieval, NLP,
     knowledge/link graph algorithms, SIMD kernels, meta-algorithms, query or
     cache hot paths, or any diff touching `// EVOLVE-BLOCK-START`): runs full
     multi-island MAP-Elites with primary-source research and clean-room notes
     (F10), JMH/JFR latency and memory cascade (F11), and locked final holdout
     verification (F12).
3. **Rule R13 and Rule R14 in `tools/hooks/check-readiness.sh`.**
   * **R13** verifies `{DATA_ROOT}/ganitevolve/<run-id>/evidence.json` matches
     the staged tree hash, names mode `standard` or `ultra`, records Mode B
     fields (F10–F12) whenever a Mode B target is touched, and proves F1–F6 and
     F8 pass.
   * **R14** enforces Part 27's SSOT rule across `docs/spec/*.md` and
     `docs/traceability/*.md` (no restated setting values outside the owning
     part; no unregistered settings).
4. **Approved hook, skill, and `lefthook.yml` fixes:**
   * Enforce the 300-line limit for class files (`*.java`, `*.ts`, `*.tsx`,
     `*.php`) and 400 lines for non-class scripts in `tools/hooks/check-staged.sh`
     (ADR-0069).
   * Match `pipeline/*` in `tools/hooks/review-receipt.sh` (`container-deploy`)
     and `tools/hooks/readiness/common.sh` (code classification + `*.gradle.kts`
     `REQ:` marker support).
   * Verify `genuine_revert` on pipeline `Revert "` commits in
     `check-commit-msg.sh` and `review-receipt.sh`, and support `MEANDERS_AMEND=1`
     consistently across both readiness and review-receipt checks.
   * Wire the full `bash tools/hooks/tests/run-all.sh` suite into `lefthook.yml`
     and narrow anti-cheating regexes (`@SuppressWarnings` unapproved check;
     `Thread.sleep` test-file-only check).
   * Update `.claude/skills/ganitevolve/SKILL.md` to use `{DATA_ROOT}`, the
     300-line class limit, and Mode A / Mode B rules; update
     `.claude/skills/code-review/SKILL.md` to 300 lines/class; add ADR-0085
     receipt recording notes to review skills.

## Alternatives considered

* **Keep `skipped (plumbing)` with a path allowlist:** Rejected by the owner;
  every coding task should benefit from structured candidate comparison,
  pre-flight mutant analysis, and Aegis lesson reflection.
* **Run 40-generation multi-island MAP-Elites on simple DTOs:** Rejected;
  Mode A delivers genuine multi-candidate comparison and 100% mutation/Foresight
  proof without wasting hours on non-algorithmic boilerplate.

## Consequences

* **Easier:** Zero ambiguity about whether `GanitEvolve` runs — it always runs.
  R13 and R14 become mechanically enforced at commit time.
* **Harder:** Every code commit requires a valid `evidence.json` record on
  `{DATA_ROOT}` before committing.
* Part 24, Part 15, Part 17, Part 23, `AGENTS.md`, `tools/hooks/*`,
  `lefthook.yml`, and `.claude/skills/*` are updated to reflect this decision.
