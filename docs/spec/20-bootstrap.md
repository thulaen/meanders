# Bootstrap: review skills and hooks

Status: Approved by the owner on 2026-12-07 (ADR-0015, ADR-0039, ADR-0042, ADR-0085, ADR-0086, ADR-0095, ADR-0097, ADR-0098, ADR-0100, ADR-0104, ADR-0105, ADR-0107, ADR-0108, ADR-0109, ADR-0110)
Part: 20 of the Meanders specification
Related: [part 15](15-quality-gates.md), [part 17](17-process-and-documentation.md),
[ADR-0015](../adr/0015-bootstrap-skills-and-hooks-before-spec-approval.md),
[ADR-0016](../adr/0016-part-17-process-decisions.md),
[ADR-0039](../adr/0039-path-aware-review-hook-enforcement.md),
[ADR-0040](../adr/0040-ganitevolve-mandatory-coding-workflow.md),
[ADR-0042](../adr/0042-readiness-check-and-its-hook-changes.md),
[ADR-0085](../adr/0085-review-receipts-and-ci-backstop.md),
[ADR-0086](../adr/0086-mandatory-ganitevolve-all-coding-tasks.md),
[ADR-0097](../adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md),
[ADR-0098](../adr/0098-ninety-percent-mutation-bar-hundred-percent-all-other-gates.md),
[ADR-0100](../adr/0100-global-heavy-run-failure-and-fault-blocking.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[ADR-0108](../adr/0108-three-subagent-floor-and-concurrency-cap.md),
[ADR-0109](../adr/0109-runtime-errors-checklist-and-two-subagent-cap.md),
[ADR-0110](../adr/0110-fixture-hygiene-checklist-in-tdd-review.md),
[handoff brief](../handoff-brief.md)

## Context

Ground rule 1 forbade code before the owner approved the specification. Ground
rule 5 originally required nine reviews before every commit (expanded to ten
core reviews with `maintainability` in ADR-0095), and the skills and hooks that
enforce them did not exist then. ADR-0015 made one exception: build the review
skills, the adversarial subagent definition, `AGENTS.md`, the Claude Code
blocking hook and the Lefthook configuration first. This part documents what
was built, so the specification describes every file that the repository
holds. The exception ended when the owner approved the specification (ADR-0029),
and ADR-0031 allows no exceptions now. This part covers the installed `0.9.0`
bootstrap files (including the ADR-0095 tenth core review, 70-family `FAM_RE`,
`mutate-hooks.sh`, the ADR-0097/ADR-0098 `0.8.0` hardening, and the ADR-0100
`check-heavy-gate.sh` global heavy-run blocker) plus the `ADR-0104`-approved
`0.10.0` rollout (`jit-tests-review/SKILL.md`, `check-infer-racerd.sh`,
`auto-sync-github.sh`, and `tools/ci/run-codebuild-gate.sh` AWS CodeBuild
runner per `ADR-0107`). No project code is covered.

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
| `AGENTS.md`, `CLAUDE.md`, `CODEX.md` | Identical operational rules for Gemini (Antigravity), Claude Code, and OpenAI Codex, including the review record format, privacy rules, Dell single-heavy-test lock, `> 3m` AWS CodeBuild promotion, and `>= 2` subagent floor with max-2 concurrency cap (`ADR-0105`, `ADR-0107`, `ADR-0108`, `ADR-0109`) |
| `.claude/skills/<name>/SKILL.md` | The mandatory core review skills (`10` in `0.7.0`–`0.9.0` per ADR-0095; `11` adding `jit-tests-review` in `GATE_VERSION` `0.10.0` per ADR-0104; `code-review` and `qa-review` including the explicit runtime errors and crash paths checklist per ADR-0109; `tdd-review` including the explicit test fixtures checklist per ADR-0110), the 19 domain review skills (ADR-0037), and `ganitevolve` (ADR-0038): `30` skill directories in `0.7.0`–`0.9.0`, `31` in `0.10.0` |
| `.claude/agents/adversarial-reviewer.md` | The subagent definition for the adversarial review. It is instructed not to edit and has no Edit or Write tool. It keeps Bash, which `git diff --cached` needs, so the control is the blocking hook and tier 3, not the tool list |
| `.claude/settings.json` | Registers the blocking hook for Bash calls |
| `.claude/hooks/block-unsafe-git.sh` | Blocks `--no-verify`, force and `-f` pushes, history rewrites of pushed commits, Python and WSL commands |
| `lefthook.yml` | Entry points for the pre-commit, commit-msg and pre-push hooks |
| `tools/hooks/check-heavy-gate.sh` | Global heavy-run failure and fault blocker (`GATE_VERSION` `0.9.0`, ADR-0100): blocks all commits, pushes, and releases with zero commit-type exceptions whenever `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}` reports `FAIL`, `open_faults > 0`, `unreviewed_findings > 0`, non-empty `fault_ids`, or invalid schema without an active unexpired `owner_override` |
| `tools/hooks/check-infer-racerd.sh` | Meta Infer `v1.3.0` (`Pulse` + `RacerD`) hard-blocking gate (`GATE_VERSION` `0.10.0`, ADR-0104): extracts Gradle `compileClasspath` (`printInferCompileClasspath`) and runs `infer run --fail-on-issue -- javac @opts.txt @files.txt` (`--release 25 --enable-preview --add-modules=jdk.incubator.vector`) on `pre-commit` (when Java/Gradle files are staged), `pre-push`, Tier 3 CI, and `--release` |
| `tools/hooks/auto-sync-github.sh` | Automatic trunk fast-forward sync (`GATE_VERSION` `0.10.0`, ADR-0104): wired into `lefthook.yml` `post-commit` and `--release <tag>`, stops idle Gradle daemons and fast-forward syncs `main` + `--follow-tags` (skipping safely on `MEANDERS_AUTO_SYNC=0`, CI, active rebase/merge/cherry-pick, or non-`main` worktrees, and failing loudly on remote divergence) |
| `tools/ci/run-codebuild-gate.sh`, `tools/ci/codebuild-prune.sh`, `tools/ci/buildspec.yml`, `tools/ci/aws-codebuild-stack.yml`, `tools/ci/Dockerfile.codebuild`, `tools/hooks/tests/mutate-codebuild-gate.sh` | Automated AWS CodeBuild (`eu-west-1`) CI/CD stack, buildspec, pre-baked toolchain Dockerfile, CLI trigger wrapper, artifact pruner, and shell mutation harness (`ADR-0107`): enforces `gates.block.target_seconds` warn/auto-split and `gates.block.hard_cap_seconds` `BLOCK_BUDGET_EXCEEDED` SLA (part 15), `codebuild.kill_timeout_minutes` AWS kill-switch, `codebuild.stall_kill_minutes` hung-test stall killer, immediate post-upload daemon shutdown, full defect-capture mode (`batch.fast-fail: false`, Gradle `--continue`, full-run mutation), `codebuild.shard.max_modules_per_build` dynamic splitting, `codebuild.cost.*` local spend ledger + AWS Budgets 95% IAM deny guard with automatic Dell fallback (part 4), `INT`/`TERM`/`EXIT` `aws codebuild stop-build`, compact artifact downloads with `codebuild.artifact_retention_days` / `codebuild.dell_artifact_cap_gb` pruning (`meanders-ci-prune.timer`), and four-sink redacted reporting (`aegis` / pre-`B4` spool / `[P0]` GitHub issue / `ADR-0100` `status.json`) |
| `tools/hooks/check-staged.sh` | Tier 1 built-in checks on the staged change: invokes `check-heavy-gate.sh`, enforces no Python files, class line limit (`<= 300`), non-class script line limit (`<= 400`), 80-character line limit (ADR-0069), cache and temp paths off the OS drive, obvious secret patterns |
| `tools/hooks/check-commit-msg.sh` | Invokes `check-heavy-gate.sh` first (before any pipeline `Revert`/`Merge` exemption, ADR-0100), then enforces conventional commit subject, `Reviews:` line, path-aware `Domain-Reviews:` line (ADR-0039, ADR-0085), diff-bound review receipt check and `Review-Receipt:` / `Review-Skills:` trailers (ADR-0085), zero-skip `GanitEvolve: <run-id>` for code and hook commits (ADR-0086), and `Gates-Passed` trailer |
| `tools/hooks/check-push.sh` | Invokes `check-heavy-gate.sh` first (ADR-0100), then checks every outgoing commit has a valid `Gates-Passed` trailer with an accepted version, passes `review-receipt.sh verify-commit`, passes `check-readiness.sh --commit`, and passes `check-readiness.sh --all` |
| `tools/hooks/check-readiness.sh` and `tools/hooks/readiness/*` | Readiness gate rules R1–R14 (ADR-0042, ADR-0070, ADR-0074, ADR-0082, ADR-0086; part 23) |
| `tools/hooks/review-receipt.sh` | Diff-bound review receipt helper (`key`, `required`, `init`, `record`, `verify-commit`; ADR-0085; enforcing `>= 2` distinct session IDs on `0.10.0+` under `Owner-Approval: ADR-0109`, superseding `ADR-0108`'s 3-session floor and `ADR-0105`'s 5-session floor) |
| `tools/hooks/GATE_VERSION` | The accepted gate versions, one per line. The last line is the version that new trailers carry |
| `tools/hooks/PIPELINE_AUTHORS` | Author emails of the pipeline account that may write genuine `Revert "` and `Merge ` subjects. Empty until the pipeline exists |
| `tools/hooks/tests/` | Full shell test suite (`run-all.sh`) covering the blocking hook, readiness rules R1–R14, review receipts, push SHA-256 handling, `check-staged.sh`, and `check-commit-msg.sh`, plus deterministic shell mutation harness `mutate-hooks.sh` (installed in `0.7.0`, ADR-0095) |

### How the hooks work

* **Pre-commit.** Lefthook runs `check-heavy-gate.sh` (ADR-0100), `check-staged.sh`, the ADR-0069 anti-cheating
  check, `check-readiness.sh --staged`, `check-infer-racerd.sh` when Java/Gradle files are staged (`0.10.0`, ADR-0104), and `tools/hooks/tests/run-all.sh` when
  hook files change.
* **Commit message.** Lefthook runs `check-heavy-gate.sh` and `check-commit-msg.sh` (which also invokes `check-heavy-gate.sh` before any pipeline `Revert`/`Merge` exemption, ADR-0100) requiring a conventional-commit
  subject of at most 72 characters, the `Reviews:` line (all ten core tokens
  including `maintainability` in `0.7.0`–`0.9.0` per ADR-0095; all eleven
  core tokens adding `jit-tests` from `0.10.0` onward per ADR-0104), a `Domain-Reviews:` line
  that names `privacy-redaction`, `aegis-lessons` and every domain review the
  staged paths require (ADR-0039, ADR-0085, ADR-0088), a verified staged review
  receipt (ADR-0085), and a zero-skip `GanitEvolve: <run-id>` line when the
  commit stages `*.java`, `*.ts`, `*.tsx`, `*.php`, or `tools/hooks/**/*.sh`
  (excluding `tools/hooks/tests/*`; ADR-0086). It adds `Gates-Passed: commit@<version>`,
  `Review-Receipt:`, and `Review-Skills:` trailers, and `check-readiness.sh
  --message` verifies R7–R11 and R13.
* **Encoding-aware repo privacy scanner (Gap 193 / #97, installed in Stage B0.5):**
  Extends `check-staged.sh` beyond today's obvious secret patterns to decode
  Base64, URL-encoded (`%XX`), Punycode (`xn--`), and embedded SVG/text metadata
  when scanning against the local ADR-0019 blocklist.
* **Pre-push.** Lefthook runs `check-heavy-gate.sh` and `check-push.sh` (which also invokes `check-heavy-gate.sh` per ADR-0100 and `check-infer-racerd.sh` per ADR-0104) and checks every outgoing commit. It fails closed if
  the range cannot be computed. A new branch or a deleted branch sends an
  all-zero object id. The hook treats any id made only of zeros as zero, whatever
  its length, so it works in SHA-1 (40 characters) and SHA-256 (64 characters)
  repositories (ADR-0043). The Meanders repository uses SHA-256.
* **Post-commit and release sync (`0.10.0`, ADR-0104).** Lefthook `post-commit`
  and `--release <tag>` invoke `tools/hooks/auto-sync-github.sh` to stop idle
  Gradle daemons and fast-forward sync `main` plus `--follow-tags` (skipping
  when `MEANDERS_AUTO_SYNC=0`, in CI, during rebase/merge/cherry-pick, or on
  non-`main`/subagent branches, and failing loudly on remote divergence).
* **Claude Code.** `block-unsafe-git.sh` runs before every Bash call and blocks
  unsafe git commands and forbidden tools. Its tests prove each case.
* **Installation.** `lefthook install` after every fresh clone, then confirm
  `.git/hooks/pre-commit` exists. The Lefthook binary lives under
  `/srv/data/meanders/tools/node_modules/.bin/`. If the binary cannot be found,
  the generated hooks skip with a warning, so tier 3 must also check for
  missing trailers.

### Review skills

Each skill has a checklist, the shared definition of a blocking finding and the
required output line `REVIEW <name>: PASS` or `FAIL (<count> blocking)`. Both
`code-review` and `qa-review` include an explicit runtime errors and crash
paths checklist item (`ADR-0109`) covering unhandled exceptions or uncaught
crashes, null or missing-field dereferences, division by zero, arithmetic
overflow or bad type conversions, resource leaks (unclosed files, connections,
locks, or temp files without cleanup traps or `try-with-resources`), missing
timeouts or cancellation, and fail-closed error handling. `tdd-review`
includes an explicit test fixtures checklist item (`ADR-0110`) covering
hermetic fixtures (self-contained, independent of host repository state, live
`.git`, or outside files, with temp fixtures under `/srv/data` or allowed CI
temp roots per `ADR-0106` and cleanup on exit), realistic and schema-aligned
fixtures (matching real schemas and contracts, never mocking PostgreSQL,
Flyway, or OpenSearch), deterministic fixtures (injected fixed clocks and
explicit seeds, never wall-clock `now()` or unseeded randomness), and redacted
fixtures (zero owner site names, identifying details, or real secrets per
`ADR-0019`). A review that did not
read the whole diff must not report PASS. The adversarial review runs in a
subagent that did not write the change and receives the staged diff and the
paths of the brief and the ADRs.

### Known limits

* Hooks cannot stop an agent from editing the hook files. Tier 3 and the
  owner's spot checks are the backstop, and no agent edits `.claude/`,
  `lefthook.yml` or `tools/hooks/` without approval.
* Antigravity has no blocking hook. It follows `AGENTS.md` and runs the same
  applicable reviews through its own subagent.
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
4. Done: the owner approved the specification (ADR-0029), the exception of ADR-0015 ended (ADR-0031 allows no exceptions), and the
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
* **Known gap.** Tier 1 of part 15 also lists a function-length rule and
  gitleaks. `check-staged.sh` enforces neither yet, only file and line length
  and simple secret patterns. Installing both is the first step of the path to
  the full gates (REQ-20-017), and the documentation review checks by hand
  until then.
* **Testing.** `tools/hooks/tests/run-all.sh` runs the full hook test suite
  (blocking hook, readiness R1–R14, review receipts, push SHA-256 checks,
  `check-staged.sh`, and `check-commit-msg.sh`), and Lefthook runs `run-all.sh`
  whenever hook files change. Part 15 places the same tests in Tier 2 and
  Tier 3. This part owns the list of tests that exist today. Part 15 owns the
  tier placement.
* **Observability.** Hook failures print the reason on standard error.
* **Rollout.** The bootstrap files, ADR-0042/ADR-0085 review-receipt hooks,
  ADR-0086 upgrades (R13/R14, zero-skip `GanitEvolve`, 300-line class cap,
  `pipeline/*` and `.kts` triggers, full `run-all.sh` in `lefthook.yml`), and
  ADR-0095 upgrades (tenth core review `maintainability-review`, thirtieth skill
  directory, 70-family `FAM_RE`, version-aware `verify-commit`,
  `tools/hooks/tests/mutate-hooks.sh`, and `GATE_VERSION` `0.7.0`), `ADR-0097` /
  `ADR-0098` `0.8.0` hardening, and `ADR-0100` `0.9.0` global heavy-run
  blocking are all installed; the `ADR-0104` `0.10.0` rollout (`jit-tests`,
  `check-infer-racerd.sh`, `auto-sync-github.sh`) lands next under
  `Owner-Approval: ADR-0104`. The remaining steps of the path to the full gates
  (pending Tier 1 tools in B0.5, pipeline account, future gate versions) are
  tracked as REQ-20-017 to REQ-20-019.

## Open questions

Open questions: none. Resolved by ADR-0029.

* **Hook approvals.** Every hook change needs the owner's written approval in
  an ADR, with its tests and edge cases, as in ADR-0016, ADR-0020, ADR-0031,
  ADR-0039 and ADR-0040.
* **Pipeline account.** A dedicated automation identity goes into
  `PIPELINE_AUTHORS` when the CI runner exists (REQ-20-018). The file stays
  empty until then, so no agent can use the exemption.
