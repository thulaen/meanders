# Traceability: part 24, Foresight workflow

Status: Approved by the owner on 2026-12-02 (ADR-0070) (format: [README](README.md))
Part: [24](../spec/24-foresight-workflow.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-24-001 | A GanitEvolve run writes an evidence record with the staged tree hash, test results, mutation result, review verdicts and Aegis lessons checked, outside the repository. | Evidence record | Valid record for the staged tree, expect accepted. | Record directory missing or unreadable, expect refused (fail closed). | none yet |
| REQ-24-002 | The `GanitEvolve:` trailer of a code commit names an existing evidence record. | Rules | Trailer names a run id with no record, expect refused. | Run id with path characters such as `..`, expect refused as malformed. | none yet |
| REQ-24-003 | The evidence record's tree hash equals the staged tree hash. | Rules | Record made for an earlier tree, expect refused. | Staged tree changes after the run (amend or extra file), expect refused. | none yet |
| REQ-24-004 | The evidence record shows every test green. | Rules | Record with one failing test, expect refused. | Mutation tool unavailable, the run fails and no record is written. | none yet |
| REQ-24-005 | The record shows zero surviving mutants, except documented equivalent mutants that each have a written reason. | Rules | One survivor with no reason, expect refused. One equivalent mutant with a reason, expect accepted. | Equivalent mutant claimed for a mutant that a test can kill, the pipeline mutation run still fails (ADR-0049). | none yet |
| REQ-24-006 | The record holds a PASS verdict for each review in the `Reviews:` and `Domain-Reviews:` trailers. | Rules | Security review claimed and no verdict in the record, expect refused. | Commit stages code in several languages, one record covers all and lists each tool. | none yet |
| REQ-24-007 | The record lists the Aegis lessons read before the work. | Rules | Record without lessons, expect refused. | Aegis not yet built, the record names the latest gate results and issues read instead (derived). | none yet |
| REQ-24-008 | `skipped (plumbing)` is accepted only when every staged code path is on the plumbing list in the hook directory. | Rules | `skipped (plumbing)` on a path not on the list, expect refused. | Commit mixes a plumbing path and a code path, expect refused (derived). | none yet |
| REQ-24-009 | Before the code, the record lists the expected mutants per edge case, and a test for each exists first. | Rules | Record with an edge case that has no expected mutants, expect refused (derived). | Edge case with no possible mutant, the record states why (derived). | none yet |
| REQ-24-010 | The check after every push recomputes F1 to F7 from the pushed commit. | Rules | Push of a commit whose record was deleted, expect Tier 3 to fail. | Evidence forged by an agent is not found by the commit hook, so Tier 3 and the pipeline recompute the results. | none yet |
| REQ-24-011 | For an algorithmic target, the record lists the primary sources read, each with a clean-room note, or states that none was found. | Rules | Record with no research section, expect refused. | No primary source found for the target, the record says so. Idea covered by a patent claim, only the idea and the note are kept. | none yet |
| REQ-24-012 | The record lists the islands, generations and candidates, and scores the baseline and the champion on the evolution set (latency, memory, task metrics). | Rules | Testing-only record with no islands or candidates on an algorithmic commit, expect refused. | Run interrupted overnight resumes from the island checkpoint. Champion over the 13 GB cap is refused. | none yet |
| REQ-24-013 | The champion does not regress against the baseline on the locked final holdout, and when no candidate beats the baseline the baseline stays and the record says so. | Rules | Champion that regresses on the holdout, expect refused. No candidate beats the baseline, baseline kept, expect accepted. | Holdout set missing, expect refused (derived). | none yet |
| REQ-24-014 | A code commit on an algorithmic or performance-sensitive target needs a full run (research, improvement, holdout). Only plumbing may skip it. | Rules | Algorithmic commit with a testing-only record, expect refused. | Commit mixes algorithmic and plumbing paths, the full run is required (derived). | none yet |
