# ADR-0069: Ultra-quality engineering gates, anti-cheating checks, compile-time null safety, and blast-radius limits

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

## Context

ADR-0032, ADR-0049, and ADR-0050 established the 100 percent pass bar, Tier 2
mutation testing, and method-level `@SpecTrace` traceability. To ensure
autonomous agent workflows cannot game quality gates, introduce subtle null or
primitive-obsession bugs, mock out real databases, bloat files, or submit
oversized unreviewable diffs, the owner codified five mandatory ultra-quality
engineering gate pillars on 2026-12-02.

## Decision

Amend part 15 (`docs/spec/15-quality-gates.md`), its traceability matrix
(`docs/traceability/15-quality-gates.md`, `REQ-15-115` through `REQ-15-119`),
`AGENTS.md`, and `lefthook.yml` (extending ADR-0050, ADR-0049, and ADR-0032):

1. **Mandatory method-level `@SpecTrace` (extending ADR-0050, `REQ-15-115`):**
   - No class-level inheritance fallback; every individual `@Test` and
     `@ParameterizedTest` method must declare `@SpecTrace` (unit tests target
     exactly 1 requirement ID; multi-ID arrays allowed only on explicitly
     tagged integration/E2E tests; internal helper tests require
     `@SpecTrace(internal = true, reason = "...")`).
   - ArchUnit enforces presence and cardinality in CI; bidirectional registry
     validation blocks hallucinated IDs and uncovered active requirements; CI
     blocks silent deletion or weakening of `@SpecTrace` tests in autonomous
     changes.
2. **Anti-cheating and real-behavior testing gates (`REQ-15-116`):**
   - `lefthook.yml` and CI fail if any diff introduces `@Disabled`, `@Ignore`,
     empty `catch` blocks, `Thread.sleep` in tests, `// CHECKSTYLE:OFF`, or
     unapproved `@SuppressWarnings`.
   - Mocking PostgreSQL, Flyway, or OpenSearch is banned; integration tests
     must use Testcontainers for database/search and WireMock (Apache-2.0) for
     external HTTP contracts.
   - Require PITest mutation testing on spec-traced modules (ADR-0049), `jqwik`
     property-based tests on parsers/ranking/graph math (ADR-0025), and golden
     snapshot tests (ApprovalTests, Apache-2.0) for BBCode rewrites and
     OpenSearch query JSON.
3. **Compile-time semantic and null safety (`REQ-15-117`):**
   - Enforce `@NullMarked` (JSpecify) + Error Prone + NullAway (MIT) so
     nullability bugs fail compilation.
   - Prevent primitive obsession with validated Java 25 value records (e.g.,
     `ThreadId`, `PostId`, `Score`) and model workflow/entity lifecycles with
     sealed interfaces and exhaustive `switch` expressions (no `default`
     fallback).
   - Use schema-first code generation (jOOQ from Flyway migrations, generated
     DTOs from schemas) instead of hand-typed SQL column strings.
4. **Anti-bloat, consistency, and supply-chain controls (`REQ-15-118`):**
   - Enforce Spotless formatting, Checkstyle/PMD complexity and size caps
     (`<= 300` lines/class, cyclomatic complexity `<= 10`, `<= 5` method
     parameters), PMD CPD copy-paste detection, and unused-dependency /
     dead-code checks.
   - Lock dependencies (Gradle lockfiles / Maven Enforcer) so no autonomous
     change can add or bump dependencies without explicit owner approval; run
     SpotBugs/FindSecBugs (or Semgrep), Gitleaks, and Trivy/OWASP dependency
     scanning in CI.
5. **Cross-model adversarial review and blast-radius limits (`REQ-15-119`):**
   - Cap agent changes to one focused vertical task, flagging `> 400` non-test
     changed lines for splitting.
   - Require an isolated second model to adversarially review every diff
     against the referenced spec clauses before promotion, and establish
     canonical exemplar files (service, repository, Testcontainers test) in
     `AGENTS.md` during the first vertical slice.

## Alternatives considered

* **Advisory-only lint warnings:** Easily ignored by autonomous agents under
  iteration pressure.
* **Mocking PostgreSQL and OpenSearch in unit tests:** Hides SQL dialect, RLS,
  Flyway migration, and OpenSearch RRF query bugs until production.

## Consequences

* Hardens Tier 1 (`lefthook.yml`) and Tier 2/3 CI against test-gaming,
  nullability defects, primitive obsession, dependency drift, and oversized
  agent diffs.
* Amends `docs/spec/15-quality-gates.md`,
  `docs/traceability/15-quality-gates.md`, `AGENTS.md`, and `lefthook.yml`.
  Open questions: none.
