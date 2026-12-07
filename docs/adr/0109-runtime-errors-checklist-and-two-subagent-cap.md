# ADR-0109: Runtime errors checklist and two-subagent floor and cap

Status: Accepted
Date: 2026-12-07
Decided by: Owner (2026-12-07), who explicitly directed (1) adding an explicit
"runtime errors and crash paths" checklist item to both `code-review` and
`qa-review` skills and their specification descriptions, and (2) lowering the
per-task distinct subagent floor from 3 to 2 (`process.min_subagents_per_task`)
and lowering the concurrent running subagent cap from 3 to 2
(`process.max_concurrent_subagents`), running additional reviewers sequentially
one at a time with zero review skipping.
Drafted by an agent.
Supersedes: The `>= 3` distinct subagents/sessions per-task floor and `<= 3`
concurrent running subagents cap of
[ADR-0108](0108-three-subagent-floor-and-concurrency-cap.md) (replaced by
`>= 2` distinct subagents/sessions and `<= 2` concurrent running subagents).
Amends: [ADR-0037](0037-twenty-eight-review-skills.md),
[ADR-0085](0085-review-receipts-and-ci-backstop.md),
[ADR-0104](0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0108](0108-three-subagent-floor-and-concurrency-cap.md)

## Context

In plain words: two practical gaps surfaced during daily agent builds.

First, runtime crashes (unhandled exceptions, null or missing-field
dereferences, division by zero, arithmetic overflows, bad type conversions,
resource leaks such as unclosed files, connections, locks, or temp files
without cleanup traps or `try-with-resources`, missing timeouts or
cancellation, and fail-open error handling) were only implied across generic
"bugs" or "error states" bullets in the review skills. Making "runtime errors
and crash paths" an explicit checklist item in both `code-review` and
`qa-review` forces every reviewer to verify crash paths directly on every
commit.

Second, requiring 3 distinct subagents and allowing 3 concurrent running
subagents per task (`ADR-0108`) still created unnecessary concurrency pressure
on the host and model accounts when one worker and one independent reviewer
already provide full independent separation of duties. Lowering both the
per-task floor and the concurrency ceiling to **2** keeps every commit
independently reviewed by a session that did not write the change while capping
active concurrency to at most **1 active orchestrator/worker plus 1 active
reviewer or helper at a time**, running any additional reviewers sequentially
one at a time with zero review skipping.

Example: when one worker writes a change, it counts as 1 active subagent. It
launches 1 independent reviewer subagent (bringing active subagents to 2),
which reads every required `.claude/skills/<name>/SKILL.md` file (including the
updated `code-review` and `qa-review` runtime-error checklists) and reviews the
entire staged diff across all 11 core reviews plus every path-required domain
review. If a task chooses to split reviews across two specialist reviewers, it
runs Reviewer 1 first, waits for Reviewer 1 to finish, and then launches
Reviewer 2 so active subagents never exceed 2.

## Decision

### 1. Explicit "runtime errors and crash paths" checklist item in `code-review` and `qa-review`

* Update both `.claude/skills/code-review/SKILL.md` and
  `.claude/skills/qa-review/SKILL.md` (under `Owner-Approval: ADR-0109` per
  readiness rule R11) and their matching specification descriptions in
  `docs/spec/` to include an explicit **runtime errors and crash paths**
  checklist item covering:
  * Unhandled exceptions and uncaught runtime crashes.
  * Null or missing-field dereferences.
  * Division by zero, arithmetic overflow, and bad type conversions.
  * Resource leaks (unclosed files, connections, locks, or temp files without
    cleanup traps or `try-with-resources`).
  * Missing timeouts or cancellation.
  * Fail-closed error handling on every commit.

### 2. Lower the per-task minimum floor from 3 to 2 distinct subagents/sessions

* Update Part 27 setting `process.min_subagents_per_task` (owned by Part 17):
  * Default: **`2`** (down from `3`).
  * Allowed range: **`2 to 10`** (unit: `subagents`, change authority:
    `Owner (ADR)`, `Restart: No`, status: `approved (ADR-0109)`).
