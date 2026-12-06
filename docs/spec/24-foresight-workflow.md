# Foresight workflow

Status: Approved by the owner on 2026-12-06 (ADR-0070, ADR-0086, ADR-0095, ADR-0097, ADR-0098, ADR-0104)
Part: 24 of the Meanders specification
Related: [part 15](15-quality-gates.md), [part 23](23-aegis-and-quality-loop.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0030](../adr/0030-aegis-defect-and-lessons-system.md),
[ADR-0038](../adr/0038-ganitevolve-and-agent-autonomous-skills.md),
[ADR-0040](../adr/0040-ganitevolve-mandatory-coding-workflow.md),
[ADR-0049](../adr/0049-mutation-testing-gate.md),
[ADR-0070](../adr/0070-evidence-bound-ganitevolve-foresight-workflow.md),
[ADR-0086](../adr/0086-mandatory-ganitevolve-all-coding-tasks.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md)

## Purpose

Every coding task runs `GanitEvolve` with zero skip paths (ADR-0086) so an
agent writes code that passes every test at 100 percent, meets the 90 percent
mutation bar (`gates.mutation.min_score`, ADR-0098), checks Aegis lessons, and
passes every review before the commit. This part defines the two mandatory
execution modes, the evidence record schema, and readiness rule R13.

## Two mandatory modes (ADR-0086, ADR-0098)

`GanitEvolve: skipped (plumbing)` is permanently retired and rejected by the
commit hook and Tier 3. Every code commit (`*.java`, `*.ts`, `*.tsx`, `*.php`,
and `tools/hooks/**/*.sh` excluding `tools/hooks/tests/*`) carries
`GanitEvolve: <run-id>` and runs one of two modes:

* **Mode A (Standard Evolution, `"mode": "standard"`):** Mandatory for
  non-algorithmic code (DTOs, Spring configuration beans, SQL migrations,
  dashboard layout, simple CRUD controllers, and hook/tooling shell scripts).
  Reads Aegis lessons (F6), declares pre-flight expected mutants per edge case
  (F8), evaluates at least 2 to 3 distinct candidate implementations against
  clarity, complexity, allocation/latency, 100 percent test and coverage pass
  (F3), `>= 90` percent mutation score (F4, ADR-0098), and all required reviews
  (F5), and records the evaluated candidates and winning candidate in
  `evidence.json`. Does not run multi-island MAP-Elites search or holdout
  verification (F10–F12).
* **Mode B (Full Ultra Evolution, `"mode": "ultra"`):** Mandatory for
  algorithmic, ranking, retrieval, embedding, NLP, knowledge-graph,
  link-graph, search-model, content/link method, meta-algorithm, or
  performance-sensitive code. Triggered automatically whenever a staged diff
  contains `// EVOLVE-BLOCK-START` or touches any path under `ranking`,
  `retrieval`, `embedding`, `nlp`, `knowledge`, `linkgraph`, `searchmodel`,
  `contentmethods`, `linkmethods`, or `meta`. Enforces all rules F1 through F13
  (including clean-room research, multi-island evolution, and locked holdout
  non-regression).

## Evidence record

A `GanitEvolve` run writes
`${MEANDERS_EVIDENCE_DIR:-{DATA_ROOT}/ganitevolve}/<run-id>/evidence.json`
(always on `/srv/data`, outside the repository) before the commit. It never
holds site names, secrets, or private details (ADR-0019).

Required JSON schema (flat top-level keys parseable by bash/awk/jq without
Python; 10 core review keys including `"maintainability": "PASS"` are
required in `GATE_VERSION` `0.7.0`–`0.9.0`, `GATE_VERSION` `0.8.0` adds
`mutants_total`, `mutants_killed`, and `mutation_score_pct` for the 90 percent
mutation bar of ADR-0098 while historical `0.6.0`/`0.7.0` commits with
`surviving_mutants: 0` remain valid, and `GATE_VERSION` `0.10.0+` adds
`"jit-tests": "PASS"` as the eleventh core review key per ADR-0104):

```json
{
  "schema_version": 1,
  "run_id": "<alphanumeric-id>",
  "mode": "standard",
  "tree_hash": "<git write-tree hash>",
  "tests_passed": true,
  "mutants_total": 21,
  "mutants_killed": 19,
  "surviving_mutants": 1,
  "mutation_score_pct": 95,
  "equivalent_mutants": [
    {"id": "mut-1", "reason": "documented equivalent mutant reason"}
  ],
  "reviews": {
    "code": "PASS",
    "performance": "PASS",
    "architecture": "PASS",
    "security": "PASS",
    "tdd": "PASS",
    "observability": "PASS",
    "qa": "PASS",
    "docs": "PASS",
    "maintainability": "PASS",
    "jit-tests": "PASS",
    "adversarial": "PASS",
    "privacy-redaction": "PASS",
    "aegis-lessons": "PASS"
  },
  "lessons_checked": ["gate-results-and-issues"],
  "preflight_mutants": [
    {"edge_case": "malformed run id", "expected_mutant": "skip regex check", "test_ref": "test-readiness-r13.sh"}
  ],
  "candidates_evaluated": [
    {"id": "cand-1", "summary": "awk line parser", "tests_passed": true, "mutation_score_pct": 95},
    {"id": "cand-2", "summary": "POSIX regex parser", "tests_passed": true, "mutation_score_pct": 90}
  ],
  "winning_candidate": "cand-1"
}
```

