# Bootstrap: review skills and hooks

Status: Approved by the owner on 2026-12-02
Part: 20 of the Meanders specification
Related: [part 15](15-quality-gates.md), [part 17](17-process-and-documentation.md),
[ADR-0015](../adr/0015-bootstrap-skills-and-hooks-before-spec-approval.md),
[ADR-0016](../adr/0016-part-17-process-decisions.md),
[handoff brief](../handoff-brief.md)

## Context

Ground rule 1 forbids code before the owner approves the specification. Ground
rule 5 requires nine reviews before every commit, and the skills and hooks that
enforce them did not exist. ADR-0015 made one exception: build the review
skills, the adversarial subagent definition, `AGENTS.md`, the Claude Code
blocking hook and the Lefthook configuration first. This part documents what
was built, so the specification describes every file that the repository
holds. It covers the bootstrap files only. No project code is covered.

## Goals and non-goals

### Goals

1. A reader can find every bootstrap file, what it does and who may change it.
2. The shell-only rule (no Python) is documented for the hooks.
3. The path from the bootstrap to the full gates of part 15 is clear.

### Non-goals

* Changing the hooks. Agents never edit hook files without the owner's approval
  (part 17).
* Defining the tiers. Part 15 does.

## Design

### Files

| Path | Purpose |
|---|---|
| `AGENTS.md` | Rules for every agent, the review record format and privacy rules. Antigravity reads it |
| `.claude/skills/<name>/SKILL.md` | The nine review skills: code, performance, architecture, security, tdd, observability, qa, documentation and adversarial |
| `.claude/agents/adversarial-reviewer.md` | The subagent definition for the adversarial review. It is instructed not to edit and has no Edit or Write tool. It keeps Bash, which `git diff --cached` needs, so the control is the blocking hook and tier 3, not the tool list |
| `.claude/settings.json` | Registers the blocking hook for Bash calls |
| `.claude/hooks/block-unsafe-git.sh` | Blocks `--no-verify`, force and `-f` pushes, history rewrites of pushed commits, Python and WSL commands |
| `lefthook.yml` | Entry points for the pre-commit, commit-msg and pre-push hooks |
| `tools/hooks/check-staged.sh` | Tier 1 built-in checks on the staged change: no Python files, code file and line limits, cache and temp paths off the OS drive, obvious secret patterns |
| `tools/hooks/check-commit-msg.sh` | Conventional commit subject, the `Reviews:` line and the `Gates-Passed` trailer |
| `tools/hooks/check-push.sh` | Every outgoing commit has a valid `Gates-Passed` trailer with a version from the accepted list |
| `tools/hooks/GATE_VERSION` | The accepted gate versions, one per line. The last line is the version that new trailers carry |
| `tools/hooks/PIPELINE_AUTHORS` | Author emails of the pipeline account that may write `Revert` and `Merge` subjects. Empty until the pipeline exists |
| `tools/hooks/tests/` | Shell tests of the blocking hook |

### How the hooks work

* **Pre-commit.** Lefthook runs `check-staged.sh` on the staged content (the
  index, not the working tree) and the hook tests when hook files change.
* **Commit message.** `check-commit-msg.sh` requires a conventional-commit
  subject of at most 72 characters, the `Reviews:` line with all nine review
  names, and adds the `Gates-Passed: commit@<version>` trailer.
* **Pre-push.** `check-push.sh` checks every outgoing commit. It fails closed if
  the range cannot be computed.
* **Claude Code.** `block-unsafe-git.sh` runs before every Bash call and blocks
  unsafe git commands and forbidden tools. Its tests prove each case.
* **Installation.** `lefthook install` after every fresh clone, then confirm
  `.git/hooks/pre-commit` exists. The Lefthook binary lives under
  `/srv/data/meanders/tools/node_modules/.bin/`. If the binary cannot be found,
  the generated hooks skip with a warning, so tier 3 must also check for
  missing trailers.

### Review skills

Each skill has a checklist, the shared definition of a blocking finding and the
required output line `REVIEW <name>: PASS` or `FAIL (<count> blocking)`. A
review that did not read the whole diff must not report PASS. The adversarial
review runs in a subagent that did not write the change and receives the staged
diff and the paths of the brief and the ADRs.

### Known limits

* Hooks cannot stop an agent from editing the hook files. Tier 3 and the
  owner's spot checks are the backstop, and no agent edits `.claude/`,
  `lefthook.yml` or `tools/hooks/` without approval.
* Antigravity has no blocking hook. It follows `AGENTS.md` and runs the same
  nine reviews through its own subagent.
* Tier 1 tools such as Vale, markdownlint, lychee and gitleaks are not yet
  installed. Until they are, the documentation review checks style and links by
  hand.

### Path to the full gates

1. Part 15's tier table becomes the hook configuration, tool by tool, as each
   tool is installed on `/srv/data`.
2. The CI runner profile (part 4) runs Tier 3 and sets the pipeline author
   email in `PIPELINE_AUTHORS`.
3. The gate version in `GATE_VERSION` rises with each change that the owner
   approves.
4. When the specification is approved, the exception of ADR-0015 ends (ADR-0031 allows no exceptions from then on), and the
   same hooks guard the project code.

### Shell only

The hooks and their tests are shell scripts (AGENTS.md rule 4). A hook that blocks Python
and WSL commands is part of the set. Reference material in `reference/plugin/`
may contain a Python script from the plugin. It is never run, and the
staged-checks script skips `reference/` for that reason.

## Alternatives considered

* **Skills as Markdown only, hooks after approval.** Rejected by the owner in
  ADR-0015: reviews would have no enforcement meanwhile.
* **Hooks written in another language.** Rejected: no Python, and shell has no
  extra install.

## Cross-cutting concerns

* **Security.** The hooks scan staged content for secrets and block forbidden
  commands. The adversarial reviewer has no Edit or Write tool and is instructed not to edit. Bash remains a known gap, covered by the hook and tier 3.
* **Privacy.** The hooks check for obvious secret patterns. The blocklist scan
  of part 13 joins them when it exists.
* **Known gap.** Tier 1 of part 15 also lists a function-length rule and gitleaks. `check-staged.sh` enforces neither yet, only file and line length and simple secret patterns.
* **Testing.** `tools/hooks/tests/` tests the blocking hook, and Lefthook runs
  those tests when hook files change.
* **Observability.** Hook failures print the reason on standard error.
* **Rollout.** Done. This part records it.

## Open questions

1. **Hook approvals.** Do you want each future hook change to need your written
   approval in an ADR? Recommendation: yes, as in ADR-0016 and ADR-0020.
2. **Pipeline account.** Which account email goes into `PIPELINE_AUTHORS`?
   Recommendation: a dedicated automation identity, set when the CI runner
   exists.
