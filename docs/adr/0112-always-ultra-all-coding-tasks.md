# ADR-0112: Every code commit runs OpenEvolve Ultra mode

Status: Accepted
Date: 2026-12-07
Decided by: Owner (thulaen), who directed on 2026-12-07 that every code commit
runs OpenEvolve Ultra mode and that Standard mode is retired. Drafted by an
agent.
Amends: [ADR-0111](0111-openevolve-mandatory-workflow.md) (two depth modes),
[ADR-0077](0077-evolution-and-compatibility-policy.md) (deprecation pattern)

## Context

In plain words: since ADR-0111 every code commit runs OpenEvolve in one of two
depth modes, Standard for plain code and Ultra for algorithmic code. That split
caused confusion about which mode a commit needs, and the weaker mode is the
weaker guarantee. The owner decided on 2026-12-07 that every code commit runs
Ultra mode, so there is one mode, one rule, and the strongest guarantee on
every commit.

Example: a small DTO change and a ranking change both carry an Ultra evidence
record with research notes, multi-island evolution, and a locked holdout check,
instead of the DTO change carrying a lighter Standard record.

One cost is accepted openly: Ultra runs cost more than Standard runs, so even
trivial commits now pay the full evolution budget and put more pressure on the
host budget (parts 24 and 34).

## Decision

### 1. Ultra is the only mode

Every commit staging a code file (`*.java`, `*.ts`, `*.tsx`, `*.php`, or
`tools/hooks/**/*.sh` excluding `tools/hooks/tests/*`) must run OpenEvolve
with `"mode": "ultra"` and satisfy every rule F1 through F14: the record rules
(F1–F6, F8), the research rule (F10), the multi-island evolution rule (F11),
and the locked holdout rule (F12), verified by readiness rule R13. Skipping
stays retired and rejected exactly as before.

### 2. Standard is retired

Standard mode (`"mode": "standard"`) is retired. Readiness rule R13 refuses it
on every code commit, and the skill, the specification parts, and the hook
tests name it only as a retired tombstone so the history stays readable. The
`EVOLVE-BLOCK-START` marker and the algorithmic path list are kept as explicit
intent flags: they no longer switch modes, because every commit is already
Ultra, but they still mark performance-sensitive targets for the reader.

### 3. Settings deprecation

The `openevolve.standard.*` settings follow the deprecation pattern of
ADR-0077: they are marked deprecated in part 27, kept for one release, and
then removed. No numeric value is restated outside part 27 (ADR-0074).

### 4. Evidence record and readiness rule R13

The evidence schema is unchanged. What changes is which records pass: only
`"mode": "ultra"` records with F10–F12 present pass R13. The readiness hook
merges the old F7 and F13 checks into one ultra-only gate and keeps the
schema, tree, mutation, reviews, and privacy checks exactly as they are.
Clean-room Tier 3 CI still validates the trailer syntactically and recomputes
tests, coverage, and mutation on the checked-out commit.

### 5. Gates do not move

Tier 3, the review receipt, the 100 percent test and coverage bar, and the
mutation bar of ADR-0098 are unchanged.

## Alternatives considered

* **Keep Standard and Ultra side by side.** Rejected by the owner: two modes
  mean two rules and repeated confusion about which mode a commit needs.
* **Add a reduced-island ultra-lite tier between them.** Rejected: it would be
  a second mode under a new name, recreating the same confusion. One mode, no
  tiers.

## Consequences

* **Simpler:** one mode and one rule; no commit ever needs a mode decision.
* **Slower and costlier:** trivial commits now run the full Ultra budget, so
  commit latency rises and host budget pressure grows under parts 24 and 34.
* **Unchanged:** Tier 3, review receipts, and every gate threshold.
* Parts 15, 17, 23, 24, 29, `AGENTS.md`, `CLAUDE.md`, `CODEX.md`,
  `.claude/skills/openevolve/SKILL.md`, `tools/hooks/`, and the build plan are
  updated to name Ultra only. Commits making those changes carry
  `Owner-Approval: ADR-0112`.
