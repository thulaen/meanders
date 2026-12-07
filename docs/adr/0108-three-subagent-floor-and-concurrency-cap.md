# ADR-0108: Three-subagent floor and max-3 concurrency cap

Status: Accepted
Superseded by: [ADR-0109](0109-runtime-errors-checklist-and-two-subagent-cap.md) (3-subagent floor and max-3 concurrency cap replaced by `>= 2` distinct subagents/sessions and `<= 2` concurrent running subagents, plus explicit runtime errors and crash paths checklist in `code-review` and `qa-review`)
Date: 2026-12-06
Decided by: Owner (2026-12-06), who explicitly directed lowering the per-task
minimum distinct subagent floor from 5 to 3 distinct subagents/sessions and
enforcing a hard cap of at most 3 concurrent running subagents at a time
(counting the active orchestrator/worker plus any nested review or helper
subagents), running mandatory reviews in sequential batches of at most 2
concurrent reviewers so zero reviews are ever skipped.
Drafted by an agent.
Supersedes: The `>= 5` distinct subagents/sessions per-task floor of
[ADR-0104](0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md)
and
[ADR-0105](0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md)
(replaced by `>= 3` distinct subagents/sessions and `<= 3` concurrent running
subagents).
Amends: [ADR-0085](0085-review-receipts-and-ci-backstop.md),
[ADR-0104](0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md)

## Context

In plain words: requiring 5 distinct subagents on every task meant that even
a small, focused change had to spin up 4 extra reviewer or helper sessions to
satisfy the commit hook, and running 4 or 5 subagents at the same time on the
same machine or model account caused unnecessary rate-limit pressure, memory
overhead, and coordination noise.

Lowering the per-task floor from 5 to **3 distinct subagents/sessions** keeps
strict three-way separation of duties on every commit ((1) the author who
writes the change, (2) a core and domain review panel, and (3) a fresh
independent adversarial reviewer who did not write the change) while eliminating
artificial reviewer splitting. Pairing that floor with a hard cap of **at most 3
running subagents at a time in total** keeps host load and API concurrency
predictable without ever skipping a single mandatory core or domain review.

Example: when one agent writes a hook fix, it counts as 1 active agent. It can
launch at most 2 reviewer subagents at the same time (for example, Reviewer 1
running the core and domain review skills and Reviewer 2 running the independent
adversarial review), giving 3 running subagents total and 3 distinct session IDs
in the diff-bound review receipt. If a larger task needs 4 reviewer roles, it
runs them in two sequential batches of 2 so at most 3 agents are ever active at
once.

## Decision

### 1. Lower the per-task minimum floor from 5 to 3 distinct subagents/sessions

* Update Part 27 setting `process.min_subagents_per_task` (owned by Part 17):
  * Default: **`3`** (down from `5`).
  * Allowed range: **`3 to 10`** (unit: `subagents`, change authority:
    `Owner (ADR)`, `Restart: No`, status: `approved (ADR-0108)`).
* Every agent across Gemini (`AGENTS.md`), Claude Code (`CLAUDE.md`), and
  OpenAI Codex (`CODEX.md`) must orchestrate at least **3 distinct subagents
  per task** with non-overlapping roles (for example: `1. Author /
  Implementation Worker`, `2. Core & Domain Review Panel`, `3. Independent
  Adversarial Reviewer` with a distinct session ID, plus optional specialist or
  parallel workers on larger tasks).
* The independent adversarial review requirement from `ADR-0085` remains
  unchanged and mandatory: `adversarial` must always run in an independent
  subagent whose session ID differs from `author_session`.

### 2. Enforce a hard cap of at most 3 concurrent running subagents

* Add Part 27 setting `process.max_concurrent_subagents` (owned by Part 17):
  * Default: **`3`**.
  * Allowed range: **`1 to 3`** (unit: `subagents`, change authority:
    `Owner (ADR)`, `Restart: No`, status: `approved (ADR-0108)`).
* At most **`3` subagents may be running at the same time in total**, counting
  the active orchestrator/worker itself plus every active nested, worker, or
  review subagent.
* While an orchestrator or worker is active, it launches at most **2**
  concurrent reviewer or helper subagents at a time (`1` active orchestrator +
  `<= 2` active subagents `<= 3`). Whenever more than 2 reviewer or worker
  subagents are needed, they run in sequential batches of `<= 2`. (Setting
  `process.max_concurrent_subagents` to `1` permits strictly sequential
  single-agent handoff with zero concurrent child subagents; `2` permits `1`
  concurrent child subagent; `3` permits up to `2` concurrent child subagents.)
* **Zero review skipping:** All 11 mandatory core reviews (`code`,
  `performance`, `architecture`, `security`, `tdd`, `observability`, `qa`,
  `docs`, `maintainability`, `jit-tests`, `adversarial`) plus every
  path-required domain review from `tools/hooks/review-receipt.sh required
  --domain-only` remain mandatory on every commit and are never skipped (not
  even on a quota stop; wait or switch models instead). Every reviewer must
  actually open and follow its assigned `.claude/skills/<name>/SKILL.md` files
  and review the final staged diff.

### 3. Update hook enforcement in `tools/hooks/receipt-helpers.sh`

* Under `Owner-Approval: ADR-0108` (per readiness rule R11), update
  `check_min_sessions` in `tools/hooks/receipt-helpers.sh` to require at least
  **`3` distinct session IDs** (down from `5`) across `author_session` and the
  path-required skills `$req` on `GATE_VERSION` `0.10.0+` (failing closed with
  `receipt requires >= 3 distinct sessions (got <N>)` on `< 3` or on an empty
  `GATE_VERSION`).
