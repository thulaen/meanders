# Process and documentation

Status: Draft for owner review
Part: 17 of the Meanders specification
Related: [ADR-0015](../adr/0015-bootstrap-skills-and-hooks-before-spec-approval.md),
[handoff brief](../handoff-brief.md), [AGENTS.md](../../AGENTS.md)

## Context

Several agents build Meanders on one shared trunk: Claude Code on the build
accounts and Antigravity. The owner reviews outcomes, not every line, so the
process itself must keep quality high and keep agents from undoing each
other's work.

The brief fixes these rules:

* Every agent works directly on `main`. There are no branches and no pull
  requests.
* Every commit passes nine reviews, including documentation commits.
* Every quality gate hard-blocks at its tier.
* Writing follows the Google developer documentation style, and every
  significant decision gets an architecture decision record (ADR).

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
   report it instead of committing them.
3. Before every push, check the result of the last tier 3 run on `main`. If
   it's red, push only the fix or revert for that failure (see
   [A red main](#a-red-main)). If the last run is still in progress, wait for
   it, because it can take up to 45 minutes. The brief says no other work
   lands until `main` is green.
   This rule takes effect when tier 3 exists (part 15). Until then there is
   no run to check, and agents rely on the push hook and the owner's spot
   checks. The proposed status source is the latest check run on `main`, read
   with the `gh` CLI. This is open question 8.
4. Make small, complete commits. A commit passes tier 1 and leaves `main`
   releasable. Tier 2 runs at push. Today only the tier 1 built-in checks
   exist, and tier 2 has no commands yet (see
   [Interim state](#interim-state-of-the-process)). If a feature can't finish
   in one commit, hide it behind a feature flag (see
   [Open questions](#open-questions)).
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
a body that says why, and a `Reviews:` line (see
[Mandatory reviews](#mandatory-reviews)). The hook adds the
`Gates-Passed: commit@<version>` trailer.

### Mandatory reviews

Before every commit, an agent runs the nine reviews in `.claude/skills/`:

| Review | Skill | Token in `Reviews:` |
|---|---|---|
| Code | `code-review` | `code` |
| Performance | `performance-review` | `performance` |
| Architecture | `architecture-review` | `architecture` |
| Security | `security-review` | `security` |
| Test-driven development | `tdd-review` | `tdd` |
| Logging and observability | `observability-review` | `observability` |
| Quality assurance | `qa-review` | `qa` |
| Documentation | `documentation-review` | `docs` |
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
* The `Reviews:` line lists all nine tokens in the table's order. The
  commit-message hook rejects any other form.
* Severity: each skill reports `PASS` or `FAIL` with a count of blocking
  findings, but the skills don't define "blocking". The working definition
  until the owner decides (see [Open questions](#open-questions)): a finding
  is blocking when it states something false, contradicts the brief or an
  accepted ADR, or makes a common, plausible action fail. Other findings go
  into the commit body or a follow-up task.
* Antigravity runs the adversarial review the same way. If it can't start a
  subagent, it starts a separate fresh session that receives only the staged
  diff and the paths of the brief and ADRs, and that didn't write the change.
  Open question 7 asks the owner to confirm this.

The hook checks that the line exists. It can't check that the reviews ran.
The `Gates-Passed` trailer is also forgeable, because the hooks only look
for its presence. Tier 3 must verify it against the real gate version
(`tools/hooks/GATE_VERSION`), and the owner's spot checks are the real proof.
The commit body should say what each review found when a finding mattered.

### Coordination between agents

#### Module ownership

Each module in part 3 has one owning agent at a time. The owner of a module is
the only agent that changes its specification or code, except for small
fixes that the owning agent accepts. Ownership is recorded in
`docs/ownership.md` (one row per module: module, owner, since, last
activity, status). Changing ownership is a commit to that file.

Until part 3 fixes the module list, ownership applies to specification parts
instead. The agent that drafts a part owns it.

Ownership expires. If the owner has no commit and no board update for a
period set in settings (default 7 days), any agent may ask the project owner
to reassign it. The project owner can reassign it at any time. A small fix
that the owning agent hasn't answered within 24 hours may go ahead if it
passes all nine reviews, and the commit body says so.

#### Task board

The task board is the list of open work. Each task has an identifier, a
title, the module or part it touches, an owner (or "unclaimed"), a status
(unclaimed, claimed, in review, done) and a link to its ADR or specification
part. An agent claims a task before starting and releases it when it stops.
A claim with no activity for the ownership period expires.

Where the board lives decides how claiming works, so the exact steps wait for
the owner's answer (see [Open questions](#open-questions)). The rules above
apply either way. Any agent, including Antigravity, must be able to read and
write the board.

#### Topic and page reservations

Agents that touch live data through the MCP toolkit reserve what they work
on, so two agents never pick the same topic or page. That mechanism belongs
to part 11. This part only requires it.

#### Rebase conflicts

When `git pull --rebase` reports a conflict:

1. Read both sides. Don't choose a side without reading it.
2. If the other agent owns the file, keep their change and reapply yours on
   top. If you own it, keep yours and tell the other agent.
3. Rerun tier 1 and all nine reviews, because resolving a conflict changes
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

1. The pipeline marks `main` red and opens an automatic revert commit.
2. No agent pushes other work until `main` is green again. The only push
   allowed while `main` is red is the fix or revert for the failure, from the
   author of the failing commit or the agent the owner names. Agents learn
   that `main` is red from the last tier 3 run, which they check before every
   push once tier 3 exists.
3. Commits pushed on top of the bad commit during the tier 3 window (up to 45
   minutes) can make the automatic revert conflict. Proposal for parts 15 and
   16: the pipeline then stops
   and hands the conflict back. The author of the failing commit resolves it
   with a hand-written `revert:` commit (see
   [Trunk-based development](#trunk-based-development), rule 6) that passes
   all nine reviews. If a later commit depends on the bad one, the author
   reverts both.
4. The author of the failing commit fixes the cause and pushes a new commit
   that passes every tier. Reverts are reapplied only with the fix.
5. If the author is unavailable, the owner names another agent.

Known hole: the hooks exempt subjects that start with `Revert "`, and
`Merge ` subjects during a merge, from the `Reviews:` line and the
`Gates-Passed` trailer, and they don't check who wrote the commit. An agent
could abuse this. Agents never write such subjects (see
[Trunk-based development](#trunk-based-development)). Tier 3 must flag any
`Revert "` or merge commit that the pipeline account didn't author, and any
commit without a valid trailer. The hook fix needs the owner's approval,
because no agent edits the hook files.

### Documentation standard

All documents follow the Google developer documentation style guide:

* US English, sentence-case headings, second person and active voice, present
  tense.
* Short sentences. No marketing words. Descriptive link text, never "click
  here".
* No em dashes used as pauses. Use a comma, a period or parentheses.
* Code, commands and file names in code font. Commands the reader might run
  go in their own fenced block.

Documents live in the repository as Markdown and change in the same commit
as the behavior they describe. Specifications and documentation have no
length limit.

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

Each part starts with a status line (Draft for owner review, Approved or
Superseded), its part number and links to the ADRs it depends on. A part
follows the brief for anything marked "decided" and proposes an answer, with
reasons, for anything marked "open".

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
* An agent can propose an ADR with status "Proposed". Only the owner moves it
  to "Accepted". An ADR that an agent wrote on the owner's behalf says which
  parts the owner hasn't approved.

### Interim state of the process

The nine skills, the Claude Code hook and the Lefthook hooks exist (ADR-0015).
Some tier 1 tools aren't installed yet: Vale, markdownlint, lychee and
gitleaks. Until they are, the documentation review checks style and links by
hand, and the hook checks only obvious secret patterns. Installing them is a
task for part 15, and each tool installs on `/srv/data`.

Tier 2 has no commands yet, so the push hook checks only the gate trailer.
Tier 3 doesn't exist yet either, because no pipeline is set up, so the
backstop described in this part starts working only when part 15 delivers it.

The hooks can't stop an agent from editing the hook files, so tier 3 and the
owner's spot checks are the backstop. No agent edits `.claude/`,
`lefthook.yml` or `tools/hooks/` without the owner's approval.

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
  release. Part 15 defines them.
* **Observability.** Tier 3 reports to the owner when `main` turns red. The
  channel is part 14's problem.
* **Rollout.** This process applies from the commit that adds it. Existing
  documents follow it as they change.

## Open questions

1. **Where does the task board live?** Options: a Markdown file in the
   repository (simple, but every claim is a commit and can conflict), or
   GitHub Issues without pull requests (no merge conflicts, visible to the
   owner in the browser). Recommendation: GitHub Issues. Do you approve it?
   Check that
   Antigravity can read and write them.
2. **Feature flag ADR.** The brief says unfinished features hide behind
   feature flags and names OpenFeature. No code exists yet, so no flag is
   needed today. Recommendation: write the ADR when part 3 defines the first
   module, covering flag names (`module.feature`), an owner and a removal
   date for every flag, and a rule that a flag defaults to off. Do you accept
   this plan?
3. **Review cost.** Nine reviews per commit, including a fresh subagent, cost
   time and tokens on small documentation commits. Options: keep all nine for
   every commit (the brief's rule), or let tiny commits such as a typo fix
   use a shorter documented path. Recommendation: keep all nine, because the
   brief forbids skipping and a typo fix is also a small diff that reviews
   quickly. Do you accept keeping all nine?
4. **Notification of a red `main`.** Recommendation: a browser notification
   and an optional email, plus a banner on the dashboard health page. Part 14
   specifies the mechanism. Do you accept this?
5. **What "blocking" means.** The skills don't define it. Recommendation:
   adopt the working definition in [Mandatory reviews](#mandatory-reviews)
   and add it to each skill. Do you accept this definition?
6. **Hook fixes.** Fixing the hooks needs your approval to edit the hook
   files. Recommendation: approve these changes. Do you approve them?
   * Let only the pipeline account use the `Revert "` and merge exemptions,
     and have tier 3 verify the author.
   * Have tier 3 verify the `Gates-Passed` version against
     `tools/hooks/GATE_VERSION`.
   * Allow a short flag directly before `;`, `&` or `)` in the Claude hook,
     so `git commit -n;` and `(git push -f)` are blocked.
   * Run the nested-shell and `eval` checks after quote stripping, so a
     commit message that mentions them isn't blocked.
   * Block only `git worktree add`, not `git worktree list`.
7. **Antigravity and subagents.** Recommendation: Antigravity starts a
   separate fresh session with the staged diff for the adversarial
   review, with the paths of the brief and ADRs (see
   [Mandatory reviews](#mandatory-reviews)), and `AGENTS.md` says
   so. Can Antigravity do this, and do you accept it?
8. **Status source for `main`.** Recommendation: read the latest check run on
   `main` with the `gh` CLI, once the tier 3 pipeline exists. Do you accept
   this?
