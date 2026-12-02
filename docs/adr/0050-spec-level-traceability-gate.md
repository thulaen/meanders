# ADR-0050: Spec-level traceability gate from gaps to code

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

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

1. **Test and MCP tool annotations:**
   - Every Java 25 test class/method and every registered MCP tool carries a
     standardized `@SpecTrace(part = "...", req = "...", adr = "...")`
     annotation (and TypeScript/PHP tests carry an equivalent structured
     `@spec-trace` docblock/tag) referencing a valid spec part, `REQ-XX-NNN`
     row, and implementing ADR (where applicable).
2. **Tier 2 build gate:** A Tier 2 static check (ArchUnit rule for Java 25 plus
   AST/metadata linter for TypeScript and PHP) validates on every build that:
   - 100 percent of tests and 100 percent of registered MCP tools carry valid
     traceability metadata (per ADR-0032).
   - Every referenced part number, `REQ-XX-NNN` ID, and `ADR-NNNN` exists in
     `docs/spec/`, `docs/traceability/`, and `docs/adr/`.
   - Generated traceability reports link each `REQ-XX-NNN` row to its executing
     tests and MCP tools.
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
* Open question: Should `@SpecTrace` be mandatory at the test-class level with
  optional method-level overrides, or mandatory on every individual test method
  (proposed: class-level mandatory with method-level override when a class
  spans multiple requirements; owner to confirm on ADR acceptance)?
