# ADR-0050: Spec-level traceability gate from gaps to code

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

## Context

Part 19 (`docs/spec/19-gap-traceability.md`) maps the 96 handoff-brief gaps to
specification parts, and ADR-0042 enforces commit-time readiness annotations on
changed files (`REQ-XX-NNN`). However, there is no build-time Tier 2 gate
verifying that every automated test and every registered MCP tool declares the
specification part and ADR it implements, leaving a gap between specification
traceability and compiled code.

## Decision

Extend part 19 (`docs/spec/19-gap-traceability.md`) and its traceability matrix
(`docs/traceability/19-gap-traceability.md`, `REQ-19-012` and `REQ-19-013`)
downward from gaps to code with a **Tier 2 spec-level traceability gate**:

1. **Method-level test and MCP tool annotations (no class-level fallback):**
   - Every individual `@Test` / `@ParameterizedTest` method in Java 25 and
     every registered MCP tool carries `@SpecTrace` (and TypeScript/PHP tests
     carry an equivalent per-test `@spec-trace` tag). Class-level inheritance
     fallback is forbidden.
   - Unit test methods must target **exactly 1** requirement ID; multi-ID
     arrays are permitted only on explicitly tagged integration/E2E tests.
   - Internal helper/utility tests not tied to a spec clause must declare an
     explicit opt-out tag (`@SpecTrace(internal = true, reason = "...")`) so
     nothing is left untagged by accident.
2. **Tier 2 mechanical enforcement and bidirectional registry check:**
   - An ArchUnit rule in CI (plus AST/metadata linter for TypeScript and PHP)
     enforces method-level presence and cardinality on 100 percent of tests and
     registered MCP tools (ADR-0032).
   - CI parses the `docs/spec/` + `docs/traceability/` + `docs/adr/` registry
     to block hallucinated or stale IDs **and** generates a bidirectional
     traceability report flagging any active spec requirement with zero passing
     tests.
   - Paired with PITest / StrykerJS / Infection mutation testing (ADR-0049) on
     spec-traced modules so hollow tests cannot game traceability.
3. **Harmony with ADR-0042:** Extends rather than duplicates ADR-0042's
   pre-commit readiness hook by adding compile-time/AST verification across the
   full test and MCP tool inventory in Tier 2.
4. **Module ownership:** Enforced by the existing build/CI gate toolchain (no
   new application module).

## Alternatives considered

* **Manual traceability spreadsheets:** Drift immediately as code evolves.
* **Commit-hook regex scanning alone (ADR-0042):** Cannot inspect compiled Java
  annotations or registered MCP tool beans to guarantee 100% coverage.

## Consequences

* Closes the traceability chain end-to-end: Brief Gap -> Spec Part ->
  `REQ-XX-NNN` / `ADR-NNNN` -> Test & MCP Tool.
* Amends `docs/spec/19-gap-traceability.md` and
  `docs/traceability/19-gap-traceability.md`.
* Method-level `@SpecTrace` cardinality, internal opt-out, bidirectional
  registry check, and mutation-testing pairing confirmed by owner on
  2026-12-02. Open questions: none.
