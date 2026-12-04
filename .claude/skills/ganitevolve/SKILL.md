---
name: ganitevolve
description: Zero-skip evolutionary coding agent skill (clean-room inspired by AlphaEvolve) mandatory for every coding task in Mode A (Standard Evolution) or Mode B (Full Ultra Evolution) under resources.cap_gb, 100% tests/coverage, and >= 90% mutation score (ADR-0038, ADR-0070, ADR-0086, ADR-0098).
---

# GanitEvolve

Run this skill autonomously on **every** coding task (`*.java`, `*.ts`, `*.tsx`,
`*.php`, and `tools/hooks/**/*.sh` excluding `tools/hooks/tests/*`) with zero
skip paths (ADR-0086). `GanitEvolve: skipped (plumbing)` is permanently retired
and rejected. All agents (Claude Code, Antigravity, and others) execute
`GanitEvolve` directly; never ask the owner to run it manually.

## Hard rules

* **Zero Python, zero paid model APIs:** The active coding agent on the
  owner's subscription acts as the evolutionary mutator. All evaluation,
  archive storage, evidence records, and benchmarking run on
  `${MEANDERS_EVIDENCE_DIR:-{DATA_ROOT}/ganitevolve}/` (always on `/srv/data`,
  outside the repository; ADR-0019).
* **Specification first (ADR-0031):** Evolve only inside approved module
  specifications and locked public interfaces.
* **Code limits (ADR-0069):** Every class stays within **300 lines**
  (`*.java`, `*.ts`, `*.tsx`, `*.php`), non-class scripts stay within **400
  lines**, and every code line stays within **80 characters**.
* **Never commit mid-evolution:** Evolution runs in scratch/archive state on
  `{DATA_ROOT}/ganitevolve/` and never commits unvalidated candidates to `main`.

## Two mandatory modes (ADR-0086, part 24)

### Mode A — Standard Evolution (`"mode": "standard"`)

Required for non-algorithmic code (DTOs, Spring configuration beans, Flyway SQL
migrations, dashboard layout, simple CRUD controllers, and hook/tooling shell
scripts):

1. Read relevant Aegis lessons (F6; or latest gate results and GitHub Issues
   while Aegis is not yet built).
2. Declare pre-flight expected mutants and test references per edge case (F8).
3. Evaluate at least **2–3 distinct candidate implementations** against clarity,
   complexity, allocation/latency, 100% test/coverage/fuzzing/PBT pass (F3),
   **>= 90% mutation score** (`gates.mutation.min_score`, ADR-0098; F4 recording
   `mutants_total`, `mutants_killed`, `surviving_mutants`, and
   `mutation_score_pct`), and all required reviews (F5).
4. Record the evaluated candidates (`candidates_evaluated`, length `>= 2`) and
   `winning_candidate` in
   `${MEANDERS_EVIDENCE_DIR:-{DATA_ROOT}/ganitevolve}/<run-id>/evidence.json`
   matching `git write-tree` (F1–F8, readiness rule R13).

### Mode B — Full Ultra Evolution (`"mode": "ultra"`)

Required automatically whenever the staged diff contains
`// EVOLVE-BLOCK-START` or touches any algorithmic path (`ranking`, `retrieval`,
`embedding`, `nlp`, `knowledge`, `linkgraph`, `searchmodel`, `contentmethods`,
`linkmethods`, `meta`), or any performance-sensitive hot path:

1. **Primary-source research (F10):** Record verified primary sources with
   clean-room notes (or `none_found: true` with search scope).
2. **Multi-island MAP-Elites archive (F11):** Maintain isolated islands under
   `{DATA_ROOT}/ganitevolve/<run-id>/`, indexed by behavioral descriptors
   (p95 latency, allocation, complexity), checkpointing every generation.
3. **3-stage fail-fast cascade evaluator:**
   - **Stage 1 — Hard gates:** Java 25 (`--enable-preview`, ADR-0036), Error
     Prone, NullAway, unit tests, `jqwik`, mutation tests, and OPA/ADR-0017
     guardrails.
   - **Stage 2 — Performance & memory (JMH + JFR):** Hard-fail any candidate
     that threatens `resources.cap_gb` (part 34, ADR-0034).
   - **Stage 3 — Task fitness:** Score on held-out Meanders metrics (nDCG@10,
     Precision@6, recall@20, or F1) and update the Pareto frontier.
4. **Aegis reflection:** Sample elite parents, diverse inspirations, and Aegis
   lessons (ADR-0030) before each mutation.
5. **Safe champion promotion & holdout check (F12):** Validate against the
   locked final holdout set (`holdout.regressed: false`, `kept: "champion"` or
   `"baseline"`), run all applicable review skills (including an independent
   `adversarial-review` subagent), and record the diff-bound review receipt
   (ADR-0085).

## Evidence record and output

Write `${MEANDERS_EVIDENCE_DIR:-{DATA_ROOT}/ganitevolve}/<run-id>/evidence.json`
following the exact part 24 schema before committing, record all review PASS
verdicts with `tools/hooks/review-receipt.sh`, and include
`GanitEvolve: <run-id>` in the commit message. Report:

* Run ID, mode (`standard` or `ultra`), target module/files, and evidence path
  under `{DATA_ROOT}/ganitevolve/`.
* Evaluated candidates and winning candidate (Mode A) or baseline vs. champion
  metrics across Stage 2 and Stage 3 + locked holdout (Mode B).
* Confirmation that all tests, mutation checks, review skills, and R13 passed.