When `"mode": "ultra"`, the JSON object must also include:

```json
{
  "research": [
    {"source": "DOI or citation", "clean_room_note": "published idea only, independent code"}
  ],
  "evolution": {
    "islands": 2,
    "generations": 5,
    "candidates": 12,
    "baseline": {"latency_ms": 12.4, "memory_mb": 48, "metric": 0.72},
    "champion": {"latency_ms": 9.1, "memory_mb": 44, "metric": 0.76}
  },
  "holdout": {
    "regressed": false,
    "kept": "champion"
  }
}
```

* When no primary source exists for an `"ultra"` target, `"research"` holds
  `[{"none_found": true, "reason": "<search scope checked>"}]`.
* When an edge case admits no possible mutant, `"preflight_mutants"` holds
  `{"edge_case": "<case>", "reason_no_mutant": "<explanation>"}`.
* While Aegis is not yet built (stages B0–B3), `"lessons_checked"` names the
  latest gate results and GitHub Issues checked (for example
  `["gate-results-and-issues"]`).

## Rules

* **F1 Record.** The run id in the `GanitEvolve:` trailer matches
  `^[A-Za-z0-9._-]{1,64}$` (no `..` or path separators) and names an existing
  `evidence.json` record under the evidence directory.
* **F2 Tree.** `tree_hash` equals `git write-tree` of the staged index (or
  `git rev-parse <sha>^{tree}` for `--commit <sha>`).
* **F3 Tests.** `tests_passed` is `true`.
* **F4 Mutants (ADR-0098).** Under `GATE_VERSION` `0.8.0+`, `evidence.json`
  records `mutants_total`, `mutants_killed`, `surviving_mutants`, and
  `mutation_score_pct`. Let `non_equiv = mutants_total - len(equivalent_mutants)`.
  When `non_equiv == 0`, F4 fails closed unless `mutants_total == 0` with an
  explicit pre-flight explanation; otherwise `mutants_killed + surviving_mutants
  == non_equiv`, `mutants_killed * 100 >= 90 * non_equiv`, and
  `mutation_score_pct >= 90` (matching `gates.mutation.min_score` in part 15).
  Every entry in `equivalent_mutants` carries a non-empty `reason` string.
  Historical `0.6.0`/`0.7.0` commits carrying `surviving_mutants: 0` without
  `mutation_score_pct` remain accepted during `--commit` verification.
* **F5 Reviews.** `reviews` holds `"PASS"` for every review token in the
  commit's `Reviews:` and `Domain-Reviews:` trailers.
* **F6 Lessons.** `lessons_checked` is a non-empty list naming the Aegis
  lessons (or pre-Aegis gate results and issues) read before the work.
* **F7 Zero-skip (two modes).** `GanitEvolve: skipped (plumbing)` is forbidden
  on every code commit (ADR-0086). `mode` must be `"standard"` or `"ultra"`.
  In `"standard"` mode (Mode A Standard Evolution), `candidates_evaluated`
  holds at least 2 distinct candidate implementations and `winning_candidate`
  names the selected winner (ADR-0086 item 2). If the staged diff contains
  `// EVOLVE-BLOCK-START` or touches any algorithmic path (`ranking`,
  `retrieval`, `embedding`, `nlp`, `knowledge`, `linkgraph`, `searchmodel`,
  `contentmethods`, `linkmethods`, `meta`), `mode` must be `"ultra"`.
* **F8 Pre-flight.** `preflight_mutants` is non-empty and lists expected
  mutants (and test references) per edge case before code is committed.
* **F9 Backstop & clean-room Tier 3 CI mode (Gap 233 / ADR-0097).** In clean-room
  Tier 3 CI (`MEANDERS_CI=1` / `--ci`), where the untracked local
  `{DATA_ROOT}/ganitevolve` directory is absent, `rules-r13.sh` validates the
  `GanitEvolve:` trailer syntax and bans `skipped*` without failing closed on
  the missing local directory, while Tier 3 CI detects algorithmic Mode B paths
  and directly recomputes 100 percent tests/coverage and `>= 90` percent
  changed-module mutation on the checked-out commit.
