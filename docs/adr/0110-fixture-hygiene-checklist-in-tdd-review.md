# ADR-0110: Explicit test fixtures checklist in tdd-review

Status: Accepted
Date: 2026-12-07
Decided by: Owner (2026-12-07), who explicitly directed adding an explicit
test fixtures checklist item to `.claude/skills/tdd-review/SKILL.md` (and its
matching specification descriptions and automated tests) covering hermetic,
realistic and schema-aligned, deterministic, and redacted fixtures.
Drafted by an agent.
Amends: [ADR-0037](0037-twenty-eight-review-skills.md),
[ADR-0039](0039-path-aware-review-hook-enforcement.md),
[ADR-0109](0109-runtime-errors-checklist-and-two-subagent-cap.md)

## Context

In plain words: bad test fixtures silently hide real bugs and cause flaky or
unsafe test runs. Previously, `.claude/skills/tdd-review/SKILL.md` only
mentioned "Flaky or unrealistic tests" in passing, while the concrete rules for
test fixtures lived in separate documents (`ADR-0019` for redaction, `ADR-0069`
for banning real-backend mocks, `ADR-0106` for hermetic temp-root and git
isolation, and parts 26 and 29 for fixed clocks and explicit random seeds).

Making **test fixtures** an explicit checklist item inside `tdd-review` ensures
that every reviewer directly inspects test data and fixture setup on every
commit, just as [ADR-0109](0109-runtime-errors-checklist-and-two-subagent-cap.md)
made runtime errors and crash paths explicit in `code-review` and `qa-review`.

Example: suppose a test writes a fake JSON payload that omits a required
contract field, calls `Instant.now()` to stamp a fixture row, reads the host
repository's `.git/config`, or puts a real site domain in a sample URL. Even if
all assertions pass today, the test is brittle, misleading, or unsafe. With an
explicit `Test fixtures:` bullet in `tdd-review`, the reviewer checks all four
fixture-hygiene rules directly and blocks the commit before those defects land.

## Decision

### 1. Explicit test fixtures checklist item in `tdd-review`

* Update `.claude/skills/tdd-review/SKILL.md` (landing under
  `Owner-Approval: ADR-0110` per readiness rule R11) and its matching
  specification descriptions in `docs/spec/` (parts 15, 17, 20, and 23),
  `docs/traceability/`, `docs/build-plan/README.md`, `AGENTS.md`, `CLAUDE.md`,
  and `CODEX.md` to include an explicit **test fixtures** checklist item
  (`Test fixtures:`) covering four properties:
  * **Hermetic:** test fixtures are self-contained and never depend on host
    repository state, live `.git`, or outside files; temporary fixtures live
    under `/srv/data` (or the allowed CI temp roots defined in
    [ADR-0106](0106-hook-test-git-environment-isolation.md)) and clean
    up on exit.
  * **Realistic and schema-aligned:** fixtures match real schemas and contracts
    rather than stale or drifting fake payloads, and never mock PostgreSQL,
    Flyway, or OpenSearch ([ADR-0069](0069-ultra-quality-engineering-gates.md)).
  * **Deterministic:** fixtures use injected fixed clocks and explicit seeds,
    never wall-clock `now()` or unseeded randomness (part 26, part 29).
  * **Redacted:** fixtures contain zero owner site names, identifying details,
    or real secrets ([ADR-0019](0019-license-and-site-privacy.md)).

### 2. Automated regression assertions and unchanged gate topology

* Add automated assertions in `tools/hooks/tests/test-gate-0100-hooks.sh`
  verifying that `.claude/skills/tdd-review/SKILL.md` includes the explicit
  `Test fixtures:` checklist item covering hermetic (`/srv/data`, cleanup),
  realistic and schema-aligned (no mocking PostgreSQL, Flyway, or OpenSearch),
  deterministic (fixed clocks and explicit seeds), and redacted (`ADR-0019`)
  fixtures.
