# ADR-0043: Pre-push hook handles SHA-256 object ids

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "fix approved" on 2026-12-02.
Drafted by an agent.

## Context

The Meanders repository uses SHA-256 object ids (64 characters). The pre-push
hook `tools/hooks/check-push.sh` compares ids with a constant of 40 zeros.
When a push creates or deletes a branch, git sends an all-zero id of 64
characters, the comparison fails and the hook stops with an invalid revision
range. Pushes to an existing branch are not affected. A test that reproduces it
(new branch and delete, in a SHA-256 repository) failed before the fix.

## Decision

1. `check-push.sh` treats any id made only of zeros as the zero id, whatever its
   length. The change is limited to that comparison.
2. The test `tools/hooks/tests/test-push-sha256.sh` runs the hook in a SHA-256
   repository for a new branch, a deleted branch and an untrusted commit, and
   joins `run-all.sh`.
3. This is a hook change approved by the owner (rule 1 of AGENTS.md, R11 of
   part 23). The commit carries `Owner-Approval: ADR-0043`.

## Alternatives considered

* Pin a 64-zero constant: breaks SHA-1 repositories such as the test fixtures.
* Ask git for the object format at run time: more code for the same result.

## Consequences

* Branch creation and deletion pass through the pre-push hook in this
  repository.
* Part 20 and its traceability row REQ-20-008 state the rule.
