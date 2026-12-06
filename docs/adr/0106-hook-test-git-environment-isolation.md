# ADR-0106: Hook test git-environment isolation

Status: Accepted
Date: 2026-12-06
Decided by: Owner (thulaen), who replied "approved" on 2026-12-06 to the
proposal below. Drafted by an agent.
Amends: [ADR-0031](0031-specification-readiness-before-code.md),
[ADR-0085](0085-review-receipts-and-ci-backstop.md),
[ADR-0104](0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md)

## Context

In plain words: when git runs a hook, it hands the hook some hidden notes
(environment variables) that say which repository to work on. The hook tests
build small fake repositories to test the hooks. If a fake repository inherits
the hidden notes, its commands land in the real repository instead.

What happened (2026-12-06): in a linked git worktree, git passes `GIT_DIR` and
`GIT_INDEX_FILE` (both absolute paths) to hooks. The `hook-tests` pre-commit
step in `lefthook.yml` (glob `{.claude/hooks/*,tools/hooks/**}`) runs
`bash tools/hooks/tests/run-all.sh`. Its fixtures ran `git init`,
`git config user.name Test` and test commits, and those acted on the real
repository. They set `core.bare=true` and `user.name=Test` /
`user.email=t@fixture.test` in the shared `.git/config`, and added junk `init`
commits to the worker branch. In the main checkout only `GIT_INDEX_FILE=.git/index`
(a relative path) is passed, so the same tests were safe there.

Repair and impact: the shared git config was repaired, and no data was lost.
Until this ADR lands in code, commits touching `tools/hooks/**` are made from
the main checkout only.

Second finding (same day): Tier 3 CI on `main` went red (issue #36). The case
`m90 partial fields bypass rejected even on 0.7.0 --commit` in
`tools/hooks/tests/test-gate-080-hooks.sh` fails when the caller exports
`MEANDERS_CI=1`, which the CI step does: `rules-r13.sh` returns early for
`--commit` in CI mode, so the test sees exit `0` instead of `1`. It was first
noticed on the CI run for the `3b` push and was also reproduced locally with
`MEANDERS_CI=1` on the two previous commits, so it is an older test-isolation
bug and not caused by that push. `readiness-lib.sh` already unsets `GIT_*` and
`MEANDERS_NOW_UTC`, but not `MEANDERS_CI`. Same cause, different variable: the
test trusted what it inherited.

Lesson: a test must never trust the environment it inherits. It must build
its own clean environment and must prove afterwards that it left the real
repository untouched.

Example: a test is told to make a fake repo in a temp folder and commit there. With
a leaked `GIT_DIR`, committing there quietly means committing in the real repo.

## Decision

Amendments: ADR-0031 gains the test-isolation rule below, ADR-0085 gains the
tamper guard as a run-all gate, and ADR-0104 keeps its lock rules unchanged.

Under `AGENTS.md` rule 1, the specification is Part 23, section Hook test
git-environment isolation (ADR-0106), with `REQ-23-097` to `REQ-23-100`.

Rollout is in two steps. Step A (urgent, fixes issue #36) clears `GIT_*` and
`MEANDERS_*` in `run-all.sh` and `readiness-lib.sh`. Step B adds the tamper
guard and the temp-root refusal.

1. **Clean git environment.** `tools/hooks/tests/run-all.sh`, every hook test
   script and every readiness fixture helper start from a clean git
   environment. They clear `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`,
   `GIT_PREFIX`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY`,
   `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`,
   the `GIT_CONFIG_*` injection variables and every `GIT_AUTHOR_*` /
   `GIT_COMMITTER_*` variable. They clear `GIT_CEILING_DIRECTORIES` and then
   set it to the fixture's parent. They never rely on the repo-local or
   global git config. Fixtures use their own temp repositories, pass
   `-c user.name=...` and `-c user.email=...` explicitly, and run with
   `GIT_CONFIG_GLOBAL=/dev/null` and `GIT_CONFIG_NOSYSTEM=1`.
2. **Tamper guard.** `run-all.sh` records a hash of the real repository's
   `.git/config` (and any `config.worktree`) plus the current worktree's
   `HEAD`, its branch ref, index and hooks listing before the suites run and
   again after. Other branches are not hashed, because other workers commit
   to them at the same time. If any value changed it fails loudly, names what
   changed, and restores nothing silently.
3. **Caller mode variables.** Hook tests also clear every inherited
   `MEANDERS_*` variable except the lock guard `MEANDERS_DELL_HEAVY_LOCK_HELD`.
   The switches found in `tools/hooks/**` are `MEANDERS_CI`,
   `MEANDERS_AMEND`, `MEANDERS_HEAVY_REQUIRE_STATE`,
   `MEANDERS_PRIVACY_REQUIRE_BLOCKLIST`, `MEANDERS_NOW_UTC`,
   `MEANDERS_AUTHOR_SESSION`, `MEANDERS_DISK_USED_PCT` and
   `MEANDERS_MOCK_ELAPSED_SECS`, plus the path and tool overrides. A test sets
   only what it explicitly wants. Tests that exercise CI mode pass
   `MEANDERS_CI=1` themselves. This applies to test and fixture entry points
   only, never to production hook paths. A test that touches a path override
   sets it explicitly to a directory under `TMPDIR`.
4. **Temp-root refusal.** A fixture refuses to run when its working directory
   is not under `TMPDIR`, or when `TMPDIR` is unset or not itself under
   `/srv/data` (`AGENTS.md` rule 5).

The later code commit touches `tools/hooks/*`, so it needs
`Owner-Approval: ADR-0106` under readiness rule R11 (one such trailer per
commit). Hook files and skills still need that approval (`AGENTS.md` rule 1).

## Alternatives considered

* **Commit hook changes from the main checkout only.** Kept as the interim
  rule, but not chosen as the fix: it relies on people remembering, and a fixture
  could still leak in CI or any other linked worktree.
* **Skip `hook-tests` in linked worktrees.** Hides the problem and leaves
  hook changes untested in the place agents work. Rejected.
* **Fix only `run-all.sh` by unsetting the variables once.** Tests are also run
  directly, and nested fixtures may preset variables again. Rejected.
* **Restore the config automatically after a leak.** Silent repair hides the
  defect from Aegis and review. Rejected: the guard fails loudly instead.

## Consequences

* Hook tests give the same result in the main checkout, linked worktrees and
  minimal environments.
* A future leak is caught and reported at once and cannot reach a commit.
* Each fixture is a little more verbose (explicit identity and config flags).
* The heavy `flock` rules of `AGENTS.md` rule 9 are unchanged. The guard
  reads the real repository only to hash it.
* Revisit if git adds new repository-selecting variables: Part 23 owns the
  list.