* Every agent across Gemini (`AGENTS.md`), Claude Code (`CLAUDE.md`), and
  OpenAI Codex (`CODEX.md`) must orchestrate at least **2 distinct
  subagents/sessions per task** with non-overlapping roles (`1. Author /
  Implementation Worker` + `2. Independent Review & Adversarial Reviewer` whose
  session ID differs from `author_session`, plus optional sequential specialist
  or helper workers).
* All 11 mandatory core reviews (`code`, `performance`, `architecture`,
  `security`, `tdd`, `observability`, `qa`, `docs`, `maintainability`,
  `jit-tests`, `adversarial`) plus every path-required domain review from
  `tools/hooks/review-receipt.sh required --domain-only` remain mandatory on
  every commit with **zero skipping** (not even on a quota stop; wait or switch
  models instead).

### 3. Lower the hard concurrent-subagent cap from 3 to 2

* Update Part 27 setting `process.max_concurrent_subagents` (owned by Part 17):
  * Default: **`2`** (down from `3`).
  * Allowed range: **`1 to 2`** (unit: `subagents`, change authority:
    `Owner (ADR)`, `Restart: No`, status: `approved (ADR-0109)`).
* At most **`2` subagents may run at the same time in total**, counting the
  active orchestrator/worker plus any active nested, worker, or review
  subagent (`1` active orchestrator/worker + `<= 1` active reviewer/helper at a
  time).
* Whenever more than 1 reviewer or helper subagent is needed, run them
  sequentially one at a time so total active subagents never exceed `2`, with
  zero review skipping. (Setting `process.max_concurrent_subagents` to `1`
  permits strictly sequential single-agent handoff with zero concurrent child
  subagents; `2` permits at most `1` concurrent child subagent.)

### 4. Update hook enforcement in `tools/hooks/receipt-helpers.sh` and `tools/hooks/review-receipt.sh`

* Under `Owner-Approval: ADR-0109` (per readiness rule R11), update
  `check_min_sessions` in `tools/hooks/receipt-helpers.sh` to require at least
  **`2` distinct session IDs** (down from `3`) across `author_session` and the
  path-required skills `$req` on `GATE_VERSION` `0.10.0+` (failing closed with
  `receipt requires >= 2 distinct sessions (got <N>)` on `< 2` or on an empty
  `GATE_VERSION`).
* In `tools/hooks/review-receipt.sh` (`cmd_verify_staged`), invoke
  `check_min_sessions` before the `adversarial != author_session` check so that
  a single-session receipt (or a receipt padded with an unrequired skill)
  reports `receipt requires >= 2 distinct sessions (got 1)` directly and keeps
  all shell mutants (`M08`, `M46`, `M47`, `M48`) cleanly killed, while still
  enforcing `adversarial != author_session` on multi-session receipts where
  `adversarial` reuses `author_session`.
* Preserve every existing anti-bypass and compatibility guardrail:
  * Padding a receipt or `Domain-Reviews:` trailer with unrequired skills does
    not count toward the `>= 2` floor (only `author_session` plus path-required
    skills `$req` are counted).
  * Reusing `author_session` across skills is deduplicated and does not inflate
    the distinct session count.
  * Independent `adversarial` session != `author_session` remains enforced.
  * Historical commits stamped `0.1.0` through `0.9.0` remain exempt in
    `check_min_sessions` and valid under `review-receipt.sh verify-commit`.

## Alternatives considered

* **Keep runtime errors implicit under existing "bugs" and "error states"
  checklist bullets.** Rejected: explicit crash-path checks (null/missing-field
  dereferences, division by zero, arithmetic overflow, bad type conversions,
  resource leaks without cleanup traps or `try-with-resources`, missing
  timeouts/cancellation, and fail-closed error handling) prevent blind spots
  across both code and QA reviews.
* **Keep the 3-subagent floor and cap from ADR-0108.** Rejected: the owner
  directed lowering both the floor and concurrency cap to 2 to cut host/model
  concurrency pressure while preserving independent review separation and
  zero-skip coverage of all 11 core + domain reviews.
* **Remove `check_min_sessions` and rely solely on `adversarial != author_session`.**
  Rejected: `check_min_sessions` enforces the `process.min_subagents_per_task`
  floor over `$req` with padding resistance and empty `GATE_VERSION`
  fail-closed behavior, keeping the floor explicit and configurable via ADR.