* **F10 Research (Mode B).** `research` is non-empty and lists primary sources
  read, each with a clean-room note, or explicitly states that none was found.
* **F11 Improvement (Mode B).** `evolution` records `islands >= 1`,
  `generations >= 1`, `candidates >= 1`, and baseline vs champion metrics
  (latency, memory, and task metrics).
* **F12 Holdout (Mode B).** `holdout.regressed` is `false` and `holdout.kept`
  is `"champion"` or `"baseline"`. When no candidate beats the baseline, the
  baseline stays and `holdout.kept` is `"baseline"`.
* **F13 Mode enforcement.** Any commit triggering Mode B (F7) with
  `"mode": "standard"` or missing F10–F12 is rejected.

## Test cases

1. Trailer names a run id with no record, expect refused (F1).
2. Record made for an earlier tree (`tree_hash` mismatch), expect refused (F2).
3. Record with `tests_passed: false`, expect refused (F3).
4. Record with `mutation_score_pct: 89` (`17/19` killed, below 90 percent) or
   equivalent mutant with empty reason, expect refused (F4, ADR-0098).
5. Record with `mutants_total: 21`, 1 equivalent mutant with a written reason,
   `mutants_killed: 18`, `surviving_mutants: 2`, and `mutation_score_pct: 90`
   (`18/20` non-equivalent killed), expect accepted (F4, ADR-0098).
6. Commit claims a review token in `Reviews:` or `Domain-Reviews:` without a
   `"PASS"` entry in `reviews`, expect refused (F5).
7. Record with empty `lessons_checked`, expect refused (F6).
8. Code commit carrying `GanitEvolve: skipped (plumbing)` (including on a DTO
   or hook script), expect refused (F7).
9. Valid Mode A (`"standard"`) record with `>= 2` evaluated candidates and a
   `winning_candidate` for a non-algorithmic staged tree, expect accepted
   (F1–F8); a Mode A record with fewer than 2 candidates or missing
   `winning_candidate`, expect refused (F7).
10. Push of a commit that fails clean-room CI trailer validation or recomputed
    tests/coverage/mutation fails Tier 3, while a valid commit passes
    `MEANDERS_CI=1` without the local `{DATA_ROOT}/ganitevolve` directory
    (F9, Gap 233 / ADR-0097).
11. Mode B (`"ultra"`) target with a record missing `research`, expect refused
    (F10).
12. Mode B record with `holdout.regressed: true`, expect refused (F12).
13. Mode B record where no candidate beat the baseline (`kept: "baseline"`,
    `regressed: false`), expect accepted (F12).
14. Algorithmic path or `// EVOLVE-BLOCK-START` diff submitted with
    `"mode": "standard"` or missing `evolution`/`holdout`, expect refused
    (F13).
15. Record with empty `preflight_mutants`, expect refused (F8).

## Edge cases

* Staged tree changes after the run (amend or extra file): `tree_hash` differs,
  so the commit is refused.
* Evidence directory missing or unreadable in local mode: refused, fail closed
  (exit 2); clean-room Tier 3 CI runs with `MEANDERS_CI=1` (F9).
* Run id containing `..`, `/`, whitespace, or shell metacharacters: refused as
  malformed (F1).
* Mutation tool unavailable: the run fails and no record is written.
* Commit stages code in several languages: one record covers all languages, and
  each language's mutation tool runs.
* Equivalent mutant claimed for a mutant that a test can kill: the pipeline
  mutation run still fails whenever score drops below `gates.mutation.min_score`
  (ADR-0049, ADR-0098).
* No primary source found for a Mode B target: `research` records
  `none_found: true` with search scope, and evolution still searches islands.
* Research idea covered by a patent claim: clean-room rule applies; the record
  keeps only the published idea and clean-room note, never claim wording.
* Champion faster but exceeds `resources.cap_gb` (part 34): refused at the
  evaluation cascade.
* Run interrupted during a heavy window: resumes from island checkpoint, and
  `evidence.json` is written only when the run finishes.
* Evidence forged by an agent: not fully detectable locally, so Tier 3 and the
  CI pipeline recompute tests and mutation scores.
* Commit mixes a non-algorithmic path and an algorithmic path: Mode B (`ultra`)
  is mandatory for the whole commit.
* Documentation-only commit (no code paths staged): no `GanitEvolve:` trailer
  is required.

## Module contract

No public API, data schema, setting, or MCP tool. The evidence record is a
JSON file on `/srv/data` read by `tools/hooks/check-readiness.sh` (rule R13)
and by Tier 3.

## Open questions

None. The owner accepted ADR-0070 on 2026-12-02 and ADR-0086 on 2026-12-03.
Build order follows part 33 (ADR-0089).
