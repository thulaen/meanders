# Process and documentation

Status: Approved by the owner on 2026-12-07 (ADR-0016, ADR-0037, ADR-0039, ADR-0085, ADR-0086, ADR-0095, ADR-0104, ADR-0105, ADR-0107, ADR-0108, ADR-0109, ADR-0110)
Part: 17 of the Meanders specification
Related: [ADR-0019](../adr/0019-license-and-site-privacy.md),
[ADR-0029](../adr/0029-owner-approval-of-the-specification.md),
[ADR-0039](../adr/0039-path-aware-review-hook-enforcement.md),
[ADR-0040](../adr/0040-ganitevolve-mandatory-coding-workflow.md),
[ADR-0085](../adr/0085-review-receipts-and-ci-backstop.md),
[ADR-0086](../adr/0086-mandatory-ganitevolve-all-coding-tasks.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0095](../adr/0095-maintainability-core-review-and-multi-language-mutation-gates.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[ADR-0108](../adr/0108-three-subagent-floor-and-concurrency-cap.md),
[ADR-0109](../adr/0109-runtime-errors-checklist-and-two-subagent-cap.md),
[ADR-0110](../adr/0110-fixture-hygiene-checklist-in-tdd-review.md),
[ADR-0016](../adr/0016-part-17-process-decisions.md),
[ADR-0015](../adr/0015-bootstrap-skills-and-hooks-before-spec-approval.md),
[handoff brief](../handoff-brief.md), [AGENTS.md](../../AGENTS.md)

## Context

Several agents build Meanders on one shared trunk: Claude Code on the build
accounts and Antigravity. The owner reviews outcomes, not every line, so the
process itself must keep quality high and keep agents from undoing each
other's work.

The brief fixes these rules:

* Every agent works directly on `main`. There are no branches and no pull
  requests.
* Every commit passes all mandatory core reviews (ten core in `0.7.0`–`0.9.0`
  per ADR-0095; eleven core adding `jit-tests` in `GATE_VERSION` `0.10.0` per
  ADR-0104) plus path-required domain reviews, including documentation commits
  (ADR-0039, ADR-0095, ADR-0104).
* Every quality gate hard-blocks at its tier.
* Writing follows the Google developer documentation style, every
  significant decision gets an architecture decision record (ADR), and every
  constraint or setting cites its single owner in [part 27](27-configuration-registry.md)
  (ADR-0074) rather than restating values.

This part turns those rules into procedures that an agent can follow without
guessing. It covers gap 56 (coordination between build agents on a shared
trunk) and the documentation standard. It doesn't define the gate tiers
themselves. Part 15 does.

## Goals and non-goals

### Goals

* Any agent can start work, commit and push without asking anyone, as long as
  the change is small, complete and reviewed.
* A broken `main` is rare, detected within the tier 3 target (45 minutes,
  see the brief) and repaired by one named procedure. Once tier 3 exists,
  agents check the status of the last tier 3 run before they push.
* Two agents never do the same work or edit the same module at once.
* Every decision an agent made on the owner's behalf can be traced to an ADR
  or a commit.
* A new agent can learn the whole process from `AGENTS.md` and this part.

### Non-goals

* Defining the quality gates and their tiers (part 15).
* Defining the release pipeline (part 16).
* Replacing human judgment on decisions that belong to the owner.

## Design

### Trunk-based development

1. Give each agent its own clone of the repository, with its own index, and
   run `lefthook install` in it (the binary path is in
   [AGENTS.md](../../AGENTS.md)). Two agents never share one working tree,
   because staged changes, reviews and commits would mix. Don't create
   branches, worktrees or pull requests.
2. Run `git pull --rebase` before you start work and before every push. If
   the tree is dirty or holds staged changes you didn't make, stop and
   report it instead of committing them. Once
   `tools/hooks/auto-sync-github.sh` lands under `Owner-Approval: ADR-0104`,
   `lefthook.yml` `post-commit` and `--release <tag>` stop idle Gradle daemons
   and fast-forward sync `main` plus `--follow-tags` (never `--force` and never
   `--no-verify`), skipping safely when `MEANDERS_AUTO_SYNC=0`, in CI
   (`MEANDERS_CI=1` or `GITHUB_ACTIONS=true`), during active
   `rebase`/`merge`/`cherry-pick`, or on non-`main`/subagent worktree branches,
   and failing loudly if remote `origin/main` has diverged.
3. Before every push, check the result of the last tier 3 run on `main`. If
   it's red, push only the fix or revert for that failure (see
   [A red main](#a-red-main)). If the last run is still in progress, wait for
   it, because it can take up to 45 minutes. The brief says no other work
   lands until `main` is green.
   This rule takes effect when tier 3 exists (part 15). Until then there is
   no run to check, and agents rely on the push hook and the owner's spot
   checks. The status source is the latest check run on `main`, read with the
   `gh` CLI (ADR-0016).
4. Make small, complete commits. A commit passes tier 1 and leaves `main`
   releasable. Tier 2 runs at push. Today only the tier 1 built-in checks
   exist, and tier 2 has no commands yet (see
   [Interim state](#interim-state-of-the-process)). If a feature can't finish
   in one commit, hide it behind a feature flag. The flag rules (names, owner,
   removal date, default off) get an ADR when part 3 defines the first module.
5. Never force-push. Never rewrite pushed history. Amending your own
   unpushed commit is allowed.
6. Never merge. Never write a commit subject that starts with `Revert "` or
   `Merge `. Only the pipeline account does that. To undo a commit by hand,
   write a normal `revert:` subject (for example `revert: undo the failing
   change`) with the full `Reviews:` line, so it passes the same checks as
   any other commit. Don't keep the subject that `git revert` generates.
7. Never bypass a hook. The mechanisms differ by agent:
   * Lefthook runs the commit, message and push checks in every clone, but
     git skips them when `--no-verify` is used, and Lefthook skips with only
     a warning if its binary can't be found.
   * The Claude Code hook (`.claude/hooks/block-unsafe-git.sh`) blocks
     `--no-verify` and the other commands listed in `AGENTS.md`. It applies
     only to Claude Code.
   * Antigravity has no blocking hook. It relies on the rules in
     `AGENTS.md` and on tier 3.

A commit message has a conventional-commit subject of 72 characters or fewer,
a body that says why, a `Reviews:` line and a `Domain-Reviews:` line, and a
`GanitEvolve:` line when it stages code (see
[Mandatory reviews](#mandatory-reviews)). The hook adds the
`Gates-Passed: commit@<version>` trailer.

### Maintenance reminders

When the application is running, and whenever maintenance or quality assurance is
overdue, agents tell the owner in chat what is due and what failed (part 23).

### Mandatory reviews

Before every commit (code and documentation), an agent runs all mandatory
core reviews in `.claude/skills/` (ten core reviews in `0.7.0`–`0.9.0` per
ADR-0095; eleven core reviews adding `jit-tests-review` in `GATE_VERSION`
`0.10.0` per ADR-0104):

| Review | Skill | Token in `Reviews:` |
|---|---|---|
| Code (includes explicit runtime errors and crash paths checklist; ADR-0109) | `code-review` | `code` |
| Performance | `performance-review` | `performance` |
| Architecture | `architecture-review` | `architecture` |
| Security | `security-review` | `security` |
| Test-driven development (includes explicit test fixtures checklist; ADR-0110) | `tdd-review` | `tdd` |
| Logging and observability | `observability-review` | `observability` |
| Quality assurance (includes explicit runtime errors and crash paths checklist; ADR-0109) | `qa-review` | `qa` |
| Documentation | `documentation-review` | `docs` |
| Maintainability (14 clean-code principles + readability, scalability, rollback; ADR-0095) | `maintainability-review` | `maintainability` |
| Just-in-time tests (`GATE_VERSION` `0.10.0+`, ADR-0104) | `jit-tests-review` | `jit-tests` |
| Adversarial | `adversarial-review` | `adversarial` |

Rules:

* Each review reads the whole staged diff and reports `PASS` or `FAIL`. A
  review that didn't read the whole diff must not report `PASS`.
* The adversarial review runs in the `adversarial-reviewer` subagent, which
  didn't write the change and hasn't seen its rationale.
* A `FAIL` blocks the commit. The author fixes the finding and stages the
  fix. Any change to the staged diff after a review invalidates that review,
  so every review reruns. The adversarial review always reruns with a fresh
  subagent. The same applies after an amend.
* The `Reviews:` line lists all mandatory core tokens in the table's order
  (`code,performance,architecture,security,tdd,observability,qa,docs,maintainability,adversarial`
  for `0.7.0`–`0.9.0`, and
  `code,performance,architecture,security,tdd,observability,qa,docs,maintainability,jit-tests,adversarial`
  from `GATE_VERSION` `0.10.0` onward per ADR-0104; see
  [Interim state of the process](#interim-state-of-the-process)). The
  commit-message hook rejects any other form (commits stamped `commit@0.6.0`
  or earlier remain verified against the 9-token set, and commits stamped
  `commit@0.7.0`–`commit@0.9.0` remain verified against the 10-token set during
  `verify-commit`, ADR-0095, ADR-0104).
* Severity: each skill reports `PASS` or `FAIL` with a count of blocking
  findings. A finding is blocking when it states something false, contradicts
  the brief or an accepted ADR, or makes a common, plausible action fail
  (ADR-0016). Each skill carries this definition. Other findings go into the
  commit body or a follow-up task.
* Both `code-review` and `qa-review` include an explicit **runtime errors and
  crash paths** checklist item (`ADR-0109`) verifying unhandled exceptions or
  uncaught runtime crashes, null or missing-field dereferences, division by
  zero, arithmetic overflow or bad type conversions, resource leaks (unclosed
  files, connections, locks, or temp files without cleanup traps or
  `try-with-resources`), missing timeouts or cancellation, and fail-closed error
  handling on every commit.
* `tdd-review` includes an explicit **test fixtures** checklist item
  (`ADR-0110`) verifying that fixtures are hermetic (self-contained, independent
  of host repository state, live `.git`, or outside files, with temporary
  fixtures under `/srv/data` or allowed CI temp roots per `ADR-0106` and cleanup
  on exit), realistic and schema-aligned (matching real schemas and contracts
  rather than stale or drifting fake payloads, never mocking PostgreSQL, Flyway,
  or OpenSearch per `ADR-0069`), deterministic (injected fixed clocks and
  explicit seeds, never wall-clock `now()` or unseeded randomness), and redacted
  (zero owner site names, identifying details, or real secrets per `ADR-0019`).
* Every agent, including Antigravity, runs the adversarial review with its
  own subagent, which didn't write the change and receives the staged diff
  and the paths of the brief and ADRs. The review doesn't use a separate
  provider or session (ADR-0016).

#### Domain reviews, review receipts, and GanitEvolve (ADR-0037 to ADR-0040, ADR-0085, ADR-0086, ADR-0095)

Beyond the mandatory core reviews, `.claude/skills/` holds 19 domain review
skills (29 review skills / 30 skill directories in `0.7.0`–`0.9.0`, expanding
to 30 review skills / 31 skill directories including `jit-tests-review` and
`ganitevolve` in `GATE_VERSION` `0.10.0` under ADR-0104). Agents run every
applicable skill on their own, without waiting for the owner to ask.

* **`Domain-Reviews:` line.** Every commit carries a
  `Domain-Reviews: <names>` line. The commit-message hook requires
  `privacy-redaction` and `aegis-lessons` on every commit, and adds the
  other domain reviews that the staged paths call for (ADR-0039, ADR-0085,
  ADR-0088 including `pipeline/* -> container-deploy`). Extra names are
  accepted.
* **Diff-bound review receipt (ADR-0085).** Before committing, the agent runs
  `tools/hooks/review-receipt.sh init --author-session <id>` and
  `review-receipt.sh record --skill <name> --verdict PASS --session <id>` for
  every required core and domain skill (with a distinct session ID for
  `adversarial`). On commit, `check-commit-msg.sh` validates the staged receipt
  and appends `Review-Receipt:` and `Review-Skills:` trailers alongside
  `Gates-Passed:`. When amending an unpushed commit, set `MEANDERS_AMEND=1`.
  `check-push.sh` and Tier 3 run `review-receipt.sh verify-commit` on every
  outgoing commit.
* **`GanitEvolve:` line (zero skip, ADR-0086).** Every commit that stages
  `*.java`, `*.ts`, `*.tsx`, `*.php`, or `tools/hooks/**/*.sh` (excluding
  `tools/hooks/tests/*`) carries `GanitEvolve: <run-id>` backed by
  `${MEANDERS_EVIDENCE_DIR:-{DATA_ROOT}/ganitevolve}/<run-id>/evidence.json`
  (part 24, readiness rule R13): Mode A (`standard`) for non-algorithmic code
  or Mode B (`ultra`) for algorithmic/performance-sensitive code.
  `GanitEvolve: skipped (plumbing)` is permanently retired and rejected.
  Documentation-only commits need no `GanitEvolve:` line.

The push hook checks `Gates-Passed:` against `tools/hooks/GATE_VERSION` and
verifies `Review-Receipt:` and `Review-Skills:`. Tier 3 and the owner's spot
checks remain the final server-side backstop (ADR-0085).
The commit body should say what each review found when a finding mattered.

### Coordination between agents

#### Mandatory minimum subagents per task and concurrency cap (`ADR-0104`, `ADR-0105`, `ADR-0108`, `ADR-0109`)

Every agent across Gemini (`AGENTS.md`), Claude Code (`CLAUDE.md`), and Codex
(`CODEX.md`) MUST orchestrate at least **2 distinct subagents per task**
(`process.min_subagents_per_task`, default `2`, range `2 to 10`) with
non-overlapping roles (for example: `1. Author / Implementation Worker` +
`2. Independent Review & Adversarial Reviewer` whose session ID differs from
`author_session`, plus optional sequential specialist or helper workers on
larger sprints), and MUST enforce the hard concurrency cap of **at most 2
running subagents at a time in total** (`process.max_concurrent_subagents`,
default `2`, range `1 to 2`), counting the active orchestrator/worker plus any
active nested, worker, or review subagent. While an orchestrator or worker is
active, it runs at most `1` active reviewer or helper subagent at a time (`1`
active orchestrator/worker + `<= 1` active reviewer/helper `<= 2`), running any
additional reviewers sequentially one at a time so zero mandatory core or
domain reviews are ever skipped. Agents also run the mandatory **Reviews &
Subagent Watchdog** using universal `<= 5m` liveness polling
(`process.reviews_watchdog_seconds`, default `300` seconds, range `60` to
`300`, and `process.subagent_watchdog_seconds`, default `300` seconds, range
`60` to `300`). Every orchestrator actively polls all active review subagents
(both mandatory core review subagents and domain review subagents) and worker
subagents every `<= 5m` to check whether they finished or are still making live
progress, re-arming cleanly if healthy and nudging via `send_message` or
respawning only if stuck, stalled, or errored so no review or subagent ever
hangs. Mandatory core reviews and domain reviews are **never skipped** (not
even on a model quota stop; wait or switch models instead). The global
test-execution SLA (`gates.block.target_seconds` and
`gates.block.hard_cap_seconds`, part 15) applies **only** to test execution
(including heavy tests), never to mandatory core reviews, domain reviews,
coding, or documentation. Two subagents must never edit the same file
concurrently. From `GATE_VERSION` `0.10.0` onward (hook floor updated under
`Owner-Approval: ADR-0109` per R11, superseding `ADR-0108`'s 3-session floor
and `ADR-0105`'s 5-session floor), `tools/hooks/review-receipt.sh`
hard-enforces the `>= 2` subagent floor by requiring at least `2` distinct
session IDs across `author_session` and recorded path-required `skill=` lines
(while preserving independent `adversarial` session != `author_session`).

#### Module ownership

Each module in part 25 (all 24 modules plus `kernel`, and the 8 canonical
top-level directories; ADR-0088) has one owning agent at a time. The owner of
a module is the only agent that changes its specification or code, except for
small fixes that the owning agent accepts. Ownership is recorded in
`docs/ownership.md` (one row per module or top-level area: module, owner,
since, last activity, status). Changing ownership is a commit to that file.

Ownership expires. If the owner has no commit and no board update for a
period set in the setting `process.ownership_expiry_days` (default 7 days), any agent may ask the project owner
to reassign it. The project owner can reassign it at any time. A small fix
that the owning agent hasn't answered within 24 hours may go ahead if it
passes all mandatory core reviews (`10` in `0.7.0`–`0.9.0`; `11` adding
`jit-tests` in `0.10.0+`, ADR-0104) and required domain reviews, and the
commit body says so.

#### Task board

The task board is the list of open work. Each task has an identifier, a
title, the module or part it touches, an owner (or "unclaimed"), a status
(unclaimed, claimed, in review, done) and a link to its ADR or specification
part. An agent claims a task before starting and releases it when it stops.
A claim with no activity for the ownership period expires.

The board is GitHub Issues without pull requests (ADR-0016). A task is an
Issue, an agent claims it by assigning it to its account and releases it by
unassigning it, and the ownership period applies to claims. Agents use the
`gh` CLI. Any agent, including Antigravity, must be able to read and write
Issues.

#### Topic and page reservations

Agents that touch live data through the MCP toolkit reserve what they work
on, so two agents never pick the same topic or page. That mechanism belongs
to part 11. This part only requires it.

#### Rebase conflicts

When `git pull --rebase` reports a conflict:

1. Read both sides. Don't choose a side without reading it.
2. If the other agent owns the file, keep their change and reapply yours on
   top. If you own it, keep yours and tell the other agent.
3. Rerun tier 1 and all mandatory core reviews (`10` in `0.7.0`–`0.9.0`; `11`
   adding `jit-tests` in `0.10.0+`, ADR-0104) and required domain reviews,
   because resolving a conflict changes
   the diff. A rebase with no conflicts doesn't change your change, so it
   needs no new reviews, unless upstream changed a file that your diff
   references. Any edit after the rebase, such as renumbering an
   ADR or fixing a link, invalidates the reviews.
4. If the conflict is in an ADR or a specification part you don't own, stop
   and leave a note on the task board for the owner of that file.

Never resolve a conflict by deleting the other agent's text.

#### A red `main`

Tier 3 runs after every push (part 15). If a commit reaches `main` without
its trailer or fails tier 3:

1. The pipeline marks `main` red and opens an automatic revert commit. The
   Tier 3 pipeline's own service identity (ADR-0033, part 15) is the only pusher
   of that automatic revert, and no agent pushes it. The agent `revert:` path
   in step 3 and in Trunk-based development, rule 6, is separate and stays as it
   is.
2. No agent pushes other work until `main` is green again. The only push
   allowed while `main` is red is the fix or revert for the failure, from the
   author of the failing commit or the agent the owner names. Agents learn
   that `main` is red from the last tier 3 run, which they check before every
   push once tier 3 exists.
3. Commits pushed on top of the bad commit during the tier 3 window (up to 45
   minutes) can make the automatic revert conflict. The pipeline then stops
   and hands the conflict back. This rule is binding, and part 15 carries it
   as part of the tier 3 behavior. The author of the failing commit resolves it
   with a hand-written `revert:` commit (see
   [Trunk-based development](#trunk-based-development), rule 6) that passes
   all mandatory core reviews (`10` in `0.7.0`–`0.9.0`; `11` adding
   `jit-tests` in `0.10.0+`, ADR-0104) and required domain reviews. If a later
   commit depends on the bad one, the author
   reverts both.
4. The author of the failing commit fixes the cause and pushes a new commit
   that passes every tier. Reverts are reapplied only with the fix.
5. If the author is unavailable, the owner names another agent.

The hooks exempt subjects that start with `Revert "`, and `Merge ` subjects
during a merge, from the `Reviews:` line and the `Gates-Passed` trailer, but
only when the commit author's email is listed in
`tools/hooks/PIPELINE_AUTHORS`. The list is empty until the pipeline exists,
so no agent can use the exemption. Agents never write such subjects (see
[Trunk-based development](#trunk-based-development)). A commit author can
still be set by hand, so tier 3 must also flag any `Revert "` or merge commit
that the pipeline account didn't author, and any commit without a valid
trailer.

### Documentation standard

All documents follow the Google developer documentation style guide:

* US English, sentence-case headings, second person and active voice, present
  tense.
* Short sentences. No marketing words. Descriptive link text, never "click
  here."
* No em dashes used as pauses. Use a comma, a period or parentheses.
* Code, commands and file names in code font. Commands the reader might run
  go in their own fenced block.

Documents live in the repository as Markdown and change in the same commit
as the behavior they describe. Specifications and documentation have no
length limit.

Documents, commits and issues never name or identify the owner's sites
(domains, subdomains, other owned sites, hosting providers, audience
countries and languages, and the forum's topic list). Use placeholders such
as `{SITE_DOMAIN}`. The real values live in encrypted settings outside the
repository (ADR-0019).

#### Specification parts

Each part in `docs/spec/` is a design document with these sections, in order:

1. Context.
2. Goals and non-goals.
3. Design.
4. Alternatives considered.
5. Cross-cutting concerns: security, privacy, testing, observability and
   rollout.
6. Open questions, when the part has any. The brief requires a proposed
   answer and a question for the owner for every open point.

Part numbers come from the outline in [the specification index](README.md).

Each part starts with a status line (Draft for owner review, Amended, pending owner review, Approved or
Superseded), its part number and links to the ADRs it depends on. A part
follows the brief for anything marked "decided" and proposes an answer, with
reasons, for anything marked "open."

Every module specification states its purpose, public contract, data it owns,
events it publishes and consumes, settings, MCP tools and tests. A change to
behavior starts with a change to the specification.

#### Architecture decision records

An ADR is required for every significant decision. A decision is significant
when reversing it later would cost more than a day of work, or when another
agent could reasonably choose differently.

* Copy `docs/adr/0000-template.md` and use the next number. Run
  `git pull --rebase` right before you pick it, and check that no other
  agent claimed the number on the board. Until the board exists, take the
  highest number in `docs/adr/` plus one, and run `git pull --rebase` again
  just before you commit. Two files with one number must be
  renumbered by the later author. If the duplicate is already pushed, the
  later author pushes a new commit that renames the file and fixes the links
  and the index. The index in `docs/adr/README.md` is a
  shared file, so keep your edit to one row.
* Fill in all sections: context, decision, alternatives considered and
  consequences.
* An accepted ADR keeps its content. A new ADR supersedes it, and the only
  change to the old one is its status line, which names the new ADR. The
  index in `docs/adr/README.md` records the link.
* An agent can propose an ADR with status "Proposed." Only the owner moves it
  to "Accepted." An ADR that an agent wrote on the owner's behalf says which
  parts the owner hasn't approved.

### Specification readiness and failed gates (ADR-0031, ADR-0032)

* **No code without a complete specification.** Code is written or edited only
  when its requirements have a specification section, documentation, test cases
  and edge cases, and the part has zero open questions, conflicts, duplications
  and overlaps (part 23). There are no exceptions, and hook files and skills are
  included.
* **Failed gates are work.** At the start of every session and before every
  push, an agent checks Aegis for failed quality gates and open P0 and P1 issues
  in the area it touches, and fixes them before new work. A gate that fails is
  never ignored, retried until green without a fix, or bypassed.
* **Lessons first.** Agents read the lessons for the area before they work and
  record lessons after (part 23).
* **Waivers.** After at most three fix attempts, an agent may state that 100
  percent is not realistically reachable and ask the owner for a waiver.

### Interim state of the process

Today's `0.9.0` bootstrap holds 29 review skills (ten core including
`maintainability-review`, and 19 domain) plus `ganitevolve` (30 skill
directories total), the Claude Code hook, the Lefthook hooks, 70-family
`FAM_RE`, `tools/hooks/tests/mutate-hooks.sh`, and `check-heavy-gate.sh`
(ADR-0015, ADR-0085, ADR-0086, ADR-0095, ADR-0097, ADR-0098, ADR-0100). Under
`ADR-0104`, the immediate `Owner-Approval: ADR-0104` implementation rollout
upgrades the bootstrap to `GATE_VERSION` `0.10.0` by adding
`.claude/skills/jit-tests-review/SKILL.md` (eleventh core skill, 31 skill
directories total), `tools/hooks/check-infer-racerd.sh`, and
`tools/hooks/auto-sync-github.sh`. Historical commits stamped `commit@0.6.0`
or earlier remain verified against the 9-token core set, and commits stamped
`commit@0.7.0`–`commit@0.9.0` remain verified against the 10-token core set
during `verify-commit` (`ADR-0095`, `ADR-0104`).
Some tier 1 tools aren't installed yet: Vale, markdownlint, lychee and
gitleaks. Until they are, the documentation review checks style and links by
hand, and the hook checks only obvious secret patterns. Installing them is a
task for part 15 (Stage B0.5), and each tool installs on `/srv/data`.

Tier 2 application suites have no project code yet, while `tools/hooks/check-push.sh`
already enforces `Gates-Passed`, `review-receipt.sh verify-commit`,
`check-readiness.sh --commit`, and `check-readiness.sh --all` on every push.
Tier 3 doesn't exist yet either, because no pipeline is set up, so the
backstop described in this part starts working only when part 15 (Stage B0.5)
delivers it.

The hooks can't stop an agent from editing the hook files, so tier 3 and the
owner's spot checks are the backstop. No agent edits `.claude/`,
`lefthook.yml` or `tools/hooks/` without the owner's approval. The owner
approved five hook fixes in ADR-0016, a second set in ADR-0020, the
`Domain-Reviews:` check in ADR-0039, the `GanitEvolve:` check in ADR-0040,
diff-bound review receipts in ADR-0085, zero-skip `GanitEvolve` and R13/R14 in
ADR-0086 (`0.6.0`), the tenth core review (`maintainability`), 70-family
`FAM_RE`, and `mutate-hooks.sh` in ADR-0095 (`0.7.0`), `0.8.0` hardening in
ADR-0097/ADR-0098, `check-heavy-gate.sh` (`0.9.0`) in ADR-0100, and the eleventh
core review (`jit-tests`), `check-infer-racerd.sh`, and `auto-sync-github.sh`
(`0.10.0`) in ADR-0104, and multi-agent parity (`AGENTS.md`, `CLAUDE.md`,
`CODEX.md`) plus updating `tools/hooks/review-receipt.sh` to enforce at least `5`
distinct session IDs on `0.10.0+` receipts in ADR-0105 (updated to `>= 3`
distinct session IDs with a max-3 cap in ADR-0108, and updated in ADR-0109 to
`>= 2` distinct session IDs, a hard max-2 concurrent subagent cap, and explicit
runtime errors and crash paths checks in `code-review` and `qa-review`, landing
under `Owner-Approval: ADR-0109` per R11, and adding the explicit test fixtures
checklist in `tdd-review` in ADR-0110, landing under `Owner-Approval: ADR-0110`
per R11). Each approval covers its one change only.

## Alternatives considered

* **Short-lived branches with pull requests.** Common in industry, but the
  brief chose trunk-based development (ground rule 9) and forbids branches
  and pull requests.
* **A shared lock file for ownership.** A file that agents lock during work
  stays locked when an agent stops mid-task. An ownership table with an
  expiry period releases abandoned work.
* **Server-side enforcement only.** GitHub can't run pre-receive hooks, so
  local hooks give early feedback and tier 3 gives the final check. Using
  only one of them loses speed or safety.

## Cross-cutting concerns

* **Security.** Hooks block secret patterns in the staged diff and the
  review checks logs, docs and tests for leaks. Reviews never read or post
  tokens.
* **Privacy.** Commit bodies and ADRs never include the owner's email, private
  details or live ledger data.
* **Testing.** Hook scripts need tests before they become part of the
  release. Tests of the blocking hook already exist in `tools/hooks/tests/`
  (part 20 lists them). Tests for the other hook scripts are required before
  release, and part 15 places them in the tiers.
* **Observability.** Tier 3 reports to the owner when `main` turns red. The
  channel is part 14's problem.
* **Rollout.** This process applies from the commit that adds it. Existing
  documents follow it as they change.

## Open questions

Open questions: none. Resolved by ADR-0029.

The owner answered the eight process questions in ADR-0016, and ADR-0029
accepted every remaining recommendation. The two items that were left for
later parts are decided and specified elsewhere:

* **Feature flags.** Flags are named `module.feature`, have an owner and a
  removal date, and default to off. Part 3 specifies them (gap 69, ADR-0028).
* **Red `main` notification.** The owner chose a browser notification, an
  optional email and a dashboard banner. Part 14 specifies them (red trunk
  notice).

The other decisions are:

| Question | Decision |
|---|---|
| Task board | GitHub Issues without pull requests. |
| Review cost | All mandatory core reviews on every commit (ten core in `0.7.0`–`0.9.0` per ADR-0095; eleven core adding `jit-tests` in `GATE_VERSION` `0.10.0` per ADR-0104; historical `0.6.0` commits keep 9-skill compatibility), plus the domain reviews that the staged paths require (ADR-0039). |
| Meaning of "blocking" | The definition in [Mandatory reviews](#mandatory-reviews), added to each skill. |
| Hook fixes | Approved and applied (`0.2.0` in ADR-0016 through `0.9.0` in ADR-0100; `0.10.0` approved in ADR-0104; `review-receipt.sh` session-ID floor approved in ADR-0105, updated to `>= 3` in ADR-0108, and updated to `>= 2` alongside the runtime errors and crash paths checklist in `code-review`/`qa-review` in ADR-0109; explicit test fixtures checklist in `tdd-review` approved in ADR-0110). |
| Adversarial review | A subagent of the working agent, for every agent. |
| Status source for `main` | The latest check run, read with the `gh` CLI. |
