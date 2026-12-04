# Traceability: part 19, gap traceability

Status: Approved 2026-12-04 with its part (ADR-0029, ADR-0096, ADR-0097) (format: [README](README.md))
Part: [19](../spec/19-gap-traceability.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-19-001 | Withdrawn: superseded by `REQ-19-014` (`1..232` gap coverage, ADR-0096). | Design | — | — | none yet |
| REQ-19-002 | Withdrawn: superseded by `REQ-19-014` (`1..232` contiguous gap check, ADR-0096). | Cross-cutting concerns | — | — | none yet |
| REQ-19-003 | Each row's status is one of Covered, Withdrawn or Open. Covered means a part specifies the gap, Withdrawn means an accepted ADR removed it, Open means a decision waits for the owner. | Design | Row with status "Maybe", expect the check to fail (derived). | A status with a note, such as "Covered (note: ...)", is rejected (derived). Gap 27 reads plain Covered. | none yet |
| REQ-19-004 | Gaps 20 and 54 are withdrawn by ADR-0005, with home part "none". | Context; Design | Rows 20 and 54 read Withdrawn with ADR-0005. | A withdrawn gap must not name a part (derived). | none yet |
| REQ-19-005 | Every part number named in the table exists. | Cross-cutting concerns | Table names part 99, expect the check to fail. | Multi-part homes such as "3, 11" are each checked (derived). | none yet |
| REQ-19-006 | Gap 56 (coordination between build agents) is covered by part 17. | Design | Row 56 names part 17 and its rules (derived). | Part 17 is renumbered or split (derived). | none yet |
| REQ-19-007 | Scope added after the 96 gaps (Aegis, readiness rule, 100 percent bar, Dagger pipeline, maintenance program) is specified in part 23 and ADR-0030 to ADR-0040, without gap numbers, with amendments in parts 4, 12, 14, 15 and 17. | Scope added after the 96 gaps | The listed parts exist and mention the added scope (derived). | New scope later given a gap number (derived). | none yet |
| REQ-19-008 | The table is updated in the same commit as any part that changes coverage. | Cross-cutting concerns | Commit that removes a covering section without a table change, expect flagged (derived). | Part renumbering (derived). | none yet |
| REQ-19-009 | Part 19 has no open questions of its own, and no gap depends on an open item. | Open questions | Section reads "Open questions: none. Resolved by ADR-0029" (derived). | Gap with status Open must appear in part 18 (derived). | none yet |
| REQ-19-010 | Withdrawn: superseded by `REQ-19-014` (232 rows: 230 Covered, 2 Withdrawn, 0 Open; ADR-0096). | Design | — | — | none yet |
| REQ-19-011 | Gaps that pair a need with its tool (68 and 90, 69 and 89, 53 and 91, 79 and 92) are not duplicates. The first states the need, the second names the tool, and a change to one updates its partner in the same commit. | Design | Edit row 90 only, expect the check to flag the partner row 68 (derived). | A fifth pair appears and is not listed (derived). | none yet |
| REQ-19-012 | Every individual `@Test` / `@ParameterizedTest` method and every registered MCP tool carries method-level `@SpecTrace` / `@spec-trace` (no class-level fallback; unit tests target 1 ID; multi-ID only on integration/E2E; internal opt-out requires `reason`) (ADR-0050). | Spec-level traceability gate to code | Run Tier 2 ArchUnit/linter on a test method relying on class-level annotation or missing `@SpecTrace` and verify build failure (derived). | Unit test declaring 2 requirement IDs fails cardinality check; internal helper with `internal = true` and non-empty `reason` passes (derived). | none yet |
| REQ-19-013 | The Tier 2 traceability gate performs a bidirectional registry check against `docs/` (blocking stale IDs and flagging active requirements with zero passing tests) and pairs with mutation testing (ADR-0049) to block hollow tests (ADR-0050). | Spec-level traceability gate to code | Reference a non-existent `REQ-99-999` or leave an active requirement with zero passing tests and verify Tier 2 fails (derived). | Hollow test with `@SpecTrace` and no assertions is caught by the paired PITest mutation gate (derived). | none yet |
| REQ-19-014 | The gap traceability table maps all 261 gaps (`1–96` initial, `97–232` from ADR-0096, and `233–261` pre-coding blockers and real-world gaps from ADR-0097: 259 Covered, 2 Withdrawn, 0 Open), and a Tier 1 check fails if any gap number `1..261` is missing or cites a non-existent part. | Design, Cross-cutting concerns | Parse Part 19 table and assert contiguous rows `1..261`, exact status values (`259 Covered`, `2 Withdrawn`, `0 Open`), and valid part references (derived). | A row carrying a note in Status or an unmapped gap number fails the check (derived). | none yet |

## Findings

None. All findings are closed.
