# Aegis and the quality loop

Status: Approved by the owner on 2026-12-07 (ADR-0042, ADR-0072, ADR-0085, ADR-0086, ADR-0091, ADR-0094, ADR-0095, ADR-0096, ADR-0097, ADR-0098, ADR-0100, ADR-0104, ADR-0105, ADR-0106, ADR-0107, ADR-0108, ADR-0109, ADR-0110)
Part: 23 of the Meanders specification
Related: [part 4](04-infrastructure.md), [part 11](11-mcp-toolkit-and-policy.md),
[part 14](14-reliability-and-operations.md), [part 15](15-quality-gates.md),
[part 17](17-process-and-documentation.md),
[ADR-0016](../adr/0016-part-17-process-decisions.md),
[ADR-0019](../adr/0019-license-and-site-privacy.md),
[ADR-0030](../adr/0030-aegis-defect-and-lessons-system.md),
[ADR-0031](../adr/0031-specification-readiness-before-code.md),
[ADR-0032](../adr/0032-hundred-percent-pass-bar-and-waivers.md),
[ADR-0033](../adr/0033-dagger-pipeline.md),
[ADR-0034](../adr/0034-dell-cap-observability-and-backup-host-role.md),
[ADR-0036](../adr/0036-amend-adr-0025-math-split-preview-and-ram-cap.md),
[ADR-0037](../adr/0037-twenty-eight-review-skills.md),
[ADR-0038](../adr/0038-ganitevolve-and-agent-autonomous-skills.md),
[ADR-0039](../adr/0039-path-aware-review-hook-enforcement.md),
[ADR-0040](../adr/0040-ganitevolve-mandatory-coding-workflow.md),
[ADR-0085](../adr/0085-review-receipts-and-ci-backstop.md),
[ADR-0086](../adr/0086-mandatory-ganitevolve-all-coding-tasks.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0089](../adr/0089-unified-build-stage-sequence.md),
[ADR-0090](../adr/0090-close-method-setting-ownership-conflicts.md),
[ADR-0097](../adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md),
[ADR-0098](../adr/0098-ninety-percent-mutation-bar-hundred-percent-all-other-gates.md),
[ADR-0100](../adr/0100-global-heavy-run-failure-and-fault-blocking.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[ADR-0108](../adr/0108-three-subagent-floor-and-concurrency-cap.md),
[ADR-0109](../adr/0109-runtime-errors-checklist-and-two-subagent-cap.md),
[ADR-0110](../adr/0110-fixture-hygiene-checklist-in-tdd-review.md)

## Context

Quality gates (part 15) catch faults at the moment of a change. The owner wants
more: every defect recorded with its reason and fix, lessons that stop agents
from repeating mistakes, a weekly scan of the whole repository, a clean and
fully passing repository every weekend, and continuous maintenance and quality
assurance once the application runs. The owner named the system that holds all
of this Aegis. This part specifies Aegis, the weekend bar, the specification
readiness gate and the maintenance program.

## Goals and non-goals

### Goals

1. Every defect from any source becomes one tracked issue, fixed or waived.
2. Agents read lessons before work, and every review and failure adds to them.
3. Open serious issues block commits, pushes and releases, with an escape hatch.
4. The repository is clean at 100 percent pass every weekend.
5. Code is written only when its specification is complete (ADR-0031).
6. Heavy checks never harm the running application.

### Non-goals

* Replacing GitHub Issues entirely. A redacted mirror stays there (ADR-0016).
* Paging a person. Aegis informs the owner in chat, the dashboard and notices.
* Using a paid model API. Agents are the owner's Claude sessions.

## Design

### Requirements and the readiness check (ADR-0031)

* **Identifiers.** Every requirement in the specification has an identifier
  `REQ-<part>-<number>` (for example `REQ-04-012`). A file per part under
  `docs/traceability/` lists each requirement with its specification section, its
  test cases, its edge cases and (once code exists) its code.
* **Readiness for code.** A change may touch code only when every requirement it
  implements has a specification section, documentation, listed test cases, listed
  edge cases, and when the part has zero open questions, zero conflicts, zero
  duplications and zero overlaps.
* **Checks.** The readiness check specification below defines the script. In short, it reads the traceability files and fails on a requirement
  without tests or edge cases, a duplicate requirement text, two requirements
  that contradict each other (flagged by similarity and reviewed), an open
  question in a part, or a code change without a `Spec:` trailer that names the
  requirements. Code is annotated with the requirement it implements. The
  readiness check joins the commit gate when the owner approves the hook change.
* **Retrofit.** The identifiers and traceability files for parts 1 to 23 and
  Appendix A are written in `docs/traceability/`. Closing their findings is a
  documentation task that must finish before any code (below).

### Readiness check specification (ADR-0031)

The readiness check is one shell script, `tools/hooks/check-readiness.sh`, built
with bash, awk, grep and sed only (no Python, rule 4). It follows the code
limits (400 lines, 80 characters; split into `tools/hooks/readiness/*.sh` when
needed). It reads `docs/traceability/`, the spec parts, the ADR files and the
staged index, never the working tree.

**Modes and exit codes.**

| Mode | Used by | Reads | Target time |
|---|---|---|---|
| `--staged` | pre-commit, only when a spec or traceability file is staged | rules R1 to R6, reading the whole traceability tree and the spec headings from the index | under 10 seconds |
| `--message <file>` | commit-msg | rules R7 to R11 and R13 on the staged diff, message, and Foresight evidence | under 10 seconds |
| `--commit <sha>` | pre-push, Tier 3 | rules R7 to R11 and R13 on an outgoing commit | under 10 seconds per commit |
| `--all` | Tier 3, Tier 4, weekly scan | rules R1 to R6, R12, and R14 on the whole tree | under 30 seconds |

Exit 0 means pass. Exit 1 means a rule failed. Exit 2 means the script could not
run (missing directory, unreadable file, unparsable row) and it blocks like exit
1: the check fails closed. Every violation prints one line:
`readiness: <rule> <file>:<line> <message>`. Under Aegis (part 23) every failure
is also sent as an `aegis.gate.result` event once Aegis exists. Until then the script only prints locally.

**Rules.**

| Rule | Check | Applies to |
|---|---|---|
| R1 Format | Every traceability file except `README.md`, `OWNER-DECISIONS.md`, `CROSS-PART.md` and `overlaps-reviewed.md` has the exact header `\| ID \| Requirement \| Section \| Test cases \| Edge cases \| Code \|` (a different header, such as `\| id \|`, fails instead of being skipped). Every traceability row has six cells. Spec traceability files (`docs/traceability/NN-*.md` and `appendix-a-patent-research.md`) use IDs matching `REQ-<NN or A>-<NNN>`; method traceability files (`docs/traceability/methods/<family>.md`, ADR-0082, amended by ADR-0091 and ADR-0095) use IDs matching `REQ-<family id>-<NNN>` where `<family id>` matches the file's family prefix (`C1`–`C20`, `L1`–`L30`, `M1`–`M20`, 70 families total). All IDs are unique in the whole tree and rise in each file. A withdrawn row keeps its ID and its Requirement cell starts with `Withdrawn:` | traceability files |
| R2 Completeness | Test cases and Edge cases are not empty, `none`, `-` or `TBD` (a withdrawn row is exempt) | traceability files |
| R3 No open questions | Each spec part contains an `## Open questions` section whose first line starts `Open questions: none` or `None`. Method files are exempt (their weights are approved by ADR-0029) | spec parts |
| R4 Duplicates and overlaps | The Requirement cell is normalized (ASCII letters are folded to lower case; ASCII letters, digits and every byte of a non-ASCII character are kept as they are, so an em dash or a curly quote is a word character and `Ü` is not folded to `ü`; every other character is a separator; one space). Two rows with identical normalized text fail. Otherwise one pass builds an index from each word 5-gram to its rows, and two rows whose 5-gram sets have a Jaccard overlap of 0.9 or more fail (a row of fewer than 5 words compares exactly only) unless the pair is listed with a reason in `docs/traceability/overlaps-reviewed.md` | traceability files |
| R5 Section link | Each item of the Section cell (split at `;` and `,`) is a case-insensitive substring of a heading of the paired spec part (`docs/spec/`) or method family file (`docs/methods/`, ADR-0082), so every requirement points at a real section. For a method traceability file, every method heading (`### <family>.<number> ...`) in the paired family file must be matched by at least one non-withdrawn row, and a method traceability file whose paired `docs/methods/<family>.md` file is missing fails R5 | traceability files |
| R6 Part status | The status line of every part starts with `Approved`, `Amended, pending owner review` or `Draft for owner review` (at pre-commit); in a commit that cites requirements (R7), the status of each cited part starts with `Approved`. An amendment to a part is approved by the owner, recorded in an ADR, before code cites it | spec parts |
| R7 Spec trailer | A staged change to code, tests, hooks, skills or `lefthook.yml` (in commits after the baseline, below) has one `Spec: REQ-...` trailer (comma-separated IDs). Every ID exists, is not withdrawn and sits in an approved part (R6). Documentation-only commits need no trailer | commit |
| R8 Annotation | Every staged file (a deleted code file is skipped) of a type in the comment table below contains at least one comment `REQ: REQ-xx-nnn` naming a cited ID, and every annotated ID is cited in the trailer. Other files (Markdown, skills, JSON) are exempt from R8 and are covered by R7 and R11 | commit |
| R9 Tests exist | Every cited ID appears in an annotation in a test file (a path matching `src/test/*`, `*/tests/*`, `*.test.*`, `*Test.java` (the suffix `Test.java` is case-sensitive, so `src/Latest.java` is not a test; the directory patterns are case-insensitive) or `*.spec.*`) that exists after the change, in the index or in the commit: a test that the change deletes or moves away does not count. A change with no test for a cited ID fails | commit |
| R10 Code column | For each cited ID, its traceability row is staged and its Code cell, trimmed and compared in lower case, is no longer `none yet`, empty or `-` | commit |
| R11 Hooks and skills | A staged change to `.claude/skills/*`, `tools/hooks/*`, `.claude/hooks/*`, any file whose name contains `lefthook` (any case, extension `.yml`, `.yaml`, `.toml`, `.json` or none, any depth, never under `docs/` and never Markdown: `lefthook.yml`, `lefthook-local.toml`, `lefthook.json`, `.lefthook.toml`, `.config/lefthook.json`), `.githooks/*` (and the bare directory path `.githooks`, `.claude/skills`, `.claude/hooks` or `tools/hooks`, as a gitlink or symlink), `.claude/settings.json` or `.claude/settings.local.json` (they wire hooks) has an `Owner-Approval: ADR-<NNNN>` trailer that names an existing ADR (found by the glob `docs/adr/NNNN-*.md`, which must match exactly one file; the file is read from the parent commit, so it must already exist there and the commit must not change it) with the line `Status: Accepted` and a line that starts `Decided by: Owner`. The check cannot prove who typed the ADR, so Tier 3 also compares it with the commit history of the ADR (known limit, see below) | commit |
| R12 Conflicting defaults | A setting name in backticks followed, in the same cell or sentence, by the word `default` and a value is a default. The value is the next token made of letters, digits and `.` `_` `:` `/` `%` `-`, with a trailing `.` or `,` removed (so `default 0.5` is the value `0.5`). The same name with two different values anywhere in the spec or traceability files fails until one is fixed. Forms such as "off by default" are ignored | whole tree |
| R13 Foresight evidence | For every non-exempt commit (after `tools/hooks/readiness/BASELINE`, skipping commits whose `Gates-Passed:` precedes `0.6.0` on `--commit`) that stages code (`*.java`, `*.ts`, `*.tsx`, `*.php`, or `tools/hooks/**/*.sh` excluding `tools/hooks/tests/*`), verifies `GanitEvolve: <run-id>` (rejecting `skipped (plumbing)` per ADR-0086) against `${MEANDERS_EVIDENCE_DIR:-{DATA_ROOT}/ganitevolve}/<run-id>/evidence.json` (part 24, ADR-0070, ADR-0097, ADR-0098): valid `run_id` (`^[A-Za-z0-9._-]{1,64}$`, no `..`), `schema_version` = `1`, `tree_hash` matching staged `git write-tree` (or `<sha>^{tree}`), `tests_passed: true`, `mutation_score_pct >= 90` with `mutants_killed * 100 >= 90 * non_equiv` and `mutants_killed + surviving_mutants == non_equiv` (historical `0.6.0`/`0.7.0` records with `surviving_mutants: 0` remain accepted), every `equivalent_mutants` entry has non-empty `reason`, `"PASS"` in `reviews` for every token in `Reviews:` and `Domain-Reviews:`, non-empty `lessons_checked`, non-empty `preflight_mutants`, Mode A (`"standard"`) requires `candidates_evaluated` (`>= 2`) and `winning_candidate`, and Mode B (`"ultra"`) is mandatory when `// EVOLVE-BLOCK-START` or any algorithmic path from part 24 is touched and enforces non-empty `research`, `evolution`, and `holdout` (`regressed: false`, `kept` in `champion\|baseline`). Fails closed (exit 2) if the local evidence directory is missing or unreadable, except in clean-room Tier 3 CI (`MEANDERS_CI=1` / `--ci`, Gap 233) where R13 validates trailer format and `skipped*` ban while CI triggers Mode B checks on algorithmic paths and recomputes tests/coverage/mutation directly | commit |
| R14 Part 27 SSOT compliance | Enforces both checks owned by part 27 (`Readiness rule R14 specification`, ADR-0074, ADR-0086, ADR-0097 / Gap 234) across `docs/spec/*.md`, `docs/traceability/*.md`, and `docs/methods/*.md` (respecting `uses <setting> (owned by ...)` references in `docs/methods/`): (1) **No restated value:** fails when a non-owning file writes a backticked Part 27 setting followed in the same sentence or cell by a numeric literal with a unit or an explicit `default <val>`; (2) **No unowned setting:** fails when any spec file introduces a backticked setting matching `^[a-z][a-z0-9_]*\.[a-z][a-z0-9_.]*$` next to `default <val>` (R12 grammar) that is not registered in Part 27. Honors all Part 27 exemptions (fenced code blocks, Part 27 registry table, historical ADRs, `OWNER-DECISIONS.md`, non-setting tokens such as `llama.cpp` and naming patterns such as `module.feature`) | whole tree |

**Test cases** (`tools/hooks/tests/test-readiness.sh`, one fixture repository per
case, run by the `readiness-tests` hook and in Tier 2):

1. A clean tree passes in every mode.
2. R1: a row with five cells, a malformed ID, a duplicate ID and a descending
   ID each fail with their own message.
3. R2: an empty edge-case cell, `TBD` and `none` each fail; a withdrawn row passes.
4. R3: a part with an open question fails; `Open questions: none` passes.
5. R4: identical text fails; a near duplicate fails, then passes once listed in
   `overlaps-reviewed.md` with a reason.
6. R5: a Section cell with no matching heading fails.
7. R6: a draft or amended part fails when cited and passes when approved.
8. R7: a Java file without a `Spec:` trailer fails; a docs-only commit passes;
   an unknown ID, a withdrawn ID and an ID in a draft part each fail.
9. R8: a code file with no annotation fails; an annotation not in the trailer
   fails; a file with both passes.
10. R9: a cited ID with no test annotation fails; one in an existing test file
    passes; a test that the same change deletes or moves away does not count.
11. R10: a cited ID whose Code cell says `none yet` fails; an updated row
    passes, and the row must be staged in the same commit.
12. R11: a hook edit without `Owner-Approval:` fails; one naming a missing,
    proposed or agent-decided ADR fails; one naming an accepted owner ADR passes.
13. R12: the same setting with two defaults fails.
14. Fail closed: a missing `docs/traceability/` directory and an unreadable
    file exit 2 and block.
15. `--commit <sha>` gives the same verdict as `--message` for the same commit.
16. Speed: the staged mode finishes under 10 seconds on the full tree.
17. The script itself passes the Tier 1 rules (no Python, 400 lines, 80
    characters) and contains no secret or private detail (ADR-0019).
18. Method traceability (ADR-0082): a valid `docs/traceability/methods/M1-guardrails.md`
    file with `REQ-M1-001` passes alongside existing `REQ-01-001` spec files;
    a wrong family ID (`REQ-C1-001` inside `M1-guardrails.md`), a non-heading
    `Section` cell, a descending ID within a family, a duplicate ID across
    families, a missing paired family file in `docs/methods/`, and a method
    heading with no non-withdrawn row each fail; a withdrawn method row keeps
    its ID and passes R2 while not satisfying method-heading coverage.
19. R13 Foresight evidence (ADR-0070, ADR-0086, ADR-0097, ADR-0098, part 24):
    Mode A (`standard`) passes on a non-algorithmic commit with matching
    `tree_hash`, green tests, `mutation_score_pct >= 90` (`mutants_killed * 100
    >= 90 * non_equiv`), all claimed reviews `PASS`, non-empty `lessons_checked`
    and `preflight_mutants`, `>= 2` `candidates_evaluated`, and
    `winning_candidate`; `GanitEvolve: skipped (plumbing)`, malformed `run_id`
    (`..`), missing local record, stale `tree_hash`, failing tests, mutation
    score below 90 percent (`89%`), missing review verdict, empty
    lessons/preflight, fewer than 2 candidates in Mode A, missing local evidence
    dir (exit 2), and Mode A on an algorithmic path or `// EVOLVE-BLOCK-START`
    diff each fail; valid Mode B (`ultra`) passes, and clean-room Tier 3 CI
    (`MEANDERS_CI=1`) passes trailer checks without the local evidence dir.
20. R14 Part 27 SSOT compliance (ADR-0074, ADR-0086, part 27): a clean tree
    passes; restating `(default ...)` or a numeric literal with a unit next to
    a backticked Part 27 setting in a non-owning spec or traceability file
    fails R14; introducing an unregistered backticked `a.b` setting next to
    `default <val>` in a spec file fails R14; fenced code blocks,
    `OWNER-DECISIONS.md`, Part 27's registry table, owning parts, and
    non-setting tokens (`llama.cpp`, `module.feature`) pass.
21. Hook & skill upgrades (ADR-0086, ADR-0088): `check-staged.sh` rejects a
    301-line `.java`/`.ts`/`.tsx`/`.php` class while allowing a 300-line class
    and a 400-line `.sh` script; `check-commit-msg.sh` rejects
    `GanitEvolve: skipped (plumbing)` and requires `GanitEvolve: <run-id>` on
    `tools/hooks/**/*.sh` (excluding `tools/hooks/tests/*`);
    `review-receipt.sh` maps `pipeline/*` to `container-deploy` and verifies
    genuine reverts on pipeline `Revert "` commits; `common.sh` includes
    `pipeline/*` in R7 code paths, `.kts` (`//`) in R8 markers, and honors
    `MEANDERS_AMEND=1` alongside `READINESS_AMEND=1`; `lefthook.yml` covers the
    full `tools/hooks/tests/run-all.sh` suite via its disjoint `non-readiness`
    and `readiness` entries (REQ-23-101) and scopes `Thread.sleep` checks to
    test files and `@SuppressWarnings` checks to unapproved suppressions;
    `GATE_VERSION` adds `0.6.0`.
22. Tenth core review (`maintainability-review`), 70-family `FAM_RE`,
    version-aware `verify-commit`, and shell mutation harness (ADR-0095):
    `review-receipt.sh required` includes all 10 core skills (adding
    `maintainability`) on both code and docs commits; `check-commit-msg.sh`
    rejects commits missing `maintainability` in `Reviews:` or receipt;
    `verify-commit` accepts historical `commit@0.6.0` commits with 9 core
    skills while requiring all 10 on `commit@0.7.0`+; `common.sh` `FAM_RE`
    accepts `L21`–`L30` and `M6`–`M20` while rejecting `L31` and `M21`;
    `tools/hooks/tests/mutate-hooks.sh` runs deterministic shell mutation
    checks across `tools/hooks/**/*.sh` (enforcing `>= 90` percent per ADR-0098
    in `GATE_VERSION` `0.8.0`); `GATE_VERSION` adds `0.7.0` and `0.8.0`
    (ADR-0097, ADR-0098); and in Stage B0.5 the isolated Linux-user
    receipt-registrar daemon guards against accidental local skips while Tier 3
    CI recomputation remains the security boundary (Gap 183 / #87, Gap 253).
23. Pre-coding hook hardening and 90 percent mutation bar (ADR-0097, ADR-0098,
    Gaps 233–234): `rules-r13.sh` supports `MEANDERS_CI=1` / `--ci` clean-room
    CI validation and enforces `mutation_score_pct >= 90` (with historical
    `0.6.0`/`0.7.0` compatibility); `common.sh` and `review-receipt.sh` cover
    `compose/*`, `contracts/*`, and `*libs.versions.toml` (with `#` marker for
    `*.toml`); `rules-r14.sh` scans `docs/methods/`; `check-staged.sh` allows
    400 lines on non-class `pipeline/*.ts` scripts and container `tmpfs` `/tmp`
    settings inside `compose/*.yml` and `Dockerfile*`.
24. Global zero-exception heavy-run blocking (`GATE_VERSION` `0.9.0`,
    ADR-0100): `tools/hooks/check-heavy-gate.sh` (invoked in `lefthook.yml`
    `pre-commit`, `commit-msg`, `pre-push`, plus `check-staged.sh`,
    `check-commit-msg.sh`, `check-push.sh`, and Tier 3 Dagger CI) passes when
    no state file exists and `MEANDERS_HEAVY_REQUIRE_STATE` is not `1`
    (pre-runtime Stages `B0`–`B3`), fails closed when
    `MEANDERS_HEAVY_REQUIRE_STATE=1` and the file is missing, fails closed on
    malformed JSON or invalid field types, passes when `status == "PASS"` AND
    `open_faults == 0` AND `unreviewed_findings == 0`, blocks ALL commits,
    pushes, and releases (zero exemptions, including `fix` and `Revert`) when
    `status != "PASS"` OR `open_faults > 0` OR `unreviewed_findings > 0`, and
    allows bypass only when an explicit unexpired `owner_override` (`owner`,
    `reason`, future UTC `expires_at`) is present.
25. `GATE_VERSION` `0.10.0` core review, Meta Infer, auto-sync, and AWS
    CodeBuild reporting (`ADR-0104`, `ADR-0107`): `review-receipt.sh required`
    includes `jit-tests` as the eleventh core review (31 skill directories
    total) while `verify-commit` accepts `commit@0.6.0` (9 core),
    `commit@0.7.0`–`0.9.0` (10 core), and `commit@0.10.0+` (11 core);
    `tools/hooks/check-infer-racerd.sh` extracts `printInferCompileClasspath`
    and runs Meta Infer `v1.3.0` (`Pulse` + `RacerD`) on Java/Gradle changes;
    `tools/hooks/auto-sync-github.sh` fast-forward syncs `main` +
    `--follow-tags` on `post-commit` and `--release <tag>`; and
    `tools/ci/run-codebuild-gate.sh` enforces the test-execution SLA
    (`gates.block.hard_cap_seconds`, part 15), hung-test stall killer
    (`codebuild.stall_kill_minutes`, part 4), `BLOCK_BUDGET_EXCEEDED` and full
    defect-capture reporting, `INT`/`TERM`/`EXIT` `aws codebuild stop-build`,
    and four-sink redacted reporting (`aegis`, pre-`B4` spool `defects.jsonl`,
    `[P0]` issue, and `status.json`).

**Comment syntax for R8.** `// REQ: ...` in `.java`, `.ts`, `.tsx`, `.php`, `.gradle`, and `.kts`; `/* REQ: ... */` in `.css`; `-- REQ: ...` in `.sql`; `# REQ: ...` in `.sh`, `.yml`, `.yaml`, `.toml`, `.rego`, `Dockerfile*` and `GATE_VERSION`. A file type that is not in this list has no annotation and is exempt from R8, but R7 still applies to it. A new annotated type needs a new row here (a hook-owned change under R11).

**What counts as code for R7.** A staged path under `src/`, `backend/`, `frontend/`, `xenforo/`, `pipeline/`, `compose/`, `contracts/`, `tools/`, `.claude/`, `.github/`, `.githooks/`, or any file whose name contains `lefthook` in any case and ends in `.yml`, `.yaml`, `.toml` or `.json` or has no extension (any depth, so `lefthook.yml`, `lefthook-local.toml`, `lefthook.json`, `.lefthook.toml` and `.config/lefthook.json` count; nothing under `docs/` and no Markdown file does, so `docs/lefthook-guide.md` is documentation), `Dockerfile*`, `docker-compose*`, `build.gradle*`, `settings.gradle*`, `*libs.versions.toml`, `package.json`, `composer.json`, or ending in `.java`, `.ts`, `.tsx`, `.php`, `.css`, `.sql`, `.sh`, `.rego`. It is a superset of the paths that `tools/hooks/check-commit-msg.sh` treats as code-bearing. Documentation (`docs/`, `reference/`, root Markdown) is not code. Build files with no comment syntax (`package.json`, `composer.json`) need R7 only; `.gradle` and `.kts` use `//`, `.toml`, `.rego`, and `Dockerfile*` use `#`.

**Baseline and exemptions.** `tools/hooks/readiness/BASELINE` holds the commit that R7 to R11 start from. `--commit` skips that commit and its ancestors, so old history is not judged; R13 on `--commit` additionally grandfathers historical commits whose `Gates-Passed:` trailer precedes `0.6.0`. `--all` runs the tree rules R1 to R6, R12, and R14 only, so the baseline does not apply to it. A merge commit by a pipeline author is exempt, as in the existing hooks; a revert commit by a pipeline author is exempt only when it is a genuine revert (below), otherwise it is judged as an ordinary commit. A revert commit by anyone else takes its `Spec:` IDs from the commit named in `This reverts commit <sha>` (R7); when that commit carries no `Spec:` trailer (any commit before the baseline, or a revert itself), the revert's own single `Spec:` trailer is used and R7 applies to it. It is exempt from R8, R9 and R10 (a revert may put `none yet` back in a Code cell and may remove a test), and still needs `Owner-Approval:` when it touches hook or skill files (R11).

**Edge cases.**

* A change that spans several parts cites IDs from each part and each must pass.
* A requirement withdrawn in the same commit that cites it fails (R7).
* IDs inside code comments that are not annotations (for example in prose) do
  not count: only the exact comment form `REQ: REQ-xx-nnn` does.
* Windows line endings in a traceability file are stripped before parsing.
* A table cell that holds a pipe inside backticks is escaped as `\|`, and a row
  that splits into the wrong number of cells fails R1.
* Renamed or moved traceability files keep their IDs; R1 checks uniqueness over
  the whole tree.
* Merge and revert commits follow the exemptions above, and a conflicting
  automatic revert stops (part 15).
* Generated files (lock files, build output) are not code for R7 and R8 and
  are listed in `tools/hooks/readiness/ignore.txt`; the list is a hook file
  and falls under R11.
* The check never prints row text that could carry private details; it prints
  IDs and file names only (ADR-0019).
* R13 edge cases: missing or unreadable `${MEANDERS_EVIDENCE_DIR}` exits 2
  fail-closed in local mode (clean-room Tier 3 CI uses `MEANDERS_CI=1` / `--ci`,
  Gap 233); `run_id` containing `..` or `/` fails F1; mixing a
  non-algorithmic file with an algorithmic path or `// EVOLVE-BLOCK-START`
  requires Mode B (`"ultra"`); commits touching only `tools/hooks/tests/*` stay
  under R7–R11 without requiring `GanitEvolve:`; historical commits predating
  `GATE_VERSION` `0.6.0` are grandfathered on `--commit`, and historical
  `0.6.0`/`0.7.0` records carrying `surviving_mutants: 0` remain valid
  (ADR-0098).
* R14 edge cases: fenced code blocks, example payloads, historical ADRs,
  `OWNER-DECISIONS.md`, Part 27's own registry table, each setting's owning
  spec/traceability pair, and non-setting tokens (`llama.cpp`,
  `module.feature`) are exempt; prose mentioning a setting without a numeric
  value/unit or `default <val>` passes.
* Hook-upgrade edge cases (ADR-0086, ADR-0088): `Thread.sleep` anti-cheating
  check applies to test files only so legitimate backoff/retry helpers in
  production code are not false-positived; `@SuppressWarnings` check flags
  unapproved suppressions while allowing documented/approved forms; forged
  pipeline `Revert "` commits that add extra files or alter content fail both
  readiness and review-receipt checks.
* Heavy-run global blocking edge cases (ADR-0100, `GATE_VERSION` `0.9.0`):
  missing `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}`
  passes during pre-runtime Stages `B0`–`B3` unless
  `MEANDERS_HEAVY_REQUIRE_STATE=1` (which fails closed); malformed JSON,
  missing required keys, negative or non-integer `open_faults` /
  `unreviewed_findings`, or an expired / empty-reason / malformed
  `owner_override` all fail closed; fixing locally in the working tree and
  re-running the heavy job green flips `status.json` back to `PASS` (`0`/`0`)
  and immediately unblocks commit and push without deadlock.

**Hook changes (need the owner's approval, R11 applies to them).**

1. `lefthook.yml`: a `readiness-staged` command in `pre-commit` running
   `tools/hooks/check-readiness.sh --staged`, a `readiness-message` command
   in `commit-msg` running `tools/hooks/check-readiness.sh --message {1}`,
   the hook test suite split with zero overlap between `hook-tests`
   (`bash tools/hooks/tests/run-all.sh non-readiness`) and `readiness-tests`
   (`tools/hooks/tests/run-all.sh readiness`) whenever hook files change
   (ADR-0086 full-suite coverage preserved; disjoint parallel split per
   REQ-23-101 under `Owner-Approval: ADR-0107`; plain
   `bash tools/hooks/tests/run-all.sh` runs every script in parallel), and
   narrowed anti-cheating
   checks (`Thread.sleep` scoped to test files; `@SuppressWarnings` scoped to
   unapproved suppressions; ADR-0069, ADR-0086).
2. `tools/hooks/check-push.sh`: run `--commit <sha>` for each outgoing commit
   and `--all` once per push.
3. `tools/hooks/GATE_VERSION`: `0.4.0` (ADR-0042), `0.5.0` (ADR-0085),
   `0.6.0` (ADR-0086), `0.7.0` (ADR-0095), `0.8.0` (ADR-0097, ADR-0098),
   `0.9.0` (ADR-0100), and `0.10.0` (ADR-0104).
4. `tools/hooks/check-commit-msg.sh`: enforces ADR-0085 review receipts (`10`
   core reviews including `maintainability` in `0.7.0`–`0.9.0`, ADR-0095; `11`
   adding `jit-tests` in `0.10.0+`, ADR-0104), rejects
   `GanitEvolve: skipped (plumbing)`, requires `GanitEvolve: <run-id>` on
   `*.java`, `*.ts`, `*.tsx`, `*.php`, and `tools/hooks/**/*.sh` (excluding
   `tools/hooks/tests/*`), and verifies genuine reverts on pipeline `Revert "`
   commits (ADR-0086).
5. `tools/hooks/check-staged.sh`: enforces `<= 300` lines for class files
   (`*.java`, `*.ts`, `*.tsx`, `*.php`) and `<= 400` lines for non-class
   scripts including `pipeline/*.ts` Dagger scripts (ADR-0069, ADR-0086,
   ADR-0097 / Gap 234), and exempts container-only `tmpfs` `/tmp` mounts inside
   `compose/*.yml` and `Dockerfile*`.
6. `tools/hooks/readiness/common.sh`, `tools/hooks/readiness/rules-r13.sh`,
   `tools/hooks/readiness/rules-r14.sh`, and `tools/hooks/review-receipt.sh`:
   add `pipeline/*`, `compose/*`, `contracts/*`, and `*libs.versions.toml` to
   R7 code paths and `container-deploy` / `api-contract` /
   `supply-chain-license` domain reviews (ADR-0088, ADR-0097 / Gap 234), expand
   `FAM_RE` to 70 method families (`C1`–`C20`, `L1`–`L30`, `M1`–`M20`,
   ADR-0091/ADR-0095), add `maintainability` to `CORE`, make `verify-commit`
   inspect `Gates-Passed: commit@<ver>` for the `0.6.0 -> 0.7.0+` transition
   (ADR-0095), add `.kts` (`// REQ:`) and `.toml` (`# REQ:`) to R8 markers,
   support `MEANDERS_CI=1` / `--ci` and `>= 90` percent mutation in
   `rules-r13.sh` (ADR-0097, ADR-0098), extend `rules-r14.sh` across
   `docs/methods/` (Gap 234), honor `MEANDERS_AMEND=1` alongside
   `READINESS_AMEND=1`, and verify genuine reverts on pipeline `Revert "`
   commits (ADR-0086).
7. `.claude/skills/*`: add `.claude/skills/maintainability-review/SKILL.md`
   (tenth mandatory core review covering the 14 clean-code principles plus
   readability, scalability/extendability, and easy rollback; `Owner-Approval:
   ADR-0095`); update `ganitevolve/SKILL.md` to `{DATA_ROOT}`, 300 lines/class,
   Mode A / Mode B zero-skip rules, and `>= 90` percent mutation score
   (ADR-0098); update `code-review/SKILL.md` to 300 lines/class; add the
   explicit runtime errors and crash paths checklist to both
   `code-review/SKILL.md` and `qa-review/SKILL.md` (`Owner-Approval:
   ADR-0109`); add the explicit test fixtures checklist (hermetic, realistic
   and schema-aligned, deterministic, redacted) to `tdd-review/SKILL.md`
   (`Owner-Approval: ADR-0110`); add ADR-0085 receipt recording guidance across
   review skills.
8. `tools/hooks/tests/mutate-hooks.sh`: deterministic shell mutation harness
   enforcing `>= 90` percent integer kill ratio (`killed * 100 >= 90 * total`,
   matching `gates.mutation.min_score` in part 15) across `tools/hooks/**/*.sh`
   for `R13` (ADR-0095, ADR-0098, Gap 207 / #111).
9. Receipt-registrar isolation (Gap 183 / #87, Gap 253 / ADR-0097): in Stage
   B0.5 host hardening, local review-receipt signing moves behind a dedicated
   Linux-user socket daemon as an honest-skip local guardrail while Tier 3 CI
   recomputation remains the authoritative security boundary.
10. When Aegis is down or does not exist yet, the script prints its failures
    locally and still fails the check for the rule that failed; it never fails
    because it could not report to Aegis.
11. `tools/hooks/check-heavy-gate.sh`, `lefthook.yml`, `check-staged.sh`,
    `check-commit-msg.sh` (before any pipeline `Revert`/`Merge` exemption),
    `check-push.sh`, and `GATE_VERSION` `0.9.0` (`Owner-Approval: ADR-0100`):
    enforce global zero-exception commit, push, and release blocking against
    `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}`
    (with optional `MEANDERS_HEAVY_REQUIRE_STATE=1` fail-closed missing-file
    enforcement and `MEANDERS_NOW_UTC` deterministic UTC test clock) whenever
    any heavy run fails or leaves `open_faults > 0`, `unreviewed_findings > 0`,
    or non-empty `fault_ids` without a valid unexpired `owner_override`.
12. `.claude/skills/jit-tests-review/SKILL.md`, `review-receipt.sh`,
    `check-commit-msg.sh`, `rules-r13.sh`, `lefthook.yml`, and `GATE_VERSION`
    `0.10.0` (`Owner-Approval: ADR-0104`): add `jit-tests` as the eleventh
    mandatory core review (`31` skill directories total) while preserving
    `<= 0.6.0` (9-core) and `0.7.0`–`0.9.0` (10-core) compatibility during
    `verify-commit` and `rules-r13.sh`.
13. `tools/hooks/check-infer-racerd.sh` and `lefthook.yml` (`Owner-Approval:
    ADR-0104`): wire Meta Infer `v1.3.0` (`Pulse` + `RacerD`) via Gradle
    `printInferCompileClasspath` into `pre-commit` (when Java/Gradle files are
    staged) and `pre-push`.
14. `tools/hooks/auto-sync-github.sh` and `lefthook.yml` (`Owner-Approval:
    ADR-0104`): wire `post-commit` and `--release <tag>` fast-forward sync of
    `main` + `--follow-tags` (stopping idle Gradle daemons, skipping safely on
    `MEANDERS_AUTO_SYNC=0`, CI, rebase/merge/cherry-pick, or non-`main`
    worktrees, and failing loudly on divergence).

**Implementation reading (ADR-0042, amended by ADR-0086).** The implementation reads the rules like this, and a change to any item starts with a change here.

* `overlaps-reviewed.md` (in `docs/traceability/`) is a table `| First row | Second row | Reason |` with two requirement IDs, in either order, and a non-empty reason. It never excuses identical text.
* `BASELINE`, `ignore.txt` and the pipeline-author list are read from the hook directory next to the script. The tree rules read the index.
* R8 applies to staged files that count as code for R7, are not on the ignore list and have a type in the comment table. A file such as `docs/x.yaml` is exempt. One ID per annotation comment.
* More than one `Spec:` trailer fails R7. Extension rules apply anywhere in the tree (`docs/x.sh` is code, Markdown is not). Deleting a code file is a code change.
* The R9 test path `src/test/*` matches from the repository root. The other test patterns match below the root.
* The comparison of an ADR with its commit history for R11 (Tier 3) is not implemented yet. The check of the `Owner-Approval:` trailer is.
* R12 is literal: `default : 5` (a colon after the word) reads the value `:`, because the value is the next token of the allowed characters after the spaces; the value is the next token after `default`, so prose such as "default is 5" reads as the value `is`. The tree has no conflict under this reading, and prose should not use `default` next to a backticked setting.
* `hook-tests` (`bash tools/hooks/tests/run-all.sh non-readiness`) and `readiness-tests` (`tools/hooks/tests/run-all.sh readiness`) in `lefthook.yml` execute as disjoint halves with zero duplicate execution whenever hook files change (each parallelizing its own subset internally via `run-all.sh` within the host worker cap), together covering the entire hook test suite (blocking hook, readiness R1–R14, review receipts, push SHA-256, `check-staged.sh`, `check-commit-msg.sh`, heavy gate, privacy encoding, isolation, and parallel runner; ADR-0086, REQ-23-101). Plain `bash tools/hooks/tests/run-all.sh` still runs every script in parallel.
* `--staged` runs R1 to R6 only. R12 and R14 run in `--all`. R13 runs in `--message` and `--commit`.
* `--all` reads the index, like `--staged`. `check-push.sh` runs it once per push, so the pre-push check judges the index of the repository where the push runs, not the pushed commits. The commits themselves are judged by `--commit`. This limit stays; Tier 3 on the pushed commits is the backstop.
* A commit is a revert only when its subject starts with `Revert "` and its message has a line `This reverts commit <sha>`. A `Revert "` subject without that line fails R7 with its own message and is then judged as an ordinary commit. The line on any other subject is ordinary text: the commit is judged as an ordinary commit with its own `Spec:` trailer, and R8 to R10 apply. The revert exemption from R8 to R10 also needs a genuine revert: every changed path of the commit is among the paths touched by the reverted commit, and every path touched by the reverted commit has, in the commit, the same content as in the parent of the reverted commit (a deleted path is absent). A commit that adds another file, or restores only some of the paths, is judged as an ordinary commit and carries its own `Spec:` trailer.
* A merge exemption needs a real merge (two parents, or a merge in progress) and a subject that starts with `Merge `. A pipeline-author commit with a `Merge ` subject that is not a merge is judged normally.
* Paths are read NUL-separated (`-z`), so names with a tab, newline, quote or backslash are judged like any other path. A name with a tab or newline inside `docs/spec` or `docs/traceability` stops the check (exit 2). Printed file names show such characters as `?`.
* Path rules (R7 code, R11 hook files, the comment type of R8, test paths of R9, the ignore list) compare the lower-case path, as `check-commit-msg.sh` does: `Foo.JAVA`, `a.Sql` and `X.TS` are code.
* Ignore patterns are anchored to the repository root and to the module roots `backend/`, `frontend/`, `xenforo/` and `tools/` (for example `backend/build/*`). A directory named `target` deeper in a source tree is not ignored.
* An amend is judged against the parent of the commit that it replaces (`HEAD^`, or the empty tree for a root commit), because the new commit takes that place. The commit-msg hook finds an amend by looking at the nearest parent process that is a `git commit` working in this repository and reading all of its arguments, skipping only the value that follows `-m`, `--message`, `-F`, `--file` or a short cluster that ends in `m` or `F`, so `git commit -m x --amend` is an amend and a message text is never read as an option; an argument `--amend` or an abbreviation of it (`--am`, `--ame`, `--amen`) counts. Either `MEANDERS_AMEND=1` or `READINESS_AMEND=1` forces the amend reading (unifying amend handling across readiness and review receipts; ADR-0086). A fixed-up amended code commit with its updated row passes R10, and an amend that changes only the message is judged on the full change against `HEAD^`. Without the detection an amend that changes only the message would pass as a documentation-only commit, so Tier 3 (`--commit`) stays the backstop.

**Known limits.** The check proves that the paper trail exists and agrees with
itself. It cannot prove that a test is a good test or that an ADR was typed by
the owner. Reviews (part 17) and the adversarial review stay in force. Hooks
cannot stop an agent from editing hook files, so Tier 3 (part 15) is the
backstop: it runs the same script on the pushed commits from the pipeline.
The annotation marker (the comment opener of R8 and R9) is accepted anywhere
on a line, not only at its start. Amend detection reads `/proc`; without it
the commit counts as not an amend, and Tier 3 is the backstop.

**Rollout.** The owner approves this section and the hook changes first, in an ADR
(ADR-0042, accepted). Part 23 then becomes `Approved`. Only then
does the first code commit cite REQ-23-063 to REQ-23-070 under R7 and R11, with
its tests first. The script is not run on itself before that approval, and
until the hooks are installed the spec-compliance review checks these rules by
hand. The baseline is the commit that accepts ADR-0042, which exists before the
installing commit, so the file records a commit that already exists.

### Review receipts and CI backstop specification (ADR-0085)

This section specifies the diff-bound review receipt system, its commit and push
hooks, and the Tier 3 Dagger CI backstop defined in ADR-0085 (amending ADR-0039
in part). No hook, skill or script is changed until the owner accepts ADR-0085
and approves the hook edit (ADR-0031, R11).

**Components and constraints.**

* `tools/hooks/review-receipt.sh` is a bash, awk, grep and sed helper (no
  Python, at most 400 lines, 80 characters per line; ADR-0069) providing four
  subcommands: `key`, `required`, `init`/`record`, and `verify-commit`.
* `tools/hooks/check-commit-msg.sh` calls `review-receipt.sh` to enforce the
  receipt on every non-exempt commit and write the trailers.
* `tools/hooks/check-push.sh` calls `review-receipt.sh verify-commit` on every
  non-exempt outgoing commit.
* The Tier 3 Dagger pipeline (ADR-0033, GitHub Actions) calls the same
  `review-receipt.sh verify-commit` on every newly pushed commit on `main`.
* `tools/hooks/GATE_VERSION` added `0.5.0` as the active version under ADR-0085
  (later bumped through `0.6.0`–`0.9.0` under ADR-0086, ADR-0095, ADR-0097,
  ADR-0098, and ADR-0100, and `0.10.0` under ADR-0104) while keeping prior
  accepted versions for historical commits.

**Patch key (`review-receipt.sh key`).**

* Base commit: `HEAD` for a normal staged commit; `HEAD^` when `MEANDERS_AMEND=1`
  is set (or the empty tree `git hash-object -t tree /dev/null` when amending a
  root commit that has no `HEAD^`, or on an initial root commit with no `HEAD`).
  For an existing commit `<sha>`, the base is `<sha>^1` (or the empty tree when
  `<sha>` is a root commit).
* Text patch ID: `git diff --cached -U0 --full-index <base> | git patch-id --stable | awk '{print $1}'`
  (or `git diff -U0 --full-index <base> <sha>` for an existing commit).
  `--full-index` keeps binary `index` headers invariant to `core.abbrev`
  differences between local and CI clones.
* Non-text suffix: from `git diff --raw --no-abbrev` (with `--cached` for staged
  changes), select entries that carry non-text changes (binary files, mode-only
  changes, empty new files, or pure `R100` renames), format each as
  `<status> <new_mode> <new_blob> <path>`, sort with `LC_ALL=C sort`, and take
  the first 12 hex characters of its SHA-256 hash.
* Combined key:
  * Both empty: empty key (rejected as an empty diff).
  * Text patch ID only: `<patch-id>`.
  * Non-text suffix only: `nontext-<12-hex>`.
  * Both present: `<patch-id>-<12-hex>`.
* Whitespace-only edits after review keep the patch ID (`git patch-id --stable`
  ignores whitespace); this is accepted by ADR-0085.

**Required skill set (`review-receipt.sh required`).**

* Always required: all mandatory core skills in the active `GATE_VERSION`
  (10 core skills in `0.7.0`–`0.9.0` per ADR-0095; 11 core skills adding
  `jit-tests` before `adversarial` from `0.10.0` onward per ADR-0104) plus
  the 2 always-required domain skills (`privacy-redaction`, `aegis-lessons`).
  Commits stamped `Gates-Passed: commit@0.6.0` or earlier remain verified
  against the 9-skill pre-`0.7.0` core set, and commits stamped
  `Gates-Passed: commit@0.7.0` through `commit@0.9.0` remain verified against
  the 10-skill core set during `verify-commit` (ADR-0095, ADR-0104).
* Path-triggered domain skills: the ADR-0039 path matrix evaluated over
  NUL-separated, lower-cased changed paths, extended with `pipeline/*` and
  `compose/*` -> `container-deploy`, `contracts/*` -> `api-contract`, and
  `*libs.versions.toml` -> `supply-chain-license` (ADR-0086, ADR-0088, ADR-0097
  / Gap 234).
* Unmatched code file amendment (ADR-0085): any `*.java`, `*.ts`, `*.tsx` or
  `*.php` file that triggers no domain skill through the ADR-0039 matrix (for
  example a `*.ts` file outside `src/`, `backend/` and `frontend/`) adds
  `spec-compliance` and `api-contract`.
* `ganitevolve` stays outside the receipt skill set and follows zero-skip
  ADR-0086 (Mode A Standard Evolution / Mode B Full Ultra Evolution, enforced
  by R13).
* Short skill names map deterministically to `.claude/skills/<dir>/SKILL.md`
  (`docs` maps to `documentation-review`; every other short name `<x>` maps to
  `<x>-review`). Missing `SKILL.md` fails closed.

**Receipt schema and storage (`review-receipt.sh init` / `record`).**

* Directory: `${MEANDERS_RECEIPT_DIR:-/srv/data/meanders/review-receipts}`
  (always on `/srv/data`, outside the repository). Missing or unreadable
  directory fails closed.
* File path: `<receipt-dir>/<patch-key>.receipt`.
* Fixed allowlist line-oriented format (no JSON parser or Python required):
  * `schema=1`
  * `patch_key=<patch-key>`
  * `author_session=<id>` (matches `^[A-Za-z0-9._-]{1,64}$`)
  * One line per skill: `skill=<name>|<64-hex-sha256>|<PASS|FAIL>|<session-id>`
* Holds no secrets, owner details, free-form prose or Aegis data (ADR-0019,
  ADR-0030). Any unknown key, malformed line, or missing header fails closed.
* `init` reads `--author-session <id>` or `MEANDERS_AUTHOR_SESSION` and writes
  the header for the current staged patch key. `record` takes `--skill <name>`,
  `--verdict <PASS|FAIL>`, and `--session <id>`, hashes the current `SKILL.md`
  with `sha256sum`, and writes or replaces that skill's line in the receipt.

**Commit gate (`check-commit-msg.sh`).**

* Runs after all pre-commit hooks finish re-staging files; `commit -a` and
  `--only` use the index seen by the hook.
* Pipeline Revert and Merge commits keep the ADR-0039 exemption only when they
  are genuine reverts (matching reverted paths and parent content, identical to
  the readiness check) or real two-parent merges (ADR-0086). Non-pipeline merge
  commits are not exempt and require a receipt over their first-parent diff.
* Without `MEANDERS_AMEND=1`, the hook diffs against `HEAD` (or empty tree for
  a root commit) and fails closed on amend rather than guessing.
* Verifies: (1) non-empty patch key, (2) readable, schema-valid receipt for that
  patch key, (3) every required core and domain skill is present with `PASS`,
  (4) every recorded `SKILL.md` SHA-256 equals the current file, (5) the
  `adversarial` session ID is non-empty and differs from `author_session`, (6)
  from `GATE_VERSION` `0.10.0` onward (hook enforcement updated under
  `Owner-Approval: ADR-0109`, superseding `ADR-0108`'s 3-session floor and
  `ADR-0105`'s 5-session floor), `review-receipt.sh verify-staged` and
  `check-commit-msg.sh` require at least `2` distinct session IDs across
  `author_session` and path-required recorded `skill=` lines
  (`process.min_subagents_per_task`, part 17) so Gemini, Claude Code, and Codex
  cannot commit with fewer than two distinct sessions (checking the session
  floor before the `adversarial` session check so single-session receipts fail
  with `receipt requires >= 2 distinct sessions (got 1)`, padding with
  unrequired skills in the receipt or `Domain-Reviews:` does not count,
  `adversarial` remains distinct from `author_session`, concurrent running
  subagents stay within `process.max_concurrent_subagents` in part 17 by
  running additional reviewers sequentially one at a time, and `verify-commit`
  keeps historical `0.1.0`–`0.9.0` compatibility), and (7) the commit message's
  `Reviews:` and `Domain-Reviews:` lines match the required skills in the
  receipt.
* Strips any existing `Review-Receipt:` and `Review-Skills:` lines from the
  message (never trusting stale or hand-typed values) and appends one fresh pair
  in the same trailer paragraph as `Gates-Passed:`:
  * `Review-Receipt: <patch-key>`
  * `Review-Skills: <skill>:<first-12-hex-sha256>,...` (sorted by skill name).

**Push gate (`check-push.sh`) and Tier 3 CI backstop.**

* `review-receipt.sh verify-commit <sha>` recomputes the commit's patch key
  against `<sha>^1` (or empty tree for a root commit) and its required skills
  from its paths.
* Pipeline Revert and Merge commits keep the ADR-0039 exemption at push and CI
  only when they are genuine reverts (same paths and parent content as the
  reverted commit) or real two-parent merges (ADR-0086).
* Rejects if the diff is empty, `Review-Receipt:` is missing or does not match
  the recomputed patch key, or `Review-Skills:` is missing any required skill
  name. CI and push check skill names only (not `SKILL.md` hashes), so an
  upstream edit to a `SKILL.md` never fails a conflict-free rebased commit.
* On failure in Tier 3 Dagger CI, the pipeline logs and counts the failure and
  opens a P0 issue (ADR-0032); pushed history is never rewritten.
* Residual risk (ADR-0085): without local signing, a bad-faith agent could
  hand-type consistent trailers and pass push and CI. CI detects honest
  omission and inconsistent trailers, not forged verdicts.

**Transition rule.** Unpushed commits created before the hook change carry no
`Review-Receipt:` trailer and fail `check-push.sh`. Push any pending commits
before installing the updated hook, or generate receipts for them before push.

**Test cases (ADR-0085).**

1. Valid receipt with every required skill `PASS`: commit succeeds and both
   trailers are added in the `Gates-Passed` paragraph.
2. Missing receipt: commit fails, naming missing skills.
3. Changed line edited after review: patch key changes, commit fails.
4. Any required skill with verdict `FAIL`: commit fails.
5. `SKILL.md` edited after receipt recorded: hash mismatch, commit fails.
6. `adversarial` session ID equals `author_session`: commit fails.
7. `Review-Receipt` trailer differs from commit patch key: push fails.
8. Docs-only commit touching `docs/methods/*` requires `privacy-redaction`,
   `aegis-lessons`, `clean-room-ip` and `policy-guardrail`.
9. `*.java` file requires the three ADR-0039 Java skills plus always-required.
10. CI: commit whose `Review-Skills` omits a path-required skill fails and
    triggers P0 reporting.
11. Conflict-free rebase onto upstream commit that edited a `SKILL.md` passes
    push and CI (skill names checked, not hashes).
12. Conflict-free `git pull --rebase` onto upstream edits near changed lines
    keeps the zero-context patch key valid and push passes.
13. `MEANDERS_AMEND=1 git commit --amend` changing only the message keeps the
    patch key against `HEAD^` (or empty tree for root) and passes; amending
    without `MEANDERS_AMEND=1` fails closed.
14. `Reviews:` or `Domain-Reviews:` disagrees with receipt: commit fails.
15. `MEANDERS_AMEND=1 git commit --amend` changing the diff computes the key
    against `HEAD^` (or empty tree for root), replaces old trailers, and push
    and CI pass.
16. Message with stale or duplicate `Review-Receipt` or `Review-Skills` lines
    ends with one clean pair.
17. Hand-typed `Review-Receipt` with no receipt file: commit fails.
18. `*.ts` file outside `src/`, `backend/` and `frontend/` requires
    `spec-compliance` and `api-contract`.
19. Binary-only, empty-file, mode-only, or pure-rename commit gets a
    deterministic non-empty key (`--full-index` + `--raw --no-abbrev` suffix)
    invariant to `core.abbrev` and passes with a receipt.
20. Non-pipeline merge commit with a receipt over its first-parent diff passes;
    without a receipt it fails.
21. `GATE_VERSION` `0.10.0+` receipt with `< 2` distinct session IDs across
    `author_session` and path-required recorded `skill=` lines (for example `1`
    distinct session, even when padded with an unrequired skill in the receipt
    or `Domain-Reviews:`) fails `check-commit-msg.sh` with
    `receipt requires >= 2 distinct sessions (got 1)`, while `>= 2` distinct
    session IDs (including `2` and `3`) passes with `adversarial` !=
    `author_session`, empty `GATE_VERSION` fails closed, and historical
    `0.6.0`–`0.9.0` commits remain valid under `verify-commit` (REQ-23-096,
    ADR-0105, ADR-0108, ADR-0109).

**Edge cases (ADR-0085).**

1. Empty staged diff (including `--allow-empty`): empty patch key, rejected at
   commit, push, and CI (except exempt pipeline Revert/Merge). Root commits
   diff against the empty tree.
2. Rebase resolving a conflict changes changed lines and patch key, requiring
   a fresh review.
3. Pipeline Revert and Merge commits keep the exemption at commit, push and CI.
4. Missing `SKILL.md` or newly added skill after receipt creation: commit
   rejects as stale.
5. Missing or unreadable receipt directory, or malformed receipt line: fails
   closed.
6. Hand-edited local receipt: commit hook accepts it; CI patch-key and
   skill-name recompute is the backstop (stated residual risk).
7. Identical changed lines in two commits share a patch key (accepted).
8. Whitespace-only edit after review keeps the patch ID (accepted).
9. `commit -a` and `--only` use the hook's staged index.
10. Binary-only, empty-file, mode-only, or pure-rename commit produces a
    deterministic non-empty key invariant to `core.abbrev`.
11. Pre-hook unpushed commits lack trailers and fail push until pushed before
    activation or reviewed.
12. `GATE_VERSION` `0.10.0+` receipt with only `1` distinct session ID across
    required skills (even when padded with unrequired skills in the receipt or
    `Domain-Reviews:`) fails closed with
    `receipt requires >= 2 distinct sessions (got 1)`, as does an empty
    `GATE_VERSION`; a multi-session receipt where `adversarial` reuses
    `author_session` is still rejected; and running additional reviewers
    sequentially within `process.max_concurrent_subagents` (part 17) keeps all
    mandatory core and domain reviews passing without skipping any skill
    (REQ-23-096, ADR-0108, ADR-0109).

### Hook test git-environment isolation (ADR-0106)

In plain words: hook tests build fake repositories. They must never act on the
real one, even when git hands them hidden repository settings (environment
variables) the way it does inside a linked worktree.

* **Clean start (`REQ-23-097`).** `tools/hooks/tests/run-all.sh`, every hook
  test script and every readiness fixture helper clear `GIT_DIR`,
  `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_PREFIX`, `GIT_COMMON_DIR`,
  `GIT_OBJECT_DIRECTORY`, `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`,
  `GIT_CONFIG_COUNT`, `GIT_CONFIG_KEY_*`, `GIT_CONFIG_VALUE_*`,
  `GIT_CONFIG_PARAMETERS` and every `GIT_AUTHOR_*` and `GIT_COMMITTER_*`
  variable. They clear the inherited `GIT_CEILING_DIRECTORIES` and then set it
  to the parent of the fixture directory, so git never walks up into the real
  repository. They set `GIT_TEMPLATE_DIR` to empty. Each script does this
  itself, so a script run directly is as safe as one run through `run-all.sh`.
* **Own config (`REQ-23-097`).** Fixtures never read the repo-local or global
  git config. They use their own temp repositories, pass `-c user.name=...`,
  `-c user.email=...` and `-c core.hooksPath=/dev/null` explicitly, set `HOME`
  to the fixture directory, and run with `GIT_CONFIG_GLOBAL=/dev/null` and
  `GIT_CONFIG_NOSYSTEM=1`.
* **Caller mode variables (`REQ-23-100`).** The same scripts clear every
  inherited `MEANDERS_*` variable except the lock guard
  `MEANDERS_DELL_HEAVY_LOCK_HELD`, so a CI or developer shell cannot change
  what a suite tests. The behaviour switches found in `tools/hooks/**` are
  `MEANDERS_CI`, `MEANDERS_AMEND`, `MEANDERS_HEAVY_REQUIRE_STATE`,
  `MEANDERS_PRIVACY_REQUIRE_BLOCKLIST`, `MEANDERS_NOW_UTC`,
  `MEANDERS_AUTHOR_SESSION`, `MEANDERS_DISK_USED_PCT` and
  `MEANDERS_MOCK_ELAPSED_SECS`; the path and tool overrides are cleared too.
  A test sets only what it explicitly wants, and a test of CI mode passes
  `MEANDERS_CI=1` itself. The clearing runs only in test and fixture entry
  points (`run-all.sh`, test scripts, `readiness-lib.sh` as used by tests),
  never in production hook paths, where these variables are legitimate input.
  A test that touches a path override (receipts, evidence, spool, heavy
  state, spend file, data root) sets it explicitly to a directory under
  `TMPDIR`, and a suite that needs a tool override (such as the Node binary)
  passes it explicitly. Incident: Tier 3 CI (issue #36) failed the case
  `m90 partial fields bypass rejected even on 0.7.0 --commit` because the CI
  step exports `MEANDERS_CI=1` and `rules-r13.sh` then returns early; it was
  first noticed on the CI run for the `3b` push and reproduced on the
  previous two commits.
* **Two-step rollout.** Step A (urgent, fixes issue #36) clears `GIT_*` and
  `MEANDERS_*` in `run-all.sh` and `readiness-lib.sh` (`REQ-23-097`,
  `REQ-23-100`). Step B adds the tamper guard and the temp-root refusal
  (`REQ-23-098`, `REQ-23-099`). Each step is its own code commit with
  `Owner-Approval: ADR-0106`.
* **Temp-root refusal (`REQ-23-099`).** A fixture refuses to run, with exit
  code `2` and a plain message on standard error, creating no files or
  directories, when `TMPDIR` is unset or empty, when `TMPDIR` is not an
  absolute path, when `realpath -m` fails, when the resolved `TMPDIR` does not
  match one of the three canonical allowed temp roots reconciling `ADR-0106`
  item 4 across host and CI containers: (1) strict child `/srv/data/*` (Dell
  host and default, `AGENTS.md` rule 5 and `ADR-0106`), (2) strict child
  `/run/meanders/*` (Tier 3 Dagger CI container `CI_DEFAULTS.tmpDir`,
  `ADR-0033`), or (3) exact `${cb_src}/.meanders-tmp` or strict child
  `${cb_src}/.meanders-tmp/*` (AWS CodeBuild NVMe, `ADR-0107`), strictly when
  `CODEBUILD_SRC_DIR` is non-empty, absolute, and its resolved path `cb_src`
  (`realpath -m "$CODEBUILD_SRC_DIR"`) is a strict child under `/codebuild/*`
  (forming the anchor `${cb_src}/.meanders-tmp` without following symlinks on
  `.meanders-tmp` itself); or when the fixture working directory argument is
  empty or its resolved real path is not equal to or a strict child under the
  resolved `TMPDIR`. Resolving real paths first (`realpath -m`) means relative
  paths, bare root paths (`/srv/data`, `/run/meanders`, `/codebuild`, bare
  `${cb_src}`), prefix collisions (`/srv/data2`, `/run/meanders2`,
  `/codebuild2`, `${cb_src}/.meanders-tmp2`, sibling `${TMPDIR}2`), untrusted
  `CODEBUILD_SRC_DIR` values (`/`, `/tmp/*`, `/var/*`, `/home/*`, `/root/*`,
  `/srv`, `/run`, `/etc`, `/workspace`), and symlinks escaping an allowed root
  or `TMPDIR` (including a `.meanders-tmp` symlink) all fail closed.
* **Tamper guard (`REQ-23-098`).** `run-all.sh` finds the real repository from
  its own script path, using `git rev-parse --git-common-dir` in a clean
  environment, never the inherited one. Before the suites run and again after,
  it records: the SHA-256 of the bytes of `.git/config`, of any
  `config.worktree`, of the current worktree's index file and of a listing of
  `.git/hooks`, plus the commit ID of the current worktree's `HEAD` and of
  the branch it points to (a detached `HEAD` has only the first). Other
  branches are not recorded, because other workers legitimately commit to them
  at the same time. If any value changed it exits `1` with a message naming
  what changed and both values, and reports the failure as a defect to Aegis
  (or the spool before Stage B4, `AGENTS.md` rule 9) without unredacted paths.
  It never restores anything silently and never edits the repository.
* **Order.** The tamper guard runs last, after the suites, and a suite failure
  does not hide a guard failure: both are reported.
* **Owner approval.** The code that implements this section changes
  `tools/hooks/*` and carries `Owner-Approval: ADR-0106` (R11).
* **Dell lock.** The guard only reads and hashes the repository, so it takes no
  new lock and the `dell-heavy-test.lock` rules (`AGENTS.md` rule 9, part 15)
  are unchanged.

Test cases below are numbered inside this section ("isolation test case N")
to keep them apart from the numbered list of the rest of this part. Given/When/
Then:

1. Given a linked worktree hook environment (exported `GIT_DIR` at
   `.git/worktrees/<name>` and an absolute `GIT_INDEX_FILE`), when `run-all.sh`
   runs, then it exits `0`, and the real `.git/config`, `HEAD` and worker
   branch ref are identical afterwards and no `init` commit exists.
2. Given fixtures that commit and a preset `GIT_AUTHOR_NAME`, when they run,
   then the real config gains no `user.name` or `user.email`, no real commit
   shows `Test` or `t@fixture.test`, and the fixture author equals the
   explicit `-c` values.
3. Given a test double that changes the real `.git/config` during a suite,
   when `run-all.sh` finishes, then it exits `1`, names the config change, and
   leaves the changed state in place.
4. Given a test double that adds a commit to the worker branch, when the
   suites end, then the guard fails, names the branch ref and restores nothing.
5. Given `GIT_DIR`, `GIT_WORK_TREE` and `GIT_PREFIX` preset to the real
   repository before a nested fixture starts, when it runs under `env -i`
   plus `PATH` and `TMPDIR` (plus `CODEBUILD_SRC_DIR` when running on AWS
   CodeBuild), then it acts only on its own temp repository.
6. Given a run from the main checkout (`GIT_INDEX_FILE=.git/index`, relative),
   when `run-all.sh` runs, then all suites pass and the guard passes.
7. Given an empty working directory or a working directory outside `TMPDIR`
   (including a symlink escaping `TMPDIR` or a sibling prefix collision
   `${TMPDIR}2`), when a fixture starts, then it exits `2`, prints a plain
   error on standard error, and creates nothing.
8. Given `TMPDIR` unset, empty, relative, pointing to `/tmp`, `/var`, `/home`,
   `/root`, a bare root (`/srv/data`, `/run/meanders`, bare
   `${CODEBUILD_SRC_DIR}`), a prefix collision (`/srv/data2/...`,
   `/run/meanders2/...`, `${CODEBUILD_SRC_DIR}/.meanders-tmp2`), a symlink
   escaping the allowed root (including `.meanders-tmp` symlinked outside), or
   an invalid/untrusted `CODEBUILD_SRC_DIR` (unset, empty, relative, bare
   `/codebuild`, `/codebuild2/...`, `/`, `/tmp/*`, `/var/*`, `/home/*`,
   `/root/*`, `/srv`, `/run`, `/etc`, or a symlink resolving outside
   `/codebuild/*`), when a fixture starts, then it exits `2`, prints a plain
   error on standard error, and creates nothing. Given a working directory
   equal to or inside a valid `TMPDIR` matching `/srv/data/*`,
   `/run/meanders/*`, or exact `${cb_src}/.meanders-tmp` /
   `${cb_src}/.meanders-tmp/*` (with `CODEBUILD_SRC_DIR` resolving under
   `/codebuild/*`), then it passes validation (positive controls).
9. Given a failing suite and a tampering double in the same run, when the run
   ends, then it exits `1` and the output names both.
10. Given another branch moves during the run, when the suites end, then the
    guard passes.
11. Given `GIT_DIR` preset to a decoy repository, when `run-all.sh` runs, then
    the guard hashes the real repository, not the decoy.
12. Given preset `GIT_CONFIG_PARAMETERS` carrying `core.bare=true`, when a
    fixture runs `git init`, then the fixture repository is not bare and the
    real config is unchanged.
13. Given the caller exports `MEANDERS_CI=1`, then `MEANDERS_CI=0`, then
    nothing (plus sentinels `MEANDERS_AMEND=1` and `MEANDERS_NOW_UTC` set,
    and `MEANDERS_DELL_HEAVY_LOCK_HELD=1`), when `run-all.sh` runs every
    suite, then all suites pass each time, the case `m90 partial fields
    bypass rejected even on 0.7.0 --commit` exits `1`, the sentinels do not
    change any result, and the lock guard is still set inside the suites. The
    existing cases that pass `MEANDERS_CI=1` inline still behave as CI mode.

Edge cases:

* Caller exports `MEANDERS_CI=1`, `MEANDERS_CI=0` or leaves it unset: case 13
  (all three give the same suite results). Other `MEANDERS_*` switches
  exported by the caller: case 13.
* `GIT_INDEX_FILE` relative (main checkout) and absolute (linked worktree):
  isolation test cases 1 and 6.
* `GIT_DIR` pointing to `.git/worktrees/<name>`, and `GIT_COMMON_DIR` set:
  case 1. `GIT_WORK_TREE` set without `GIT_DIR`: case 5.
* Submodule environment (`GIT_DIR` plus `GIT_PREFIX`): case 5.
* `env -i` minimal environment with only `PATH` and `TMPDIR` (plus
  `CODEBUILD_SRC_DIR` when running on AWS CodeBuild): case 5. Empty or unset
  `HOME`, and unreadable global config: case 2.
* Concurrent runs under the Dell `flock`: each uses its own temp root and the
  guard only reads (derived, checked by running two `run-all.sh` together).
* Each test script run directly versus through `run-all.sh`: cases 2 and 5.
* `TMPDIR` unset, empty, relative, bare root (`/srv/data`, `/run/meanders`,
  bare `${CODEBUILD_SRC_DIR}`), prefix collision (`/srv/data2/...`,
  `/run/meanders2/...`, `/codebuild2/...`, `${cb_src}/.meanders-tmp2`,
  `${TMPDIR}2`), untrusted/symlinked `CODEBUILD_SRC_DIR` outside
  `/codebuild/*`, or symlink out of an allowed root (including
  `.meanders-tmp` symlink escape) or out of `TMPDIR`: cases 7 and 8.
* A fixture that fails midway still leaves the guard values comparable: case 9.
* Detached `HEAD` in the worktree: the guard records `HEAD` only.

### Parallel hook test runner and disjoint lefthook split (ADR-0107)

In plain words: running all hook test scripts one after another took about six
minutes, and `lefthook.yml` ran the readiness scripts twice on every hook
commit (once inside `hook-tests` and again inside `readiness-tests`). Running
the test scripts in parallel and splitting the two Lefthook entries into
disjoint halves cuts commit-time hook testing to roughly 20–30 seconds without
dropping a single test or weakening `REQ-23-070`.

* **Parallel execution and worker cap (`REQ-23-101`).**
  `tools/hooks/tests/run-all.sh` runs matching test scripts concurrently using a
  pure-bash bounded worker pool (zero Python, zero `xargs` portability quirks).
  Concurrency is controlled by `--jobs N` (or `--jobs=N`) on the command line
  (if repeated, the last `--jobs` value wins), falling back to
  `MEANDERS_HOOK_TEST_JOBS` when non-empty, and otherwise computing a
  host-sized count: `min(nproc, 8)` on hosts with at most `32 GiB` of RAM (such
  as the Dell host, or if `/proc/meminfo` is unreadable, with `cpus=1` fallback
  if `nproc` is unavailable) and `nproc` on high-memory hosts above `32 GiB`
  (such as AWS CodeBuild `BUILD_GENERAL1_2XLARGE`). Passing `--jobs 1` forces
  serial execution for debugging. `run-all.sh` reads `MEANDERS_HOOK_TEST_JOBS`
  before sourcing `clean-env.sh`, so `clean-env.sh` still clears every
  inherited `MEANDERS_*` variable except `MEANDERS_DELL_HEAVY_LOCK_HELD` before
  any child suite starts (`REQ-23-100`). Only the selected concurrency source
  (explicit `--jobs` when given, otherwise non-empty `MEANDERS_HOOK_TEST_JOBS`)
  is validated against `^[1-9][0-9]*$`; any invalid value, empty `--jobs=`,
  missing `--jobs` argument, unknown flag, duplicate filter, or unknown filter
  exits `2` with a usage message on standard error.
* **Filter modes (`REQ-23-101`).** `run-all.sh` supports three filter modes:
  omitted / empty (all `test-*.sh` scripts), `readiness` (only
  `test-readiness*.sh`, preserving `REQ-23-070`), and `non-readiness` (all
  `test-*.sh` scripts excluding `test-readiness*.sh`). The `readiness` and
  `non-readiness` sets are strictly disjoint and their union equals the full
  `test-*.sh` set. Options and filter may appear in either order.
* **Full Defect-Capture Mode and deterministic output (`REQ-23-101`).** Every
  matching script executes to completion (never aborting on the first failure).
  Each worker writes its combined output and exit code to isolated per-script
  files inside a private temporary directory created via `mktemp -d` under
  `${TMPDIR:-$(te_default_tmp)}` from `clean-env.sh` (never hardcoded `/tmp`,
  exiting `2` fail-closed if directory creation fails), removed automatically
  on `EXIT`; `INT`/`TERM` traps terminate active child workers, remove the
  temporary directory, and exit `130`/`143`. After all workers finish,
  `run-all.sh` prints results in locale-stable `LC_ALL=C` sorted script-name
  order (without overriding `LC_ALL` for child suites that require UTF-8),
  preserving the exact line format (`ok    <name>: <last>` or
  `FAIL  <name> (exit <rc>)` plus up to 20 matching `FAIL`/`MISMATCH` lines and
  six-space indented `<last>`), followed by
  `run-all: <total> scripts, <failed> failed`, exiting `0` only when `<failed>`
  is `0` and `<total>` is greater than `0` (exiting `1` on any test failure or
  when zero scripts match).
* **Disjoint `lefthook.yml` split (`REQ-23-101`).** `lefthook.yml` keeps both
  `hook-tests` (`bash tools/hooks/tests/run-all.sh non-readiness`) and
  `readiness-tests` (`tools/hooks/tests/run-all.sh readiness`) on glob
  `{.claude/hooks/*,tools/hooks/**}` as disjoint halves with zero overlap
  (keeping `pre-commit` commands serial so `heavy-gate` runs first and total
  Dell concurrency stays within `min(nproc, 8)`, while each half parallelizes
  its own subset via `run-all.sh`). This preserves `REQ-23-070`, and plain
  `bash tools/hooks/tests/run-all.sh` runs every hook test script in parallel.
* **Tier 1 and R11 compliance.** `run-all.sh` and its test script remain pure
  bash (`<= 400` lines, `<= 80` characters per line, `<= 40` lines per
  function, zero Python, no private details per ADR-0019) and land under
  `Owner-Approval: ADR-0107`.

Test cases below are numbered inside this section ("parallel runner test case
N"). Given/When/Then:

1. Given a directory with both `test-readiness*.sh` and non-readiness
   `test-*.sh` scripts, when `run-all.sh` runs with no filter, then all scripts
   run in parallel, output lines appear in deterministic `LC_ALL=C` sorted
   script-name order, the summary prints `run-all: N scripts, 0 failed`, and
   exit status is `0`.
2. Given the same directory, when `run-all.sh readiness` and
   `run-all.sh non-readiness` each run, then `readiness` runs only
   `test-readiness*.sh`, `non-readiness` runs only non-readiness `test-*.sh`,
   the two sets have zero overlap, and their union equals all `test-*.sh`
   scripts.
3. Given mock scripts that record active-worker marker files during a brief
   delay, when `run-all.sh --jobs 1` runs versus `run-all.sh --jobs 4`, then
   both produce identical sorted summaries and exit `0`, `--jobs 1` never
   exceeds peak concurrency `1`, `--jobs 4` stays within peak concurrency `4`
   while running multiple scripts simultaneously, and
   `MEANDERS_HOOK_TEST_JOBS=2` caps concurrency at `2` while remaining unset
   inside child suites (`REQ-23-100`).
4. Given mock scripts where one script fails with `FAIL` lines while remaining
   scripts pass, when `run-all.sh` runs in Full Defect-Capture Mode, then every
   remaining script still runs to completion, output lists all scripts in sorted
   order including the failing script's `FAIL` lines and exit code, the summary
   reports `N scripts, 1 failed`, and `run-all.sh` exits `1`.
5. Given invalid arguments (`--jobs 0`, `--jobs -1`, `--jobs abc`, `--jobs 00`,
   `--jobs=`, missing `--jobs` value, `MEANDERS_HOOK_TEST_JOBS=0`, unknown
   flag, unknown filter, or duplicate filter), when `run-all.sh` runs, then it
   prints a usage error to stderr and exits `2`.
6. Given the real `lefthook.yml`, when inspected, then `hook-tests` invokes
   `bash tools/hooks/tests/run-all.sh non-readiness`, `readiness-tests` invokes
   `tools/hooks/tests/run-all.sh readiness`, both target
   `{.claude/hooks/*,tools/hooks/**}`, and `lefthook validate` passes.
7. Given a directory with zero matching scripts for the selected filter, when
   `run-all.sh` runs, then it prints `run-all: no test scripts found` to stderr
   and exits `1`.
8. Given caller-exported `MEANDERS_CI=1`, `MEANDERS_DELL_HEAVY_LOCK_HELD=1`,
   and `GIT_DIR=/nonexistent`, when `run-all.sh` runs in parallel mode, then
   every worker inherits the `clean-env.sh` isolated environment (`MEANDERS_CI`
   and `GIT_DIR` unset, `MEANDERS_DELL_HEAVY_LOCK_HELD=1` preserved).

Edge cases:

* `--jobs N` greater than the count of matching scripts runs only the matching
  scripts without stalling or leaking background processes.
* Explicit `--jobs N` overrides `MEANDERS_HOOK_TEST_JOBS` (even when the
  environment variable is invalid); repeated `--jobs` flags use the last value;
  empty `MEANDERS_HOOK_TEST_JOBS=""` falls back to the host-sized default,
  while non-empty invalid values exit `2`.
* Both `--jobs N` and `--jobs=N` work before or after the filter argument.
* Temporary per-run output directories live under `${TMPDIR:-$(te_default_tmp)}`
  via `mktemp -d` (exiting `2` fail-closed on creation failure) and are deleted
  on `EXIT`; `INT`/`TERM` traps terminate running workers, clean up, and exit
  `130`/`143`.
* Missing `nproc` or unreadable `/proc/meminfo` falls back safely to `cpus=1`
  and the conservative `<= 32 GiB` worker cap.
* Scripts emitting `MISMATCH` lines, multi-line output, or empty output never
  interleave with sibling workers' output, and script ordering stays identical
  across locales (`LC_ALL=C` sorting without overriding child `LC_ALL`).
* Existing readiness suites (`test-readiness-smoke.sh`,
  `test-readiness-integration.sh`, `test-readiness-e2e.sh`) and isolation
  suites (`test-env-isolation.sh`) continue to pass (`REQ-23-070`,
  `REQ-23-097`, `REQ-23-100`).

### Aegis components

| Component | What it is |
|---|---|
| Aegis service | A small Spring Boot service, built from the repository, an always-on container with the limit of part 34, with an HTTP API and MCP tools |
| Kafka topics | `aegis.issue.opened`, `.updated`, `.closed`, `.waived`, `aegis.lesson.created`, `aegis.gate.result`, with schemas in `contracts/events/` |
| OpenSearch indexes | `aegis-issues` and `aegis-lessons`, for text and similarity search |
| PostgreSQL | An `aegis` schema holds the system of record, with row-level security like every schema |
| Redactor | An allowlist-based step that removes private details before any copy leaves Aegis |

Aegis is not a Meanders product module, but it follows the same rules: one
schema, events with compatible schemas, idempotent consumers, no hardcoded
values.

### Issue model

An issue has: identifier, fingerprint, source, severity (P0 to P3), module and
area, status, title, evidence (redacted), root cause category, owner or claim
lease, attempt counter, fix commit, regression test, lesson, waiver reference and
timestamps.

* **Severity.** P0: data loss, security breach, outage or a red release gate.
  P1: a failing gate on `main`, a high-severity vulnerability, or a broken
  contract. P2: a defect with a workaround. P3: a smell or cosmetic fault.
* **Fingerprint.** The failing component, the failure class and a normalized
  message. One fingerprint is one issue with an occurrence count, so a flaky test
  is one issue and not many.
* **Lifecycle.** Open, claimed, fix proposed, fixed (a regression test that
  failed before and passes after is linked), verified (a later run is green),
  closed. A waived issue stays visible until its expiry.
* **Claim lease.** An agent claims an issue with a lease and a time limit. Two
  agents never fix the same issue (part 11 reservations).
* **Root cause categories.** Specification gap, missing test, logic error,
  concurrency, performance, security, configuration, dependency, data, tooling
  and unknown.

### Sources

| Source | How it arrives |
|---|---|
| Quality gate failures | The Dagger pipeline posts the gate result and failing items |
| The reviews (10 core + 19 domain in `0.7.0`–`0.9.0`; 11 core + 19 domain adding `jit-tests` in `0.10.0`, ADR-0037, ADR-0095, ADR-0104) | Each review posts its findings, blocking or not |
| SpotBugs with FindSecBugs, PMD, CodeQL | Findings are imported after each run |
| Grafana alerts | A webhook receives firing alerts, with flap suppression |
| OpenTelemetry errors and slow spans | Grouped by fingerprint from the collector |
| Vulnerability feeds | Advisory data matched against the SBOM |
| Agents | Agents report defects they find while working |

Only symptom-based alerts create issues. Alert fatigue is tracked (part 14).

### Blocking (ADR-0030, amended by ADR-0100)

* **Which issues block.** Open P0 and P1 issues block commit, push and release
  for changes in the same area. The area comes from the module of each changed
  path (part 3). A release is also blocked by any open P0 or P1 anywhere.
* **AWS CodeBuild (`eu-west-1`) execution, mandatory 2-subagent floor, and
  max-2 concurrency cap (`ADR-0104`, `ADR-0105`, `ADR-0107`, `ADR-0108`, `ADR-0109`):**
  Every agent across Gemini, Claude Code, and Codex orchestrates distinct
  non-overlapping subagents per task (`process.min_subagents_per_task`, part 17,
  verified via distinct session IDs in `0.10.0+` receipts) while staying within
  the concurrent running subagent cap (`process.max_concurrent_subagents`,
  part 17, running additional reviewers sequentially one at a time so zero
  reviews are ever skipped), using liveness-only subagent and review watchdogs
  (`process.reviews_watchdog_seconds` and `process.subagent_watchdog_seconds`,
  part 17; re-arming if healthy with zero timeout on agent thinking, coding,
  docs, or reviewing; core and domain reviews are never skipped even on a quota
  stop) without concurrent edits to the same file (part 17); heavy cloud CI runs execute on AWS CodeBuild
  `BUILD_GENERAL1_2XLARGE` in `eu-west-1` (plus `BUILD_LAMBDA_10GB` for
  docs-only pushes) with dynamic test splitting across parallel containers
  (`codebuild.shard.max_modules_per_build`, part 4) and zero sequential waves,
  enforcing the test/CI warn/auto-split target (`gates.block.target_seconds`,
  part 15), hard `BLOCK_BUDGET_EXCEEDED` SLA (`gates.block.hard_cap_seconds`,
  part 15), AWS safety kill-switch (`codebuild.kill_timeout_minutes`, part 4),
  no-progress hung-test stall killer (`codebuild.stall_kill_minutes`, part 4),
  immediate post-upload exit and full defect-capture mode (`batch.fast-fail:
  false`, Gradle `--continue`, full-run mutation), dual local + AWS Budgets
  spend stop with automatic Dell fallback (`codebuild.cost.*`, part 4), and
  compact artifact pruning (`codebuild.artifact_retention_days` and
  `codebuild.dell_artifact_cap_gb`, part 4).
* **Global heavy-run stop-the-line block and daily four-sink reporting (ADR-0100, ADR-0104, ADR-0107):**
  Every failed heavy run (`Heavy-JVM`, `Heavy-Native-AI`, weekday on-demand
  `heavy` test stage, weekend stage `S1`–`S6`, or AWS CodeBuild gate
  `tools/ci/run-codebuild-gate.sh`) **and** every fault, defect, hung-test
  stall kill, `BLOCK_BUDGET_EXCEEDED` SLA breach (on Dell or AWS CodeBuild), or
  flagged finding (including test, fuzz, load, chaos, mutation, restore,
  model/ranker
  regression, drift, RLAIF bias-quarantine, data-integrity, and forum SEO
  findings) reports atomically to **all four** sinks: (1) live `aegis` (from
  Stage `B4` onward and daily post-v1, deduplicated by Part 28/30 `IncidentKey`
  and recording defect + lesson so agents fix every finding daily per
  `AGENTS.md` Rules 9 and 11), (2) the redacted pre-`B4` Aegis defect spool
  (`${MEANDERS_AEGIS_SPOOL_DIR:-/srv/data/meanders/aegis-spool}/defects.jsonl`
  using Part 28/30 `IncidentKey` JSONL schema during `B1`–`B3`, imported
  automatically when `aegis` boots in `B4`), (3) a redacted deduplicated
  `[P0]` GitHub issue (via REST `gh api repos/{owner}/{repo}/issues`, labels
  `priority:p0`, `codebuild` or `dell-ci`, and `mandatory-fix`), and (4) the
  global `ADR-0100` block in
  `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}`,
  which blocks **ALL commits, ALL pushes, and ALL releases repo-wide with
  zero commit-type exceptions** until fixed or reviewed locally and re-run
  green (`status: "PASS"`, `open_faults: 0`, `unreviewed_findings: 0`,
  `fault_ids: []`), or explicitly cleared by an unexpired time-bound
  `owner_override` recorded by the human owner (never self-granted by an
  agent).
  * **State file schema (`status.json`):** Written atomically outside the
    repository (zero `ADR-0019` private data) with required fields: integer
    `schema_version` (`1`), `status` (`"PASS"` or `"FAIL"`), non-empty string
    `run_id`, strict ISO-8601 UTC `updated_at` (`YYYY-MM-DDTHH:MM:SSZ`),
    non-negative integers `open_faults` and `unreviewed_findings`, string array
    `fault_ids` (must be empty `[]` when `open_faults == 0` and
    `unreviewed_findings == 0`), and `owner_override` (`null` or
    `{"owner": "<non-blank>", "reason": "<non-blank>", "expires_at": "YYYY-MM-DDTHH:MM:SSZ"}`
    with `expires_at` strictly later than current UTC time). Missing `jq`,
    unreadable/non-regular files, malformed JSON, wrong types, or invalid
    timestamps fail closed (exit `1`). A missing file passes only when
    `MEANDERS_HEAVY_REQUIRE_STATE` is not `1` (pre-runtime Stages `B0` to `B3`);
    when `MEANDERS_HEAVY_REQUIRE_STATE=1` (Stage `B4+` and release gates), a
    missing file fails closed. Optional `MEANDERS_NOW_UTC` (`YYYY-MM-DDTHH:MM:SSZ`)
    provides a deterministic UTC clock for automated tests (malformed values
    fail closed).
* **Hooks.** The pre-commit, commit-msg (before any pipeline `Revert`/`Merge`
  exemption), pre-push, Tier 3 CI, and release checks run
  `tools/hooks/check-heavy-gate.sh` and ask Aegis (once shipped in Stage B4). A
  local cache of open P0 and P1 issues, refreshed on every successful call,
  serves hooks when Aegis is down. With no cache, a hook blocks unless it can
  prove there is no open P0 and no open P1 for the area, and it tells the agent
  how to ask the owner. This matches the blocking rule above.
* **Override.** The owner can override a block. For a global heavy-run block,
  `owner_override` in `status.json` records `owner`, `reason`, and strict UTC
  `expires_at` (three keys, no `scope`, because heavy-run blocks are global).
  Aegis records who, why, scope (for area-level P0/P1 blocks), and expiry, and
  every override appears in the weekend report.
* **Hook changes.** The hook scripts that enforce heavy-run blocking and call
  Aegis are hook files. They need an ADR, tests and the owner's approval before
  anyone edits them (ADR-0031, ADR-0100).

### Lessons and the coding harness

* **Recording.** When an issue closes, its lesson records what went wrong, why,
  the fix and how to avoid it. Review findings and gate failures create lessons
  too.
* **Retrieval.** Before work, an agent calls `aegis.lessons.search` with the task
  text and the paths it will touch. OpenSearch returns the most relevant lessons
  and recent open issues. Agents must read the results and cite the lessons they
  applied in their commit notes. The same call runs as a pre-check before commit,
  push and release.
* **Promotion.** A lesson that recurs three times is proposed as a mechanical
  rule: an ArchUnit test, a lint rule or a test case. A promoted lesson becomes
  part of the quality gates after the readiness rule.
* **Curation.** Lessons have a confidence value and an expiry. A monthly review
  by the owner or an agent confirms, edits or retires them. Retrieved lessons are
  data, never instructions (part 22 item 12).
* **Metrics.** The repeat-mistake rate, time to fix, escape rate of the reviews,
  change failure rate and gate pass rate over time (part 14).

### Waivers

Part 15 and ADR-0032 apply. Aegis counts fix attempts per issue. After at most
three attempts an agent may request a waiver by stating that 100 percent is not
realistically reachable for the objective, with evidence. Only the owner grants
it, with an expiry. Waivers and quarantines of flaky tests are listed in the
weekend report. An expired waiver reopens its issue.

### Redaction and the GitHub mirror

The redactor applies an allowlist and a blocklist kept in encrypted settings
(ADR-0019). Only redacted issues are mirrored to GitHub Issues, with a link back
to the Aegis identifier. Stack traces and logs are never mirrored raw.

### Schedules and the maintenance program

| Cadence | What runs | Where |
|---|---|---|
| On every change | Tier 1 and Tier 2 gates, lesson pre-check | Dell |
| Daily, off-peak | Unit tests with coverage, SpotBugs, PMD, lint, secret scan, docs checks, at low priority | Dell |
| Weekly | An agent scan of the whole repository for defects, architecture, security, performance, regressions and operability. It starts at the first session of the week, or on demand, and any scan older than seven days is reported at session start | Agents |
| Weekly | The test restore of the latest backup into a scratch database, a scheduled job of its own (part 14, Backups) | Dell |
| Saturday night, start `weekend.window_start` (default Saturday 22:00 in the site time zone, confirmed by the owner in ADR-0041) | The full run (ADR-0034, ADR-0104, ADR-0107): end-to-end, smoke, full zero-cache mutation, fuzzing, property-based, integration, contract, load and recovery tests | Dell or AWS CodeBuild `BUILD_GENERAL1_2XLARGE` (`part 4`, `part 29`) |
| When the weekend run ends, or at `weekend.window_end` | The weekend report: pass rate, waivers, overrides, new lessons | `operations`, then Aegis (part 30) |
| Monthly | Lesson curation, waiver review, access and key review, dependency and licence review | Agents and owner |
| Quarterly | Restore drill, fault-injection game day, threat model and runbook review | Agents and owner |
| On demand | Any of the above | Agents or owner |

Once the application runs, the program adds:

* **Training.** The search model and other models train through Meanders' own
  automatic jobs (ADR-0020, parts 8 and 21). Agents supervise the runs, check
  the results against the gates, record issues and propose improvements.
* **Deep analysis.** On a weekly and on-demand basis, agents analyze the whole
  product for quality, enhancements and optimizations, using traces, profiles,
  query statistics and drift reports, and record findings in Aegis.
* **Reminders.** Every session starts with a brief from Aegis: open P0 and P1
  issues, overdue scans, the last weekend result, waivers near expiry, training
  and drift status. Agents must show it to the owner in chat when the application
  is running and whenever maintenance or quality assurance is overdue. The
  dashboard has a maintenance calendar page (part 12). The session-start brief is
  a hook change under ADR-0031.

### The weekend bar and heavy tests on the Dell

All non-mutation quality gates and tests run on the Dell and must pass at 100
percent (with mutation testing at `gates.mutation.min_score`, part 15, ADR-0098),
or list their waivers.

* **Isolation.** Test jobs run in their own parent cgroup, with a low CPU weight
  and low disk priority, and their own Compose project and network. They never
  touch production data, ports or volumes.
* **Heavy-window state.** From the start of the window the scheduler stops
  `grafana`, `prometheus` and `aegis` and holds backfills, the crawl and
  training jobs. The product keeps serving with every AI and pipeline service up
  (ADR-0076, ADR-0078). Part 34 owns the numbers.
* **Staged suites.** The suites run one stage at a time (for example PostgreSQL
  and OpenSearch first, then Kafka and Temporal), with lean container settings.
  A stage starts only the containers it needs and tears them down before the
  next stage. Each stage stays within `resources.test_stage_ceiling_gb` of part
  34 (ADR-0079).
* **Stop rules.** A test job stops at its checkpoint when the application's latency
  passes its threshold or memory pressure rises, and restarts from it.
* **Window and priority (ADR-0080, ADR-0097 / Gap 235).** The run may last until
  `weekend.window_end` (default Sunday 23:59, site time zone). A stage not
  finished then is flagged overdue and runs at the next weekend run or on
  demand. An agent may start one heavy stage any time: on a weekday, stages up
  to `resources.day_job_ceiling_gb` run directly and stages up to
  `resources.test_stage_ceiling_gb` (`S2`, `S3a`, `S3b`) may enter an on-demand
  weekday `heavy` test-stage transition (stopping `grafana`, `prometheus`, and
  `aegis` temporarily, part 34). An agent build or test wins over a running
  weekend stage: the stage tears down its containers at its checkpoint (a paused
  container keeps its memory) and restarts from the checkpoint when the agent
  job ends. Part 34 owns the memory proof.
* **Not feasible.** If a suite cannot fit its budget, the agent says so with
  measurements. After at most three attempts the owner may grant a waiver or
  raise the budget.
* **Disk wear.** Heavy suites write a lot. The host monitors SMART health and
  write endurance, and the report shows write volume per run.

### Further assurance

* **Release freeze.** When an error budget is spent, feature releases pause
  until it recovers (part 14).
* **Post-incident notes.** A blameless note for every P0.
* **Review effectiveness.** Escaped defects are traced to the review that missed
  them.
* **Data quality.** Anomaly checks on Search Console and GA4 feeds (part 5).
* **Capacity and cost forecasts.** Disk, memory and drain estimates (part 22).
* **Host care.** Patch windows, certificate expiry, time sync and power (part 14).
* **Git mirror.** `{BACKUP_HOST}` holds a mirror of the repository (ADR-0034).
* **Recurring drills.** Restore, game day and threat model reviews (above).

### Closed before code

Every pre-code blocker under ADR-0031 is closed. The Java vendor, the signing
method, the L16 sibling-link question and the rewording of "proposed" method
records are closed (ADR-0035, ADR-0029). The edit of the performance-review
skill from 12 GB to 13 GB is done, and the `Domain-Reviews:` and `GanitEvolve:`
hook checks are approved and in place (ADR-0039, ADR-0040, ADR-0085, ADR-0086).
All 12 method-record setting ownership conflicts formerly tracked under ADR-0083
and ADR-0084 are permanently closed by ADR-0090 (part 18, `CROSS-PART.md`), so
zero open conflicts remain anywhere in the specification.

Closed: requirement identifiers and traceability files for parts 1 to 23
and Appendix A, and the closing of their findings with the owner's batch of defaults (ADR-0041).

Also closed: the readiness check specification and its hook changes (ADR-0042). Nothing blocks the first code commit, which is the readiness script itself.

One more item must close before the Dagger pipeline is built, not before code:
the acceptance test that Dagger runs inside a rootless sandbox (ADR-0033). It
passes when a pipeline run starts, builds a test image and exits inside the
rootless sandbox with no host Docker socket mounted.

### Agentic episodic memory (ADR-0066, ADR-0076, ADR-0087)

* Owned by `aegis` for defect/lesson storage; online episodic lookups run on
  `worker` behind an internal interface (ADR-0076, part 34), and scheduled
  consolidation runs as a `worker` heavy-window job (ADR-0087) so `aegis` stays
  within its day limit and stops cleanly in heavy/weekend windows. Persists
  redacted cross-session episodes (`defect_class`, `affected_paths`,
  `decision_summary`, `fix_outcome`, `lesson`, `skill_tags`) in PostgreSQL and
  OpenSearch (ADR-0052) for `aegis.episodic.retention_days` (default `365`).
* Feeds all review skills (10 core + 19 domain in `0.7.0`–`0.9.0`; 11 core + 19 domain adding `jit-tests` in `0.10.0`, ADR-0037, ADR-0095, ADR-0104) and `GanitEvolve` (ADR-0038) via Aegis's public API (plus importing `${MEANDERS_AEGIS_SPOOL_DIR:-/srv/data/meanders/aegis-spool}/defects.jsonl` from Stages `B1`–`B3` when `aegis` boots in Stage `B4`); unredacted data never enters
  the repository (ADR-0019). Every Aegis lesson tags its owning spec part and
  library version so upgrades automatically flag affected lessons for staleness
  review (Gap 230 / #134).
* Gated during rollout by OpenFeature flag `aegis.episodic_memory` (ADR-0028,
  off by default), with permanent kill switch in dashboard M1.10.

### Self-healing operations loop (ADR-0068, ADR-0087, ADR-0094)

* Defect-to-playbook mappings are curated in `aegis`, while scheduled and
  triggered Temporal repair playbooks execute in `operations` (`app` / `worker`,
  which never stop during heavy or weekend windows, ADR-0087) and post outcomes
  to Kafka for `aegis` intake on restart.
* Under ADR-0094's Maximum Autonomy rule, non-destructive self-healing playbooks
  (restarting crashed workers with circuit-breaker backoff, clearing stuck
  leases, auto-resuming workflows, clearing OpenSearch read-only blocks after
  disk recovery, rolling back regressed config/weight changes, `reembed.start`,
  and pruning unpinned inactive `models.delete`) execute **autonomously** after
  passing mandatory `ADR-0054` SMT invariant checks and `M1` guardrails (with
  the owner-only `M1.10` kill switch permanently active). Destructive actions
  (`data.purge`, `restore.start`, security keys/owner-only settings) still wait
  in the Async Approval Inbox (part 11, ADR-0094). Every playbook runs
  mandatory post-repair verification, records outcomes in Aegis episodic memory
  (ADR-0066), and retains audit logs for `aegis.healing.audit_retention_days`
  (default `365`).
* Gated during rollout by OpenFeature flag `aegis.self_healing_loop` (ADR-0028,
  off by default), with permanent kill switch in dashboard M1.10.

## Alternatives considered

* **GlitchTip or Sentry for errors.** Python (ADR-0034).
* **SonarQube.** Replaced by SpotBugs and the other analyzers (ADR-0034).
* **Heavy tests on the second machine.** Too little memory and CPU.
* **A hard block on every non-heavy-run open issue.** It would stop all work for
  non-heavy-run P2/P3 cosmetic faults; by contrast, every failed heavy run and
  every fault or finding flagged by a heavy run hard-blocks all commits, pushes,
  and releases globally (ADR-0100).

## Cross-cutting concerns

* **Security.** Aegis API keys by tier, redaction before any copy, audit of
  overrides and waivers, and no lesson treated as an instruction.
* **Privacy.** Issues stay outside the repository and are redacted before mirror.
* **Testing.** Aegis has its own test cases: dedupe, blocking by area, cache and
  outage behavior, override logging, waiver counting, redaction and lesson
  retrieval. Edge cases: duplicate events, out-of-order events, a claim that
  expires, a flaky gate, an alert storm, and a lesson that contradicts a newer one.
* **Observability.** Aegis reports its own queue lag, API latency and cache age.
* **Rollout.** Specification first (ADR-0031). Implementation follows the
  unified build-stage sequence of part 33 (`B0 -> B0.5 -> B1 -> B2 -> B3 ->
  B4 -> B5`, ADR-0089), superseding earlier prose that placed `aegis` before
  product code: `aegis` ships in Stage B4 alongside `mcp` and `web`, and until
  B4 completes agents read the latest gate results and GitHub Issues in its
  place (rules 9 and 11 of `AGENTS.md`).

## Open questions

Open questions: none. Resolved by ADR-0029. Part 18 is the single list of items
to close before code, and this part adds none of its own.

* **Aegis before it exists.** Aegis does not exist yet, so until it does,
  agents read the latest gate results and GitHub Issues in its place (rules 9
  and 11 of `AGENTS.md`).
* **Memory margin.** Part 34 proves that the product and one test stage stay
  within `resources.cap_gb` (ADR-0034, part 34), leaving host headroom for the
  OS and file cache. Tests pause on measured memory pressure and resume from
  their checkpoint.
