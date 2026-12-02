# Foresight workflow

Status: Approved by the owner on 2026-12-02 (ADR-0070)
Part: 24 of the Meanders specification
Related: [part 15](15-quality-gates.md), [part 23](23-aegis-and-quality-loop.md),
[ADR-0030](../adr/0030-aegis-defect-and-lessons-system.md),
[ADR-0038](../adr/0038-ganitevolve-and-agent-autonomous-skills.md),
[ADR-0040](../adr/0040-ganitevolve-mandatory-coding-workflow.md),
[ADR-0049](../adr/0049-mutation-testing-gate.md),
[ADR-0070](../adr/0070-evidence-bound-ganitevolve-foresight-workflow.md)

## Purpose

An agent writes code that passes every test, has no surviving mutant and has
passed every review before the first run. The workflow makes that checkable.

## Evidence record

A GanitEvolve run writes `{DATA_ROOT}/ganitevolve/<run-id>/evidence.json`
before the commit. It holds the staged tree hash, the test results, the mutation
result, the review verdicts and the Aegis lessons checked. The record is outside
the repository and never holds site names or private details.

## Rules

* **F1 Record.** The run id in the `GanitEvolve:` trailer names an existing
  record.
* **F2 Tree.** The record's tree hash equals the hash of the staged tree.
* **F3 Tests.** The record shows every test green.
* **F4 Mutants.** The record shows zero surviving mutants. A documented
  equivalent mutant has a written reason and is the only exception.
* **F5 Reviews.** The record has a PASS for each review in the `Reviews:` and
  `Domain-Reviews:` trailers.
* **F6 Lessons.** The record lists the Aegis lessons read before the work.
* **F7 Plumbing.** `skipped (plumbing)` is accepted only when every staged code
  path is on the plumbing list in the hook directory.
* **F8 Pre-flight.** Before the code, the record lists the expected mutants per
  edge case, and a test for each exists first.
* **F9 Backstop.** Tier 3 recomputes F1 to F7 from the pushed commit and checks that F10 to F12
  are present. F8 and F13 are checked at commit time from the record.
* **F10 Research.** For an algorithmic target, the record lists the primary
  sources read, each with a clean-room note, or states that none was found.
* **F11 Improvement.** The record lists the run's islands, generations and
  candidates, with the baseline and the champion scored on the evolution set
  (latency, memory and task metrics).
* **F12 Holdout.** The champion does not regress against the baseline on the
  locked final holdout set. When no candidate beats the baseline, the baseline
  stays and the record says so.
* **F13 Full run.** A code commit on an algorithmic or performance-sensitive
  target needs a full run (F10 to F12). Only plumbing may skip it (F7).

## Test cases

1. Trailer names a run id with no record, expect refused (F1).
2. Record made for an earlier tree, expect refused (F2).
3. Record with one failing test, expect refused (F3).
4. Record with one surviving mutant and no reason, expect refused (F4).
5. Record with an equivalent mutant and a written reason, expect accepted (F4).
6. Commit claims the security review and the record has no verdict for it,
   expect refused (F5).
7. Record without lessons, expect refused (F6).
8. `skipped (plumbing)` on a path not on the list, expect refused (F7).
9. Valid record for the staged tree, expect accepted.
10. Push of a commit whose record was deleted, expect Tier 3 to fail (F9).
11. Algorithmic target with a record that has no research section, expect
    refused (F10).
12. Record with a champion that regresses on the holdout, expect refused (F12).
13. Record where no candidate beat the baseline and the baseline is kept,
    expect accepted (F12).
14. Algorithmic commit with a testing-only record (no islands or candidates),
    expect refused (F13).

## Edge cases

* Staged tree changes after the run (amend, extra file): the hash differs, so
  the commit is refused.
* Record directory missing or unreadable: refused, fail closed.
* Run id with path characters such as `..`: refused as malformed.
* Mutation tool unavailable: the run fails, and no record is written.
* Commit stages code in several languages: one record covers all, and the
  mutation result lists each tool.
* Equivalent mutant claimed for a mutant that a test can kill: the pipeline
  mutation run still fails (ADR-0049).
* No primary source found for the target: the record says so, and the run
  still searches the island archive for improvements.
* Research idea covered by a patent claim: clean-room rule applies, the record
  keeps only the idea and the note, never the claim wording.
* Champion faster but over the 13 GB memory cap: refused at the cascade.
* Run interrupted overnight: it resumes from the island checkpoint, and a
  record is written only when the run finishes.
* Evidence forged by an agent: not detected by the commit hook, so Tier 3 and
  the pipeline recompute the results.

## Module contract

No public API, data schema, setting or MCP tool. The evidence record is a
JSON file read by the readiness check (rule R13) and by Tier 3.

## Open questions

None. The owner accepted ADR-0070 on 2026-12-02. The build follows the order in ADR-0071.
