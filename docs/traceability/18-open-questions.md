# Traceability: part 18, open questions

Status: Approved with its part (ADR-0029, ADR-0042) (format: [README](README.md))
Part: [18](../spec/18-open-questions.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-18-001 | The part is one list of every owner decision and action, with a recommendation for each item. | Goals | Count the items in every table and check each has a recommendation or answer (derived). | An item with an empty recommendation cell (derived). | none yet |
| REQ-18-002 | The part draws a clear line between decisions already made and decisions still open. | Goals; Design | Every row sits under a table whose heading states its status: answered, accepted by ADR-0029, resolved, owner action or to close before code (derived). | Rows Y, Z and AA read "Resolved by" a later ADR inside the accepted table (stated in the section text). | none yet |
| REQ-18-003 | Each item points to the part or ADR that holds its reasoning and does not repeat it. | Goals and non-goals | Every row has a non-empty Where or Part cell (derived). | Item whose ADR number does not exist (derived). | none yet |
| REQ-18-004 | The 14 questions from the brief are each listed with the answer, the ADR or part that records it. | Questions from the brief | Rows 1 to 14 exist, each with an answer and a reference. | A question whose ADR is later superseded (derived). | none yet |
| REQ-18-005 | Each row A to AI was a proposal, and the recommendation, accepted by ADR-0029, is what agents do. | Owner decisions A to AI (accepted) | Owner approves without comment, expect the recommendation applied (derived). | Rows A to AI have unique letters with no gaps (derived). | none yet |
| REQ-18-006 | All rows A to AI were accepted by ADR-0029. | Status after ADR-0029 to ADR-0042 | Every letter A to AI traces to ADR-0029 (derived). | Row later changed by another ADR (Y, Z, AA). | none yet |
| REQ-18-007 | The backup target (row Y) is resolved: the second machine `{BACKUP_HOST}` holds backups, the cold tier and a git mirror, with no network-attached storage (ADR-0034). | Status after ADR-0029 to ADR-0042 | Row Y reads "Resolved" and names ADR-0034 (derived). | The real host name never appears, only the placeholder. | none yet |
| REQ-18-008 | The Java vendor (Z), the signing method (AA) and the L16 sibling-link question are resolved by ADR-0035. | Status after ADR-0029 to ADR-0042 | Rows Z and AA read "Resolved" with ADR-0035 (derived). | The L16 row reads "Resolved by ADR-0035" in the method catalog table. | none yet |
| REQ-18-009 | The method catalog items (approve agent-proposed methods, approve starting weights, L16 sibling-link question) are listed with a recommendation and a status (approved by ADR-0029, resolved by ADR-0035). | Method catalog items | Three rows present, each with a recommendation and a status (derived). | Each proposed method record is reviewed individually before approval. | none yet |
| REQ-18-010 | The items from earlier ADRs (retired design pack ideas, Docker Desktop licensing, Java 25 install, specification approval) are listed with a recommendation and a status. | Items from earlier ADRs | Four rows present, each with a recommendation and a status (derived). | Docker Desktop terms are checked only if the owner chooses a Windows host. | none yet |
| REQ-18-011 | Under ADR-0031 the earlier items that blocked code are closed (ADR-0041, ADR-0042); the current method setting ownership item must close before the method code it names, and the Dagger rootless-sandbox acceptance test before the pipeline is built. | Status after ADR-0029 to ADR-0042 | A traceability file exists for each of parts 1 to 23 and the readiness check has its own spec (derived). | Part 23 lists the same pipeline test, and the current item is tracked in the Current items table. | none yet |
| REQ-18-012 | A documentation check can verify that every "Open questions" section in the parts has a matching row in this part. | Cross-cutting concerns | Add an open question to a part without a row here, expect the check to fail (derived). | Part with "None of its own" needs no row. | none yet |
| REQ-18-013 | The table is updated when the owner answers, and an answer becomes an ADR when it is a significant decision. | Cross-cutting concerns | Owner answers an item, expect the row updated in the same commit (derived). | Answer that does not meet the ADR threshold (derived). | none yet |
| REQ-18-014 | Part 18 has no open questions of its own. | Open questions | Section reads "Open questions: none. Resolved by ADR-0029" (derived). | Items it lists are not its own questions. | none yet |
| REQ-18-015 | The current items to close before code are listed with a recommendation and a status. | Current items to close before code | The method record setting ownership item is present with a recommendation and the ADR-0083, ADR-0084 status (derived). | An item closes, expect its row updated and its status changed in the same commit (derived). | none yet |

## Findings

* The method setting ownership conflict between C6.9, C13.1, C13.4, C18.10,
  C19.2–C19.4, C19.6–C19.9, C20.5, part 9, part 2, part 5, part 8 and part 27
  is open. ADR-0084 keeps the method records' names and limits until an
  owner-approved record change or a part 9, part 2, part 5, part 8 and part 27
  correction aligns them; it must close before the method code it names
  (REQ-18-015).