* Keep `tools/hooks/GATE_VERSION` at `0.10.0`, keep the 11-core / 19-domain /
  31-skill-directory layout unchanged, and leave production hook scripts
  (`tools/hooks/*.sh`) untouched. Because `review-receipt.sh` hashes every
  required `SKILL.md` file with SHA-256, updating `tdd-review/SKILL.md`
  automatically binds future receipts to the expanded checklist.

## Alternatives considered

* **Keep fixture hygiene implicit under "Flaky or unrealistic tests" in
  `tdd-review`.** Rejected: general wording lets reviewers overlook stale fake
  payloads, host `.git` coupling, wall-clock dependence, temp-file leaks, or
  unredacted fixture values unless each property is called out explicitly.
* **Create a twelfth mandatory core review skill (`fixtures-review`).** Rejected:
  fixture hygiene belongs directly inside `tdd-review`; adding another core
  skill would increase commit-hook surface area and review ceremony without
  adding independent value.

## Consequences

* **Two-commit rollout (`AGENTS.md` Rule 1 and R11):**
  * **Commit 1 (docs-only):** Lands `ADR-0110`, updates `docs/adr/README.md`,
    `docs/spec/README.md`, parts 15, 17, 20, and 23, matching traceability
    tables, `docs/build-plan/README.md`, and `AGENTS.md`, `CLAUDE.md`, and
    `CODEX.md`, reviewed under the two-subagent floor and max-2 concurrency cap
    ([ADR-0109](0109-runtime-errors-checklist-and-two-subagent-cap.md)).
  * **Commit 2 (skill and test under `Owner-Approval: ADR-0110`):** Updates
    `.claude/skills/tdd-review/SKILL.md`, adds automated fixture-checklist
    assertions to `tools/hooks/tests/test-gate-0100-hooks.sh`, updates matching
    `docs/traceability/*.md` `Code` cells, passes `tools/hooks/tests/run-all.sh`
    at 100 percent, and passes all 11 core reviews (including the updated
    `tdd-review`) plus path-required domain reviews.

## Verification, test cases, and edge cases

* **Test cases:**
  1. `.claude/skills/tdd-review/SKILL.md` contains the explicit
     `Test fixtures:` checklist bullet covering hermetic (`/srv/data` temp
     fixtures with exit cleanup, zero host repo or live `.git` dependency),
     realistic and schema-aligned (matching real schemas/contracts, never
     mocking PostgreSQL, Flyway, or OpenSearch), deterministic (injected fixed
     clocks and explicit seeds, never wall-clock `now()` or unseeded
     randomness), and redacted (`ADR-0019`, zero owner site names, identifying
     details, or real secrets), verified by automated assertions in
     `tools/hooks/tests/test-gate-0100-hooks.sh`.
  2. `tools/hooks/tests/run-all.sh` passes at 100 percent with the new
     `tdd-review` fixture-checklist assertions active.
  3. `tools/hooks/check-readiness.sh --all`, `--staged`, `--message`, and
     `--ci --commit` pass cleanly for Commit 1 and Commit 2 (with
     `Owner-Approval: ADR-0110` on Commit 2).
  4. `tools/hooks/review-receipt.sh verify-commit` passes on both Commit 1 and
     Commit 2 under `GATE_VERSION` `0.10.0` with `>= 2` distinct sessions.
* **Edge cases:**
  1. A fixture that reads host `.git/config`, depends on outside host files,
     writes temp files outside `/srv/data` (or allowed CI temp roots per
     `ADR-0106`), or skips cleanup on exit fails `tdd-review` as blocking.
  2. A fixture that mocks PostgreSQL, Flyway, or OpenSearch, or drifts from its
     real OpenAPI, event, or database schema, fails `tdd-review` as blocking.
  3. A fixture using wall-clock `now()` or unseeded randomness fails
     `tdd-review` as blocking.
  4. A fixture containing an owner site name, identifying detail, or real
     secret fails `tdd-review` (and `privacy-redaction`) as blocking
     (`ADR-0019`), while documentation-only commits with no test fixtures still
     run `tdd-review` cleanly on testable acceptance criteria.
  5. Editing `.claude/skills/tdd-review/SKILL.md` after recording a review
     receipt invalidates its SHA-256 hash and forces a re-review before commit.
