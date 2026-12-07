# Foresight workflow

Status: Approved by the owner on 2026-12-07 (ADR-0111, ADR-0095, ADR-0097, ADR-0098, ADR-0104)
Part: 24 of the Meanders specification
Related: [part 15](15-quality-gates.md), [part 23](23-aegis-and-quality-loop.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0030](../adr/0030-aegis-defect-and-lessons-system.md),
[ADR-0023](../adr/0023-docker-compose-deployment.md),
[ADR-0049](../adr/0049-mutation-testing-gate.md),
[ADR-0085](../adr/0085-review-receipts-and-ci-backstop.md),
[ADR-0098](../adr/0098-ninety-percent-mutation-bar-hundred-percent-all-other-gates.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[ADR-0111](../adr/0111-openevolve-mandatory-workflow.md)

## Purpose

Every coding task runs the open-source OpenEvolve evolutionary coding framework
with zero skip paths (ADR-0111) so an agent writes code that passes every test
at 100 percent, meets the 90 percent mutation bar
(`gates.mutation.min_score`, ADR-0098), checks Aegis lessons, and passes every
review before the commit. This part defines the two mandatory execution modes,
the host-only runtime, the evidence record schema, and readiness rule R13.

## Host-only runtime (ADR-0111, part 34)

OpenEvolve is Python, so it runs strictly as a host-side operator tool and
never inside repository code, `tools/`, `pipeline/`, `compose/`, `backend/`,
`frontend/`, `xenforo/`, Dockerfiles, or any runtime service. This is the
narrow Rule 4 exception of ADR-0111, matching the host-only AWS CLI exception of
ADR-0107.

* The tool, its Python virtual environment, its dependencies, and its caches
  live under `/srv/data/meanders/tools/openevolve` and
  `/srv/data/meanders/openevolve/`, outside the repository (ADR-0013,
  ADR-0019).
* It runs inside the Dell's heavy or day budget as an extra-container-class job
  under Part 34's admission rules and never runs while a heavy job or a weekend
  stage holds the window.
* The agent invokes it; the owner never runs it by hand.

## Two mandatory modes (ADR-0111, ADR-0098)

Skipping is permanently rejected by the commit hook and Tier 3. Every code
commit (`*.java`, `*.ts`, `*.tsx`, `*.php`, and `tools/hooks/**/*.sh` excluding
`tools/hooks/tests/*`) carries `OpenEvolve: <run-id>` and runs one of two modes:

* **Standard mode (`"mode": "standard"`):** Mandatory for non-algorithmic code
  (DTOs, Spring configuration beans, SQL migrations, dashboard layout, simple
  CRUD controllers, and hook/tooling shell scripts). It runs a small iteration
  budget (`openevolve.standard.iterations`, owned by part 27), evaluates at
  least `openevolve.standard.min_candidates` distinct candidate
  implementations against clarity, complexity, allocation and latency, 100
  percent test and coverage pass (F3), `>= 90` percent mutation score (F4,
  ADR-0098), and all required reviews (F5). It reads Aegis lessons (F6),
  declares pre-flight expected mutants per edge case (F8), and records the
  evaluated candidates and winning candidate in `evidence.json`. It does not run
  multi-island search or holdout verification (F10–F12).
* **Ultra mode (`"mode": "ultra"`):** Mandatory for algorithmic, ranking,
  retrieval, embedding, NLP, knowledge-graph, link-graph, search-model,
  content or link method, meta-algorithm, or performance-sensitive code. It is
  triggered automatically whenever a staged diff contains
  `EVOLVE-BLOCK-START` or `// EVOLVE-BLOCK-START`, or touches any path under
  `ranking`, `retrieval`, `embedding`, `nlp`, `knowledge`, `linkgraph`,
  `searchmodel`, `contentmethods`, `linkmethods`, or `meta`. It runs multi-island
  MAP-Elites evolution (`openevolve.ultra.iterations` and
  `openevolve.ultra.islands`, owned by part 27) and enforces all rules F1
  through F13 (clean-room research, multi-island evolution, and locked holdout
  non-regression).

Both modes are seeded by `openevolve.seed` (owned by part 27) so a run
reproduces.

## Prompt safety and privacy (ADR-0019, part 13)

* Prompts may contain only repository source, the synthetic fixtures under
  `contracts/fixtures/synthetic-forum/`, and redacted error text.
* Real forum text, owner site names, credentials, tokens, and encrypted settings
  never enter a prompt.
* `openevolve.model.endpoint` (owned by part 27) names the model endpoint. The
  default is a local OpenAI-compatible endpoint on the Dell, so no code leaves
  the home network. An external endpoint is an owner decision recorded in
  settings, and the allowlist egress proxy of part 4 governs the traffic.
* API keys live in the encrypted settings, are passed by the host wrapper, and
  never appear in the repository, logs, or evidence files.

## Evidence record

An OpenEvolve run writes
`${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/openevolve}/<run-id>/evidence.json`
(always on `/srv/data`, outside the repository) before the commit. It never
holds site names, secrets, or private details (ADR-0019).

Required JSON schema (flat top-level keys parseable by bash/awk/jq without
Python; the eleven core review keys are required in `GATE_VERSION` `0.10.0+`
per ADR-0104, and the mutation fields satisfy the 90 percent bar of ADR-0098):

```json
{
  "schema_version": 2,
  "run_id": "<alphanumeric-id>",
  "mode": "standard",
  "openevolve_version": "<pinned version>",
  "seed": 42,
  "iterations": 10,
  "islands": 1,
  "model_endpoint": "local",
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

* **F1 Record.** The run id in the `OpenEvolve:` trailer matches
  `^[A-Za-z0-9._-]{1,64}$` (no `..` or path separators) and names an existing
  `evidence.json` record under the evidence directory.
* **F2 Tree.** `tree_hash` equals `git write-tree` of the staged index (or
  `git rev-parse <sha>^{tree}` for `--commit <sha>`).
* **F3 Tests.** `tests_passed` is `true`.
* **F4 Mutants (ADR-0098).** `evidence.json` records `mutants_total`,
  `mutants_killed`, `surviving_mutants`, and `mutation_score_pct`. Let
  `non_equiv = mutants_total - len(equivalent_mutants)`. When `non_equiv == 0`,
  F4 fails closed unless `mutants_total == 0` with an explicit pre-flight
  explanation; otherwise `mutants_killed + surviving_mutants == non_equiv`,
  `mutants_killed * 100 >= 90 * non_equiv`, and `mutation_score_pct >= 90`
  (matching `gates.mutation.min_score` in part 15). Every entry in
  `equivalent_mutants` carries a non-empty `reason` string. Historical commits
  recorded before `GATE_VERSION` `0.8.0` without `mutation_score_pct` remain
  accepted during `--commit` verification.
* **F5 Reviews.** `reviews` holds `"PASS"` for every review token in the
  commit's `Reviews:` and `Domain-Reviews:` trailers.
* **F6 Lessons.** `lessons_checked` is a non-empty list naming the Aegis
  lessons (or pre-Aegis gate results and issues) read before the work.
* **F7 Zero-skip (two modes).** Skipping is forbidden on every code commit
  (ADR-0111). `mode` must be `"standard"` or `"ultra"`. In `"standard"` mode,
  `candidates_evaluated` holds at least `openevolve.standard.min_candidates`
  distinct candidate implementations and `winning_candidate` names the selected
  winner. If the staged diff contains `EVOLVE-BLOCK-START` or touches any
  algorithmic path (`ranking`, `retrieval`, `embedding`, `nlp`, `knowledge`,
  `linkgraph`, `searchmodel`, `contentmethods`, `linkmethods`, `meta`), `mode`
  must be `"ultra"`.
* **F8 Pre-flight.** `preflight_mutants` is non-empty and lists expected
  mutants (and test references) per edge case before code is committed.
* **F9 Backstop & clean-room Tier 3 CI mode (Gap 233 / ADR-0097).** In
  clean-room Tier 3 CI (`MEANDERS_CI=1` / `--ci`), where the untracked local
  `${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/openevolve}` directory is
  absent, `rules-r13.sh` validates the `OpenEvolve:` trailer syntax and bans
  skip markers without failing closed on the missing local directory, while
  Tier 3 CI detects algorithmic Ultra mode paths and directly recomputes 100
  percent tests and coverage and `>= 90` percent changed-module mutation on the
  checked-out commit.
* **F10 Research (Ultra mode).** `research` is non-empty and lists primary
  sources read, each with a clean-room note, or explicitly states that none was
  found.
* **F11 Improvement (Ultra mode).** `evolution` records `islands >= 1`,
  `generations >= 1`, `candidates >= 1`, and baseline versus champion metrics
  (latency, memory, and task metrics).
* **F12 Holdout (Ultra mode).** `holdout.regressed` is `false` and
  `holdout.kept` is `"champion"` or `"baseline"`. When no candidate beats the
  baseline, the baseline stays and `holdout.kept` is `"baseline"`.
* **F13 Mode enforcement.** Any commit triggering Ultra mode (F7) with
  `"mode": "standard"` or missing F10–F12 is rejected.
* **F14 Prompt privacy.** A run whose recorded `model_endpoint` is not the
  local endpoint must have an owner-recorded endpoint setting, and its evidence
  record must not contain forum text, site names, credentials, or tokens
  (ADR-0019).

## Test cases

1. Trailer names a run id with no record, expect refused (F1).
2. Record made for an earlier tree (`tree_hash` mismatch), expect refused (F2).
3. Record with `tests_passed: false`, expect refused (F3).
4. Record with `mutation_score_pct: 89` (`17/19` killed, below 90 percent) or
   an equivalent mutant with an empty reason, expect refused (F4, ADR-0098).
5. Record with `mutants_total: 21`, 1 equivalent mutant with a written reason,
   `mutants_killed: 18`, `surviving_mutants: 2`, and `mutation_score_pct: 90`
   (`18/20` non-equivalent killed), expect accepted (F4, ADR-0098).
6. Commit claims a review token in `Reviews:` or `Domain-Reviews:` without a
   `"PASS"` entry in `reviews`, expect refused (F5).
7. Record with empty `lessons_checked`, expect refused (F6).
8. Code commit carrying a skip marker (including on a DTO or hook script),
   expect refused (F7).
9. Valid Standard mode record with at least the minimum number of evaluated
   candidates and a `winning_candidate` for a non-algorithmic staged tree,
   expect accepted (F1–F8); a Standard record with fewer than the minimum
   candidates or missing `winning_candidate`, expect refused (F7).
10. Push of a commit that fails clean-room CI trailer validation or recomputed
    tests, coverage, or mutation fails Tier 3, while a valid commit passes
    `MEANDERS_CI=1` without the local evidence directory (F9, Gap 233 /
    ADR-0097).
11. Ultra mode target with a record missing `research`, expect refused (F10).
12. Ultra mode record with `holdout.regressed: true`, expect refused (F12).
13. Ultra mode record where no candidate beat the baseline
    (`kept: "baseline"`, `regressed: false`), expect accepted (F12).
14. Algorithmic path or `EVOLVE-BLOCK-START` diff submitted with
    `"mode": "standard"` or missing `evolution` or `holdout`, expect refused
    (F13).
15. Record with empty `preflight_mutants`, expect refused (F8).
16. Record naming a non-local `model_endpoint` without an owner-recorded
    endpoint setting, or containing a token or real forum text, expect refused
    (F14).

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
  mutation run still fails whenever the score drops below
  `gates.mutation.min_score` (ADR-0049, ADR-0098).
* No primary source found for an Ultra mode target: `research` records
  `none_found: true` with search scope, and evolution still searches islands.
* Research idea covered by a patent claim: the clean-room rule applies; the
  record keeps only the published idea and the clean-room note, never claim
  wording.
* Champion faster but exceeds `resources.cap_gb` (part 34): refused at the
  evaluation cascade.
* Run interrupted during a heavy window: resumes from the island checkpoint,
  and `evidence.json` is written only when the run finishes.
* Evidence forged by an agent: not fully detectable locally, so Tier 3 and the
  CI pipeline recompute tests and mutation scores.
* Commit mixes a non-algorithmic path and an algorithmic path: Ultra mode is
  mandatory for the whole commit.
* Documentation-only commit (no code paths staged): no `OpenEvolve:` trailer is
  required.
* The OpenEvolve tool is missing or its virtual environment is broken: the run
  fails closed, the agent repairs the host tool, and no commit is made.

## Module contract

No public API, data schema, setting, or MCP tool. The evidence record is a JSON
file on `/srv/data` read by `tools/hooks/check-readiness.sh` (rule R13) and by
Tier 3.

## Open questions

None. The owner accepted ADR-0111 on 2026-12-07. Build order follows part 33
(ADR-0089).
