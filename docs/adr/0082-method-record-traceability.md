# ADR-0082: Method record traceability in the readiness check

Status: Accepted (amended in part by ADR-0091 and ADR-0095 — 70 method families in FAM_RE)
Date: 2026-12-03
Decided by: Owner (thulaen), who accepted ADR-0082 and approved the hook edit on 2026-12-03. Drafted by an agent.

## Context

The 45 method family files in `docs/methods/` (C1–C20, L1–L20, M1–M5; 450
methods total) are approved under ADR-0029 and ADR-0073, but the readiness
check (`tools/hooks/readiness/`) currently accepts only spec traceability files
at `docs/traceability/NN-name.md` (or `appendix-a-patent-research.md`) with IDs
matching `REQ-<NN or A>-<NNN>`. Individual methods cannot yet be traced from
code and tests to their method records.

## Decision

1. **ID format.** Method requirements use `REQ-<family id>-<3 digits>`, where
   `<family id>` matches `(C([1-9]|1[0-9]|20)|L([1-9]|1[0-9]|20)|M[1-5])`
   (for example `REQ-C11-001`, `REQ-M1-001`, `REQ-L20-010`). Existing spec IDs
   (`REQ-<NN or A>-<NNN>`) remain valid and unchanged.
2. **File location.** Each method family has one traceability file at
   `docs/traceability/methods/<family file name>.md` (for example
   `docs/traceability/methods/M1-guardrails.md`), matching
   `docs/methods/<family file name>.md` by exact basename.
3. **Section mapping.** The `Section` cell must match a heading of the paired
   family file in `docs/methods/<family file name>.md` (for example
   `C11.1 Answer-format match`), using the same case-insensitive substring rule
   as R5.
4. **Requirements per method.** Each method in a family file gets one
   requirement row for the method itself, plus one row for each named feature
   flag and one row for each named telemetry item in its record. Each row
   restates what the record already says and adds nothing new; any test or edge
   case not stated in the record is marked `(derived)`.
5. **Readiness rules extended.** Rules R1, R2, R4, R5, R6, R7, R8, R9, and R10
   are extended to cover `docs/traceability/methods/*.md` and `docs/methods/*.md`.
   In addition, R5 enforces per-method coverage: every method heading
   (`### <family>.<number> ...`) in a family file that has a traceability file
   must be referenced by at least one non-withdrawn requirement row.
6. **Spec amendment.** Part 23 (`docs/spec/23-aegis-and-quality-loop.md`) owns
   the readiness check and is amended with the exact rules, test cases, and
   edge cases (`REQ-23-081` to `REQ-23-083`). Hook implementation follows only
   after the owner accepts this ADR.

Clarification (owner-approved 2026-12-03): when a family record states one
feature-flag naming scheme and one telemetry contract for all its methods, the
family traceability file has one combined feature-flag row and one combined
telemetry row, because the record states them once. A method with its own
distinct flag or telemetry item still gets its own row.

## Alternatives considered

* Flat files in `docs/traceability/method-<family>.md`: mixes 45 method files
  with the 34 spec part files.
* Strictly one row per method without feature flag or telemetry rows: loses
  traceability for rollout flags and telemetry contracts named in method
  records.
* No per-method heading coverage check: allows a method to be silently omitted
  from its family traceability file.

## Consequences

* `tools/hooks/readiness/` (`rows.sh`, `commit.sh`, `rules-tree.sh`,
  `rules-commit.sh`) and `tools/hooks/tests/` will be updated in a follow-up
  commit carrying `Owner-Approval: ADR-0082`.
* `docs/traceability/methods/` will hold 45 traceability files covering all 450
  methods.
* Existing spec traceability files and all 619 existing readiness test cases
  continue to pass unchanged.
