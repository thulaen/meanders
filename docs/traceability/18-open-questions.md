# Traceability: part 18, open questions

Status: Draft for owner review (format: [README](README.md))
Part: [18](../spec/18-open-questions.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-18-001 | The part is one list of everything that still needs the owner, with a recommendation for each item. | Goals | Count the items in every table and check each has a recommendation or answer (derived). | An item with an empty recommendation cell (derived). | none yet |
| REQ-18-002 | The part draws a clear line between decisions already made and decisions still open. | Goals; Design | Every row sits under either an answered table or "Decisions waiting for the owner" (derived). | A row marked resolved that still sits in the waiting table (see Findings). | none yet |
| REQ-18-003 | Each item points to the part or ADR that holds its reasoning and does not repeat it. | Goals and non-goals | Every row has a non-empty Where or Part cell (derived). | Item whose ADR number does not exist (derived). | none yet |
| REQ-18-004 | The 14 questions from the brief are each listed with the answer, the ADR or part that records it. | Questions from the brief | Rows 1 to 14 exist, each with an answer and a reference. | A question whose ADR is later superseded (derived). | none yet |
| REQ-18-005 | Each "Decisions waiting for the owner" row (A to AI) is a proposal, and the recommendation is what agents do if the owner approves the part without comment. | Decisions waiting for the owner | Owner approves without comment, expect the recommendation applied (derived). | Rows A to AI have unique letters with no gaps (derived). | none yet |
| REQ-18-006 | All rows A to AI were accepted by ADR-0029. | Status after ADR-0029 to ADR-0034 | Every letter A to AI traces to ADR-0029 (derived). | Row later changed by another ADR (Y, Z, AA). | none yet |
| REQ-18-007 | The backup target (row Y) is resolved: the second machine `{BACKUP_HOST}` holds backups, the cold tier and a git mirror, with no network-attached storage (ADR-0034). | Status after ADR-0029 to ADR-0034 | Row Y reads "Resolved" and names ADR-0034 (derived). | The real host name never appears, only the placeholder. | none yet |
| REQ-18-008 | The Java vendor (Z), the signing method (AA) and the L16 sibling-link question are resolved by ADR-0035. | Status after ADR-0029 to ADR-0034 | Rows Z and AA read "Resolved" with ADR-0035 (derived). | L16 still appears as open in the method catalog table (see Findings). | none yet |
| REQ-18-009 | The method catalog items (approve agent-proposed methods, approve starting weights, L16 sibling-link question) are listed with a recommendation. | Method catalog items | Three rows present with recommendations (derived). | Each proposed method record is reviewed individually before approval. | none yet |
| REQ-18-010 | The items from earlier ADRs (retired design pack ideas, Docker Desktop licensing, Java 25 install, specification approval) are listed with a recommendation. | Items from earlier ADRs | Four rows present with recommendations (derived). | Docker Desktop terms are checked only if the owner chooses a Windows host. | none yet |
| REQ-18-011 | Under ADR-0031 no code starts until two items close: requirement identifiers with traceability files for parts 1 to 23, and the specified and approved readiness check with the hook changes for it and for Aegis. | Status after ADR-0029 to ADR-0034 | A traceability file exists for each of parts 1 to 23 and the readiness check has its own spec (derived). | The same two items appear in part 23 (see Findings). | none yet |
| REQ-18-012 | A documentation check can verify that every "Open questions" section in the parts has a matching row in this part. | Cross-cutting concerns | Add an open question to a part without a row here, expect the check to fail (derived). | Part with "None of its own" needs no row. | none yet |
| REQ-18-013 | The table is updated when the owner answers, and an answer becomes an ADR when it is a significant decision. | Cross-cutting concerns | Owner answers an item, expect the row updated in the same commit (derived). | Answer that does not meet the ADR threshold (derived). | none yet |
| REQ-18-014 | Part 18 has no open questions of its own. | Open questions | Section reads "None of its own" (derived). | Items it lists are not its own questions. | none yet |

## Findings

1. The L16 sibling-link item is listed as open under "Method catalog items" (recommendation "Decide with L10"), but "Status after ADR-0029 to ADR-0034" says ADR-0035 resolved it. One of the two statements is stale.
2. "Items from earlier ADRs" still lists "Specification approval" and "Java 25 install after the specification is approved", although the owner approved the specification (status line, ADR-0029). The rows are open in form but answered in fact.
3. The "Method catalog items" table (approve agent-proposed methods, approve starting weights) has no status, and part 23 says the rewording of "proposed" method records is closed by ADR-0029. Whether these approvals are open is unclear.
4. Rows Y, Z and AA appear under "Decisions waiting for the owner" with the word "Resolved", so the waiting table is not purely open items (see REQ-18-002).
5. The two items "Closed before code" here are the same two as in part 23, while part 23 counts "the five items above". The count does not match either list.
6. Part 23 adds a 12 GB to 13 GB edit of the performance-review skill that needs owner approval. Part 18, the single list of items to close before code, does not list it.
