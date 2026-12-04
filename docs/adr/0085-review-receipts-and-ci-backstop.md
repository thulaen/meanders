# ADR-0085: Review receipts bound to the staged patch, with a CI backstop

Status: Accepted (amended in part by ADR-0095 and ADR-0100: tenth core review maintainability, version-aware verify-commit, and GATE_VERSION 0.9.0 heavy-run blocking)
Date: 2026-12-03
Decided by: Owner on 2026-12-03 (accepted ADR-0085 and approved hook edits).
Drafted by the build agent.

## Context

ADR-0039 makes `tools/hooks/check-commit-msg.sh` require the text lines
`Reviews:` and `Domain-Reviews:`. The hook checks only that the words are
present. Nothing proves a review ran, so a commit can claim a review that was
never run. The owner wants the nine core reviews and every applicable domain
review to be impossible to skip.

## Decision

This ADR amends ADR-0039 in part. The path-to-skill matrix of ADR-0039 stays
as accepted, except for the unmatched-code-file rule in item 2, and the `Reviews:` and `Domain-Reviews:` lines stay and
must match the receipt. ADR-0039's "to revisit" item (the same matrix in tier 3
CI, Dagger, ADR-0033, run on GitHub Actions) is done here. Part 23 owns the
readiness and hook specification (rules R1 to R12, REQ-23-063 onward), so the
amendment text goes there and no other part changes. This ADR changes no hook,
skill or script, and it is not implementable until that part 23 amendment
exists with requirement rows, test cases and edge cases (ADR-0031).

1. **Receipt.** A review run writes one receipt per staged change into a
   directory on `/srv/data` outside the working tree. The receipt is keyed by
   the patch id of the zero-context full-index staged diff
   (`git diff --cached -U0 --full-index | git patch-id --stable`), where
   `--full-index` keeps binary `index` lines invariant to `core.abbrev`
   differences between local and CI clones. When the diff includes non-text
   entries (binary files, mode-only changes, empty new files, pure renames),
   the key appends `-` and the first 12 hex of the sha256 of the sorted lines
   `<status> <new mode> <new blob> <path>` from `git diff --raw --no-abbrev`
   for those entries only, so the key is deterministic across Git versions and
   never empty. Zero context means a
   clean rebase onto upstream edits near the changed lines keeps the id.
   `git patch-id` ignores whitespace, so a whitespace-only edit after review
   keeps the receipt. That is accepted. The receipt lists each required skill,
   the hash of its `SKILL.md`, the verdict line (`REVIEW <name>: PASS` or
   `FAIL (<n> blocking)`) and an opaque session id per skill. It follows a fixed
   allowlist schema and holds no secrets, owner details or Aegis data
   (ADR-0019, ADR-0030).
2. **Required set.** The nine core skills, `privacy-redaction` and
   `aegis-lessons` are always required. The ADR-0039 path matrix adds
   the domain skills, including `spec-compliance` for hook, skill and
   `lefthook.yml` paths. A `*.java`, `*.ts`, `*.tsx` or `*.php` file that adds no domain skill
   through the matrix (for example a `*.ts` file outside `src/`, `backend/` and
   `frontend/`) also requires `spec-compliance` and `api-contract`. This is a
   deliberate amendment of the ADR-0039 matrix, chosen by the owner on
   2026-12-03. The agent never decides that a required domain review is not applicable.
   `ganitevolve` stays outside the required set and keeps its own rule
   (ADR-0040).
