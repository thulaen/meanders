# ADR-0016: Process decisions for part 17

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

Part 17 (process and documentation) ended with eight open questions. The
owner answered them.

## Decision

1. The task board is GitHub Issues, without pull requests. Agents use the
   `gh` CLI. Each agent must be able to read and write Issues.
2. The feature-flag ADR is written when part 3 defines the first module.
   Flags are named `module.feature`, have an owner and a removal date, and
   default to off.
3. All nine reviews run on every commit. There is no shorter path for tiny
   commits.
4. The owner learns that `main` is red through a browser notification, an
   optional email, and a banner on the dashboard health page. Part 14
   specifies the mechanism.
5. A finding is blocking when it states something false, contradicts the
   brief or an accepted ADR, or makes a common, plausible action fail. The
   nine skills carry this definition.
6. The owner approved five hook fixes: only pipeline authors may use the
   `Revert "` and merge exemptions, the push hook checks the `Gates-Passed`
   version against an accepted list, short flags before `;`, `&` or `)` are
   blocked, message text no longer trips the nested-shell checks, and only
   `git worktree add` is blocked.
7. The adversarial review is done by subagents of the working agent, not by
   a separate provider or a separate session. Antigravity uses its own
   subagents.
8. Agents read the status of `main` from the latest check run with the `gh`
   CLI, once the tier 3 pipeline exists.

## Alternatives considered

* A Markdown task board (merge conflicts between agents).
* A shorter review path for tiny commits (the brief forbids skipping).
* A status file for the state of `main` (an extra commit per run).
* A separate Antigravity session for the adversarial review (the owner
  prefers subagents of the working agent).

## Consequences

* The hooks changed in this commit, and the gate version is now 0.2.0. Older
  trailers (0.1.0) stay valid.
* The pipeline account email goes into `tools/hooks/PIPELINE_AUTHORS` when
  the pipeline exists. Until then no author may skip the review record.
* The hook fix for nested shells strips only message arguments (`-m`, `-F`,
  `--message`) of `git commit` and `git tag` commands, and heredoc bodies,
  and it also inspects command substitutions such as `$(...)`. Stripping all
  quoted text would
  hide `bash -c "git commit -n"`. This differs slightly from the owner's
  wording and keeps the intent.