* Preserve every existing anti-bypass and compatibility guardrail:
  * Padding a receipt or `Domain-Reviews:` trailer with unrequired skills does
    not count toward the `>= 3` floor (only `author_session` plus path-required
    skills `$req` are counted).
  * Reusing `author_session` as a reviewer session ID is deduplicated and does
    not inflate the distinct session count.
  * Independent `adversarial` session != `author_session` remains enforced.
  * Historical commits stamped `0.1.0` through `0.9.0` remain exempt in
    `check_min_sessions` and valid under `review-receipt.sh verify-commit`.
* All non-subagent decisions in `ADR-0104`, `ADR-0105`, and `ADR-0107` remain
  fully active (including the eleventh core review `jit-tests`, Meta Infer
  `v1.3.0`, `auto-sync-github.sh`, liveness-only `<= 5m` watchdogs via
  `process.reviews_watchdog_seconds` and `process.subagent_watchdog_seconds`,
  Dell single-heavy-test lock, AWS CodeBuild `eu-west-1` CI, and
  `searchmodel -> linkmethods` `LinkAdaptationProfile`).

## Alternatives considered

* **Keep the 5-subagent floor and only cap concurrency at 3.** Rejected: forcing
  5 distinct sessions on every commit while capping concurrency at 3 requires at
  least two sequential reviewer batches on even trivial commits, adding latency
  without increasing review coverage beyond author + independent panel +
  independent adversarial reviewer.
* **Lower the floor to 2 sessions (author + one reviewer).** Rejected: combining
  all core/domain reviews and the adversarial review into a single reviewer
  session weakens independence between constructive review and adversarial
  challenge. Three distinct sessions preserve full three-way separation.
* **Drop mandatory reviews on small commits.** Rejected: Meanders requires all
  11 core reviews plus path-required domain reviews on every commit with zero
  skipping (`ADR-0039`, `ADR-0085`, `ADR-0095`, `ADR-0104`, `ADR-0107`).

## Consequences

* **Two-commit rollout (`AGENTS.md` Rule 1 and R11):**
  * **Commit 1 (docs-only):** Lands `ADR-0108`, updates Part 27, Part 17,
    Part 20, Part 23, Part 33, `docs/spec/README.md`, `docs/adr/README.md`,
    `docs/build-plan/README.md`, traceability tables, and `AGENTS.md`,
    `CLAUDE.md`, `CODEX.md`. Because `tools/hooks/receipt-helpers.sh` still
    enforces `>= 5` until Commit 2 lands, Commit 1 runs 4 reviewers in two
    sequential batches of 2 (5 distinct sessions total, never exceeding 3
    concurrent running agents).
  * **Commit 2 (hook and test change under `Owner-Approval: ADR-0108`):**
    Updates `tools/hooks/receipt-helpers.sh`,
    `tools/hooks/tests/test-gate-0100-hooks.sh`,
    `tools/hooks/tests/mutate-hooks.sh`, and `docs/traceability/`, proves
    GanitEvolve Mode A evidence (`R13`), passes `run-all.sh` (100%) and
    `mutate-hooks.sh` (`>= gates.mutation.min_score`), and commits with 3
    distinct sessions (author + 2 concurrent reviewers in 1 batch) to prove the
    new floor end-to-end.

## Verification, test cases, and edge cases

* **Test cases:**
  1. `GATE_VERSION` `0.10.0+` receipt with `2` distinct sessions (`author` +
     `adversarial`, with all non-adversarial required skills reusing `author` or
     `adversarial`) fails `check-commit-msg.sh` with
     `receipt requires >= 3 distinct sessions (got 2)`.
  2. `GATE_VERSION` `0.10.0+` receipt with `2` distinct sessions across required
     skills padded with an unrequired skill (in the receipt or `Domain-Reviews:`)
     holding a third session ID still fails (`got 2`).
  3. `GATE_VERSION` `0.10.0+` receipt with `3` distinct sessions (`author` +
     `1` core/domain reviewer + `1` independent `adversarial` reviewer) passes
     `check-commit-msg.sh`, `check-push.sh`, and `verify-commit`.
  4. `GATE_VERSION` `0.10.0+` receipt with `5` distinct sessions still passes.
  5. Pre-`0.10.0` `GATE_VERSION` (`0.9.0`) accepts `2` distinct sessions
     (`author` + `adversarial`), while an empty `GATE_VERSION` fails closed and
     rejects `2` distinct sessions.
  6. `tools/hooks/tests/mutate-hooks.sh` mutating `-ge 3` to `-ge 2` in
     `tools/hooks/receipt-helpers.sh` (`M46`) is KILLED by
     `test-gate-0100-hooks.sh`.
* **Edge cases:**
  1. Reusing `author_session` on all non-adversarial skills leaves only `2`
     distinct sessions (`author` and `adversarial`) and is rejected on `0.10.0+`.
  2. Reusing `adversarial`'s session ID on all non-adversarial skills leaves
     only `2` distinct sessions and is rejected on `0.10.0+`.
  3. Running mandatory reviews in sequential batches of `<= 2` concurrent
     reviewers keeps total active subagents `<= process.max_concurrent_subagents`
     (`3`) without skipping any core or domain skill.
  4. Historical commits stamped `0.1.0` through `0.9.0` stay valid under
     `review-receipt.sh verify-commit`.
