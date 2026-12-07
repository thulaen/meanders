---
name: openevolve
description: Zero-skip evolutionary coding skill using the open-source OpenEvolve framework (Apache-2.0, Python 3.10+, host-only) for every coding task in Standard or Ultra mode under resources.cap_gb, 100% tests/coverage, and >= 90% mutation score (ADR-0111, ADR-0098).
---

# OpenEvolve

Run this skill autonomously on **every** coding task (`*.java`, `*.ts`, `*.tsx`,
`*.php`, and `tools/hooks/**/*.sh` excluding `tools/hooks/tests/*`) with zero
skip paths (ADR-0111). `OpenEvolve: skipped (plumbing)` is permanently retired
and rejected. All agents (Claude Code, Antigravity, and others) execute
OpenEvolve directly; never ask the owner to run it manually.

## Hard rules

* **Apache-2.0 framework, host-only:** OpenEvolve is the open-source
  evolutionary coding framework (Apache-2.0, Python 3.10 or newer). It runs
  strictly as a host-side operator tool under
  `/srv/data/meanders/tools/openevolve`, with caches, workspaces, and archives
  under `/srv/data/meanders/openevolve/`, outside the repository. This is the
  narrow Rule 4 host-only exception of ADR-0111 (matching the host-only AWS CLI
  exception of ADR-0107). Repository code, `tools/`, `pipeline/`, `compose/`,
  `backend/`, `frontend/`, `xenforo/`, Dockerfiles, and every runtime service
  stay 100% Python-free.
* **Specification first (ADR-0031):** Evolve only inside approved module
  specifications and locked public interfaces.
* **Code limits (ADR-0069):** Every class stays within **300 lines**
  (`*.java`, `*.ts`, `*.tsx`, `*.php`), non-class scripts stay within **400
  lines**, and every code line stays within **80 characters**.
* **Never commit mid-evolution:** Evolution runs in scratch and archive state
  on `/srv/data/meanders/openevolve/` and never commits unvalidated candidates
  to `main`.
* **Prompt safety (ADR-0019, part 13):** Prompts may contain only repository
  source, the synthetic fixtures under `contracts/fixtures/synthetic-forum/`,
  and redacted error text. Real forum text, owner site names, credentials,
  tokens, and encrypted settings never enter a prompt.
* **Gates do not move (ADR-0111, part 15):** OpenEvolve only proposes
  candidates. Every candidate still passes the tiered gates, the 100 percent
  test and coverage bar, the mutation bar of ADR-0098, all mandatory reviews,
  and the diff-bound review receipt of ADR-0085.

## Two mandatory modes (ADR-0111, part 24)

The settings below are owned by part 27. Cite the names; never restate their
values here (ADR-0074).

### Standard mode (`"mode": "standard"`)

Required for non-algorithmic code (DTOs, Spring configuration beans, Flyway SQL
migrations, dashboard layout, simple CRUD controllers, and hook/tooling shell
scripts):

1. Read relevant Aegis lessons (F6; or latest gate results and GitHub Issues
   while Aegis is not yet built).
2. Declare pre-flight expected mutants and test references per edge case (F8).
3. Evaluate at least `openevolve.standard.min_candidates` distinct candidate
   implementations within the `openevolve.standard.iterations` budget, against
   clarity, complexity, allocation and latency, 100% test/coverage/fuzzing/PBT
   pass (F3), **>= 90% mutation score** (`gates.mutation.min_score`, ADR-0098;
   F4 recording `mutants_total`, `mutants_killed`, `surviving_mutants`, and
   `mutation_score_pct`), and all required reviews (F5).
4. Record the evaluated candidates (`candidates_evaluated`, length at least
   `openevolve.standard.min_candidates`) and `winning_candidate` in
   `${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/openevolve}/<run-id>/evidence.json`
   matching `git write-tree` (F1-F8, readiness rule R13).

### Ultra mode (`"mode": "ultra"`)

Required automatically whenever the staged diff contains
`// EVOLVE-BLOCK-START` or `EVOLVE-BLOCK-START`, or touches any algorithmic
path (`ranking`, `retrieval`, `embedding`, `nlp`, `knowledge`, `linkgraph`,
`searchmodel`, `contentmethods`, `linkmethods`, `meta`), or any
performance-sensitive hot path:

1. **Primary-source research (F10):** Record verified primary sources with
   clean-room notes (or `none_found: true` with search scope).
2. **Multi-island MAP-Elites archive (F11):** Maintain
   `openevolve.ultra.islands` isolated islands for `openevolve.ultra.iterations`
   generations under `/srv/data/meanders/openevolve/<run-id>/`, indexed by
   behavioral descriptors (p95 latency, allocation, complexity), checkpointing
   every generation.
3. **3-stage fail-fast cascade evaluator:**
   * **Stage 1 - Hard gates:** Java 25 (`--enable-preview`, ADR-0036), Error
     Prone, NullAway, unit tests, `jqwik`, mutation tests, and OPA/ADR-0017
     guardrails.
   * **Stage 2 - Performance and memory (JMH + JFR):** Hard-fail any candidate
     that threatens `resources.cap_gb` (part 34, ADR-0034).
   * **Stage 3 - Task fitness:** Score on held-out Meanders metrics (nDCG@10,
     Precision@6, recall@20, or F1) and update the Pareto frontier.
4. **Aegis reflection:** Sample elite parents, diverse inspirations, and Aegis
   lessons (ADR-0030) before each mutation.
5. **Safe champion promotion and holdout check (F12):** Validate against the
   locked final holdout set (`holdout.regressed: false`, `kept: "champion"` or
   `"baseline"`), run all applicable review skills (including an independent
   `adversarial-review` subagent), and record the diff-bound review receipt
   (ADR-0085).

Both modes are seeded by `openevolve.seed` (owned by part 27) so a run
reproduces. `openevolve.model.endpoint` names the model endpoint;
`openevolve.timeout_minutes` bounds a run.

## Evidence record and output

Write `${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/openevolve}/<run-id>/evidence.json`
following the exact part 24 schema before committing, record all review PASS
verdicts with `tools/hooks/review-receipt.sh`, and include
`OpenEvolve: <run-id>` in the commit message. Report:

* Run ID, mode (`standard` or `ultra`), target module/files, and evidence path
  under `/srv/data/meanders/openevolve/`.
* Evaluated candidates and winning candidate (Standard) or baseline vs.
  champion metrics across Stage 2 and Stage 3 plus locked holdout (Ultra).
* Confirmation that all tests, mutation checks, review skills, and R13 passed.