## Consequences

* **Two-commit rollout (`AGENTS.md` Rule 1 and R11):**
  * **Commit 1 (docs-only):** Lands `ADR-0109`, adds supersession headers to
    `ADR-0108`, `ADR-0104`, and `ADR-0105`, and updates Part 15, Part 17, Part
    20, Part 23, Part 27, Part 33, `docs/spec/README.md`, `docs/adr/README.md`,
    `docs/build-plan/README.md`, traceability tables, and `AGENTS.md`,
    `CLAUDE.md`, `CODEX.md`. Because `tools/hooks/receipt-helpers.sh` still
    enforces `>= 3` until Commit 2 lands, Commit 1 runs 2 independent
    reviewers sequentially one at a time (3 distinct sessions total, never
    exceeding 2 concurrent running subagents).
  * **Commit 2 (skills, hook, and tests under `Owner-Approval: ADR-0109`):**
    Updates `.claude/skills/code-review/SKILL.md`,
    `.claude/skills/qa-review/SKILL.md`, `tools/hooks/receipt-helpers.sh`,
    `tools/hooks/review-receipt.sh`,
    `tools/hooks/tests/test-gate-0100-hooks.sh`,
    `tools/hooks/tests/mutate-hooks.sh`, and `docs/traceability/`, proves
    GanitEvolve Mode A evidence (`R13`), passes `run-all.sh` (100 percent) and
    `mutate-hooks.sh` (`>= gates.mutation.min_score`, targeting 100 percent),
    and commits with 2 distinct sessions (author + 1 independent reviewer) to
    prove the new `>= 2` floor end-to-end.

## Verification, test cases, and edge cases

* **Test cases:**
  1. `GATE_VERSION` `0.10.0+` receipt with `1` distinct session (all required
     skills including `adversarial` reusing `author_session`) fails
     `check-commit-msg.sh` with
     `receipt requires >= 2 distinct sessions (got 1)`.
  2. `GATE_VERSION` `0.10.0+` receipt with `1` distinct session across required
     skills padded with an unrequired skill (in the receipt or `Domain-Reviews:`)
     holding a second session ID still fails with
     `receipt requires >= 2 distinct sessions (got 1)`.
  3. `GATE_VERSION` `0.10.0+` receipt with `2` distinct sessions (`author` +
     `1` independent reviewer running all 11 core + domain skills including
     `adversarial`) passes `check-commit-msg.sh`, `check-push.sh`, and
     `verify-commit`.
  4. `GATE_VERSION` `0.10.0+` receipt with `3` distinct sessions still passes.
  5. Pre-`0.10.0` `GATE_VERSION` (`0.9.0`) allows `1` distinct session in
     `check_min_sessions` (and passes `verify-staged` with `2` distinct
     sessions), while an empty `GATE_VERSION` fails closed with
     `receipt requires >= 2 distinct sessions (got 1)`.
  6. `tools/hooks/tests/mutate-hooks.sh` mutating `-ge 2` to `-ge 1` in
     `tools/hooks/receipt-helpers.sh` (`M46`), as well as `M08`, `M47`, and
     `M48`, are all KILLED (100 percent kill score).
  7. Both `.claude/skills/code-review/SKILL.md` and
     `.claude/skills/qa-review/SKILL.md` contain the explicit "runtime errors
     and crash paths" checklist item (verified by automated assertions in
     `test-gate-0100-hooks.sh`).
* **Edge cases:**
  1. A multi-session receipt where non-adversarial skills use another reviewer
     session (`>= 2` distinct sessions overall) but `adversarial` reuses
     `author_session` passes `check_min_sessions` and is still rejected by
     `adversarial session must differ from author_session` (`T6` in
     `test-review-receipt.sh`).
  2. Running additional reviewers sequentially one at a time keeps active
     running subagents `<= process.max_concurrent_subagents` (`2`) without
     skipping any mandatory core or domain review.
  3. Historical commits stamped `0.1.0` through `0.9.0` stay valid under
     `review-receipt.sh verify-commit`.
  4. Editing `.claude/skills/code-review/SKILL.md` or
     `.claude/skills/qa-review/SKILL.md` after recording a receipt invalidates
     its SHA-256 hash and forces a re-review before commit.
