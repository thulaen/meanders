# Traceability: part 19, gap traceability

Status: Draft for owner review (format: [README](README.md))
Part: [19](../spec/19-gap-traceability.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-19-001 | Every gap from 1 to 96 has a row with a home part and a one-line statement of how it is covered. | Goals; Design | Parse the table, expect gap numbers 1 to 96 each present once. | Missing gap number, duplicate gap number, gap with an empty "How it is covered" cell (derived). | none yet |
| REQ-19-002 | A check can read the table and fail if a gap has no row. | Goals; Cross-cutting concerns | Remove row 57, expect the Tier 1 documentation check to fail (derived). | Gap number above 96 or non-numeric (derived). | none yet |
| REQ-19-003 | Each row's status is one of Covered, Withdrawn or Open. Covered means a part specifies the gap, Withdrawn means an accepted ADR removed it, Open means a decision waits for the owner. | Design | Row with status "Maybe", expect the check to fail (derived). | Gap 27 carries "Covered (note: drive encryption is open)" (see Findings). | none yet |
| REQ-19-004 | Gaps 20 and 54 are withdrawn by ADR-0005, with home part "none". | Context; Design | Rows 20 and 54 read Withdrawn with ADR-0005. | A withdrawn gap must not name a part (derived). | none yet |
| REQ-19-005 | Every part number named in the table exists. | Cross-cutting concerns | Table names part 99, expect the check to fail. | Multi-part homes such as "3, 11" are each checked (derived). | none yet |
| REQ-19-006 | Gap 56 (coordination between build agents) is covered by part 17. | Design | Row 56 names part 17 and its rules (derived). | Part 17 is renumbered or split (derived). | none yet |
| REQ-19-007 | Scope added after the 96 gaps (Aegis, readiness rule, 100 percent bar, Dagger pipeline, maintenance program) is specified in part 23 and ADR-0030 to ADR-0034, without gap numbers, with amendments in parts 4, 12, 14, 15 and 17. | Scope added after the 96 gaps | The listed parts exist and mention the added scope (derived). | New scope later given a gap number (derived). | none yet |
| REQ-19-008 | The table is updated in the same commit as any part that changes coverage. | Cross-cutting concerns | Commit that removes a covering section without a table change, expect flagged (derived). | Part renumbering (derived). | none yet |
| REQ-19-009 | Part 19 has no open questions of its own. The open items that gaps depend on are in part 18. | Open questions | Section reads "None of its own" (derived). | Gap with status Open must appear in part 18 (derived). | none yet |

## Findings

1. Gap 27 has the status "Covered (note: drive encryption is open)". That is a fourth status form, and it states that a dependency is open while the part says Open means a decision waits for the owner. Under the readiness rule this is an open item inside a Covered row.
2. Several gaps overlap in topic: 69 and 89 (OpenFeature, ADR-0028), 68 and 90 (policy engine, OPA), 53 and 91 (SOPS secrets), 79 and 92 (SLSA provenance). Each pair has different parts or wording but states the same coverage, which may count as duplication under part 23.
3. Part 19 reports 96 gaps and 2 withdrawn but does not say how many are Covered (94), so the status counts cannot be checked from the text alone.
4. The status line says "Approved", yet gap 27 still depends on an open item (drive encryption, row G of part 18). Part 18 says row G was accepted by ADR-0029, so the note may be stale.
