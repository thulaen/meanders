# Requirement traceability

Status: Approved format (ADR-0031, part 23)

Each specification part has one file here, named like the part
(`04-infrastructure.md`). A file lists every requirement of its part.

## Identifier

`REQ-<part>-<number>`, for example `REQ-04-012`. The part is two digits (use
`A` for Appendix A: `REQ-A-001`). Numbers start at 001 in reading order and are
never reused. A removed requirement keeps its row, and its Requirement cell starts with `Withdrawn:`.

## Row format

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|

* **Requirement.** One testable sentence. It restates the part's text and adds
  nothing new. A requirement that the part does not state does not get a row.
* **Section.** The heading of the part that states it.
* **Test cases.** At least one, written as a plain sentence (input, expected
  result). Take them from the part's testing text, the method records' `Tests`
  fields or the obvious check of the stated rule.
* **Edge cases.** At least one thing to be careful of (empty, limit, failure,
  concurrency, privacy). Take them from the part's text where it gives them.
* **Code.** `none yet` until code exists. Then the module and class.

A test or edge case that the part does not state itself is marked `(derived)`,
so the owner can see which ones the author added.

## Rules

* One row per requirement. No two rows say the same thing (no duplication).
* Rows that conflict with another part or an ADR are not written down. They are
  reported in the commit message and fixed in the specification first.
* Method records (`docs/methods/`) already carry `Tests` and settings. Their
  requirements are one row per method family (45 rows) in `07-methods-framework.md`
  and link to the family file, whose per-method `Tests` fields are the test cases.

## Findings

Each file ends with a `Findings` section: contradictions, open questions
inside approved parts, missing defaults and overlaps that the author met while
writing the rows. Under ADR-0031 every finding is closed in the specification
before code that depends on it. Part 18 tracks the closing work. A finding
closes when the part is fixed and the row is updated or its Requirement cell starts with `Withdrawn:`.
