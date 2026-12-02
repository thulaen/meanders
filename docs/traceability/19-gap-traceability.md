# Traceability: part 19, gap traceability

Status: Draft for owner review (format: [README](README.md))
Part: [19](../spec/19-gap-traceability.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-19-001 | Every gap from 1 to 96 has a row with a home part and a one-line statement of how it is covered. | Goals; Design | Parse the table, expect gap numbers 1 to 96 each present once. | Missing gap number, duplicate gap number, gap with an empty "How it is covered" cell (derived). | none yet |
| REQ-19-002 | A check can read the table and fail if a gap has no row. | Goals; Cross-cutting concerns | Remove row 57, expect the Tier 1 documentation check to fail (derived). | Gap number above 96 or non-numeric (derived). | none yet |
| REQ-19-003 | Each row's status is one of Covered, Withdrawn or Open. Covered means a part specifies the gap, Withdrawn means an accepted ADR removed it, Open means a decision waits for the owner. | Design | Row with status "Maybe", expect the check to fail (derived). | A status with a note, such as "Covered (note: ...)", is rejected (derived). Gap 27 reads plain Covered. | none yet |
| REQ-19-004 | Gaps 20 and 54 are withdrawn by ADR-0005, with home part "none". | Context; Design | Rows 20 and 54 read Withdrawn with ADR-0005. | A withdrawn gap must not name a part (derived). | none yet |
| REQ-19-005 | Every part number named in the table exists. | Cross-cutting concerns | Table names part 99, expect the check to fail. | Multi-part homes such as "3, 11" are each checked (derived). | none yet |
| REQ-19-006 | Gap 56 (coordination between build agents) is covered by part 17. | Design | Row 56 names part 17 and its rules (derived). | Part 17 is renumbered or split (derived). | none yet |
| REQ-19-007 | Scope added after the 96 gaps (Aegis, readiness rule, 100 percent bar, Dagger pipeline, maintenance program) is specified in part 23 and ADR-0030 to ADR-0040, without gap numbers, with amendments in parts 4, 12, 14, 15 and 17. | Scope added after the 96 gaps | The listed parts exist and mention the added scope (derived). | New scope later given a gap number (derived). | none yet |
| REQ-19-008 | The table is updated in the same commit as any part that changes coverage. | Cross-cutting concerns | Commit that removes a covering section without a table change, expect flagged (derived). | Part renumbering (derived). | none yet |
| REQ-19-009 | Part 19 has no open questions of its own, and no gap depends on an open item. | Open questions | Section reads "Open questions: none. Resolved by ADR-0029" (derived). | Gap with status Open must appear in part 18 (derived). | none yet |
| REQ-19-010 | The part states the status counts: 96 rows, 94 Covered, 2 Withdrawn and 0 Open. | Design | Count the status cells, expect 94, 2 and 0 to match the text. | A row added without updating the counts (derived). | none yet |
| REQ-19-011 | Gaps that pair a need with its tool (68 and 90, 69 and 89, 53 and 91, 79 and 92) are not duplicates. The first states the need, the second names the tool, and a change to one updates its partner in the same commit. | Design | Edit row 90 only, expect the check to flag the partner row 68 (derived). | A fifth pair appears and is not listed (derived). | none yet |
| REQ-19-012 | Every automated test and every registered MCP tool carries `@SpecTrace` (Java 25) or `@spec-trace` (TypeScript/PHP) metadata naming its spec part, `REQ-XX-NNN`, and ADR (ADR-0050). | Spec-level traceability gate to code | Run Tier 2 ArchUnit/linter on a test and MCP tool missing `@SpecTrace` and verify build failure (derived). | Class-level `@SpecTrace` with method-level override resolves cleanly without duplicate errors (derived). | none yet |
| REQ-19-013 | The Tier 2 traceability gate verifies that every referenced spec part, `REQ-XX-NNN` ID, and `ADR-NNNN` exists in `docs/` and generates a requirement-to-code coverage report (ADR-0050). | Spec-level traceability gate to code | Reference a non-existent `REQ-99-999` or `ADR-9999` in a test fixture and verify Tier 2 fails (derived). | Retired or withdrawn gap reference is rejected with a clear diagnostic (derived). | none yet |

## Findings

None. All findings are closed.