3. **Commit gate.** `check-commit-msg.sh` rejects a commit unless a receipt
   exists for the patch id of the staged diff, every required skill is `PASS`,
   each recorded `SKILL.md` hash equals the current file, and the `adversarial`
   session id differs from the author's. The hook adds two trailers to the
   message: `Review-Receipt: <patch-id>` and
   `Review-Skills: <skill>:<first 12 hex of SKILL.md sha256>,...`. The hook
   runs after every pre-commit hook has finished re-staging files, so the
   checked diff is the committed diff. The diff is taken against the parent the
   new commit will have: `HEAD` for a normal commit, the empty tree for a root
   commit, and `HEAD^` (or the empty tree when amending a root commit that has
   no `HEAD^`) when amending. Because Git's `commit-msg` hook receives no native
   `--amend` signal (and `prepare-commit-msg` cannot distinguish `--amend` from
   `-C HEAD`), an amend must set `MEANDERS_AMEND=1` (for example via the review
   runner's amend mode); without it, the hook diffs against `HEAD` and fails
   closed rather than guessing. `commit -a` and `--only` are judged on the
   index the hook sees. The hook first removes any existing `Review-Receipt`
   and `Review-Skills` lines from the message and writes the two new ones in
   the same trailer paragraph as `Gates-Passed`, so a stale or hand-typed
   trailer is overwritten, never trusted, and no duplicates remain.
4. **Rebase.** The trailers live in the commit message, so rebase and amend
   carry them without any extra ref. A rebase that keeps the zero-context
   diff keeps the receipt valid, which keeps `git pull --rebase` (AGENTS.md
   rule 2) working. A rebase that changes the changed lines, for example a
   conflict resolution, changes the patch id and needs a new review.
5. **Push gate.** `check-push.sh` rejects any outgoing commit whose
   `Review-Receipt` trailer is missing or differs from the zero-context
   full-index patch key of that commit (its diff against its first parent, or
   the empty tree for a root commit), or whose `Review-Skills` list is missing
   a skill required by that commit's paths. Revert and Merge commits written by
   a pipeline author keep the exemption of ADR-0039 at commit, push and CI.
6. **CI backstop (tier 3).** After every push to `main`, the Dagger pipeline
   (ADR-0033) reads each new commit's trailers and checks that the patch id
   matches, that `Review-Skills` covers every skill recomputed from the
   commit's paths, and that every skill name is present. The hash is checked only at commit
   time, where it records which skill version ran, so an upstream edit to a
   `SKILL.md` never fails a rebased commit in CI. A failure opens a P0 issue (ADR-0032) and is logged and counted by
   the pipeline. Pushed history is never rewritten to repair it.
7. **No local signing now.** The push gate and CI compare the trailers only with
   the patch id and the required skill names for the commit's paths. All of
   these can be computed without running a review, so an agent acting in bad
   faith can hand-type a consistent trailer set and pass both. Hooks block
   `--no-verify` for agents (AGENTS.md rule 3), but that is a rule, not a proof.
   CI detects honest omission and inconsistent trailers, and it cannot see the
   real verdicts. The residual risk is stated, and signing is a later decision.

## Alternatives considered

* Keep text trailers only: rejected, it proves nothing.
* Bind the receipt to the tree hash: rejected, every rebase would force a
  full re-review.
* Publish the receipt as a git note: rejected, notes follow a commit SHA, are
  orphaned by rebase and amend, are not pushed by plain `git push`, and can
  diverge between clones. Trailers travel with the commit.
* Run all 19 domain skills on every commit: rejected, the owner chose path
  triggers, because most would be not applicable and would invite
  rubber-stamping.
* No extra domain reviews for unmatched code files: rejected, a `*.ts` file
  outside the ADR-0039 source paths would get no domain review at all.
* Sign receipts locally with a key the agent cannot read: deferred by the
  owner.

## Test cases (derived)

1. Receipt present for the staged patch with every required skill `PASS`:
   commit accepted and both trailers added.
2. No receipt: commit rejected, naming the missing skills.
3. Changed line edited after review: patch id differs, commit rejected.
4. A required skill has verdict `FAIL`: commit rejected.
5. Recorded `SKILL.md` hash differs from the current file: commit rejected.
6. `adversarial` run by the author's session: commit rejected.
7. `Review-Receipt` trailer differs from the commit's patch id: push rejected.
8. A docs-only commit touching `docs/methods/*` requires `privacy-redaction`,
   `aegis-lessons`, `clean-room-ip` and `policy-guardrail`, and is rejected if
   any is absent.
9. A `*.java` file requires the three ADR-0039 Java skills and the always
   required set.
10. CI: a commit whose `Review-Skills` lists fewer skills than the recompute
    from its paths opens a P0 issue.
11. A rebased commit whose upstream base changed a `SKILL.md` keeps its trailers
    and passes push and CI, because CI checks skill names only.
12. A conflict-free `git pull --rebase` onto upstream edits near the changed
    lines keeps the receipt valid and the push passes.
13. `MEANDERS_AMEND=1 git commit --amend` that changes only the message keeps
    the patch key against `HEAD^` (or the empty tree for a root commit) and
    the receipt; amending without `MEANDERS_AMEND=1` fails closed.
14. The `Reviews:` and `Domain-Reviews:` lines disagree with the receipt:
    commit rejected.
15. `MEANDERS_AMEND=1 git commit --amend` that changes the diff: the patch key
    is taken against `HEAD^` (or the empty tree for a root commit), the old
    trailers are replaced, and push and CI agree with it.
16. A message that already carries stale or duplicate `Review-Receipt` or
    `Review-Skills` lines ends with exactly one correct pair.
17. A hand-typed `Review-Receipt` with no receipt file: commit rejected.
18. A `*.ts` file outside `src/`, `backend/` and `frontend/` requires
    `spec-compliance` and `api-contract`.
19. A commit that only adds a binary file, an empty file or a mode change is
    accepted with a non-empty key and a receipt.
20. A non-pipeline merge commit with a receipt over its first-parent diff is
    accepted, and one without is rejected.

## Edge cases (derived)

1. Empty staged diff, including `--allow-empty`: the patch id is empty, no
   receipt is issued and the commit is rejected. An outgoing commit with an
   empty diff that is not a pipeline Revert or Merge is rejected at push and
   in CI. A root commit is judged against the empty tree. A non-pipeline merge
   commit is not exempt and needs a receipt over its first-parent diff.
2. A rebase that resolves a conflict changes the patch id and needs a new
   review.
3. Revert or merge commits by a pipeline author keep the exemption at commit,
   push and CI.
4. A `SKILL.md` is missing, or a skill is added after the receipt was written:
   the receipt is stale and the commit is rejected. Only the commit gate
   compares hashes.
5. Receipt directory missing or unreadable: the hook fails closed.
6. A hand-edited local receipt: the commit hook accepts it, and the CI recompute
   of the patch id and required skill names is the backstop (stated residual
   risk).
7. Two commits with identical changed lines share one patch id: each still
   needs its own receipt file lookup and trailers, and a collision between
   different diffs is treated as the same diff (accepted, the hash is over
   changed lines only).
8. A whitespace-only edit after review keeps the receipt (accepted).
9. `commit -a` or `--only` uses the index the hook sees.
10. A binary-only change, an empty new file, a mode-only change or a pure rename
    gets a deterministic non-empty key (`--full-index` plus the non-text
    `--raw --no-abbrev` suffix), invariant to `core.abbrev` differences between
    local and CI clones, and is not rejected as empty.
11. Commits made before the hook change and not yet pushed carry no trailers and
    fail the push gate. The part 23 amendment defines the transition (a review
    run for them before the hook goes live).

## Open questions

None in this ADR. The runner command that executes the skills, assigns the
session ids and records the author session id (the input of the `adversarial`
check) is specified in the part 23 amendment, which needs requirement
rows, test cases, edge cases and zero open questions before any hook edit
(ADR-0031).

## Consequences

* An honest or careless skip fails at commit, push and CI. A deliberate forgery
  with hand-typed trailers passes CI, which is the stated residual risk.
* Every commit costs a full review run, which a parallel runner keeps
  tolerable.
* Part 23 needs an amendment with matching requirement rows before any hook
  edit. No hook, skill or script changes until the owner accepts this ADR.
