# ADR-0070: Evidence-bound GanitEvolve foresight workflow

Status: Accepted (amended in part by ADR-0086, ADR-0097, and ADR-0098: Tier 3 CI mode and 90 percent mutation score bar)
Amended by: ADR-0086 (Mode A/B zero skips; hook commits carry Owner-Approval: ADR-0086)
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "approved" on 2026-12-02. Drafted by
an agent after the owner asked how to make every agent write code with zero
surviving mutants, with all tests and reviews passing before the first run.
The owner added that GanitEvolve must do its full job: research and algorithm
improvement, not only testing.

## Context

ADR-0038 defines the GanitEvolve skill. ADR-0040 requires a `GanitEvolve:`
trailer on every code commit. ADR-0049 requires 100 percent mutation kill in
the pipeline. Today the trailer is only a string: the commit hook accepts any
run id or `skipped (plumbing)`, so nothing proves a run happened. The `Reviews:`
trailer has the same gap. Mutation testing runs only in the pipeline, after the
commit, so an agent learns about surviving mutants late. A mutation run on the
readiness scripts found 63 surviving mutants out of 191. The run was a
reviewer's one-off shell tool, and `tools/hooks/tests/MUTATION-NOTES.md` records
the equivalent mutants that remain.

## Decision

1. **Evidence record.** A GanitEvolve run writes an evidence record under
   `{DATA_ROOT}/ganitevolve/<run-id>/` before the commit. It holds the hash of
   the staged tree, the test results, the mutation result (survivors, and each
   documented equivalent mutant with its reason), the verdict of each review
   and the Aegis lessons it checked.
2. **Trailer check (rule R13 of the readiness check, specified as F1 to F7 and F10 to F13 in
   part 24).** For a commit that stages
   code, the readiness check requires a `GanitEvolve: <run-id>` trailer whose
   evidence record exists, matches the staged tree hash, shows all tests green,
   shows zero surviving mutants except documented equivalents, and lists a PASS
   for every review the commit claims. `skipped (plumbing)` stays allowed only
   for paths on the plumbing list in the hook directory (part 24, F7). The
   list is written when R13 is built.
3. **Mutation inside the loop.** GanitEvolve Stage 1 adds the mutation tool
   (PITest for Java, StrykerJS for TypeScript) as a hard gate, and feeds each
   surviving mutant back as a failing test target until none survive.
4. **Foresight pre-flight.** Before writing code, the agent lists the mutants it
   expects for each edge case in the specification and writes the test for each
   first. After writing code, it checks its own diff against each applicable
   review skill checklist and records the result in the evidence record.
5. **Aegis.** The agent reads the Aegis lessons first (ADR-0030). A surviving
   mutant that was killed late becomes a lesson.
6. **Tier 3 recomputation.** The check after every push recomputes the evidence
   hash from the commit tree, so an evidence record made for another tree fails.
7. **Full run for algorithmic code.** Code that is algorithmic or sensitive to
   performance gets a full Ultra GanitEvolve run (ADR-0040), never a testing
   pass alone. The run has these parts, and the evidence record proves each one:
   * **Research.** The agent searches primary sources (papers, patents, library
     documentation) for better methods for the target region, and writes a
     clean-room note per source (published idea only, no copied claims, code,
     formulas or wording).
   * **Improvement.** The multi-island MAP-Elites search proposes and tests
     candidate algorithms, including the research ideas, against the current
     code as baseline.
   * **Fitness.** The cascade (hard gates with mutation, JMH and JFR, task
     fitness) scores every candidate on the evolution set.
   * **Promotion.** The champion beats the baseline on the evolution set and
     does not regress on the locked final holdout. If no candidate beats the
     baseline, the baseline stays and the record says so.
   The mutation and review proof of decisions 1 to 6 applies to the champion.
8. **Hook and skill edits need the owner.** Rule R13, the Stage 1 change and
   the pipeline step are hook and skill changes. The owner accepted this
   ADR, and each such commit carries `Owner-Approval: ADR-0070`.

## Alternatives considered

* Treat GanitEvolve as a test-and-mutation runner only: it would prove quality
  but never improve the algorithm, so the skill would not do its purpose.
* Keep the string trailer and trust agents: no proof, and the 63 survivors
  show late feedback does not work.
* Run the full mutation tool in the pre-commit hook: too slow for every commit.
  The loop runs it on the changed classes only, and the pipeline runs it fully.
* Forbid agents from committing and let only the pipeline commit: removes the
  fast feedback the owner wants.

## Consequences

* A commit cannot claim a run that did not happen for that tree.
* Every code commit is slower by the mutation run on its changed classes.
* Limits: the evidence proves a run happened, not that the agent was honest, so
  Tier 3 and the pipeline stay the backstop. Equivalent mutants need a written
  reason. The skill is Java oriented today and needs a TypeScript path. The
  existing shell mutation tool is a stopgap for hook scripts.
* The `Reviews:` trailer is bound to evidence the same way, which closes the
  same gap.
