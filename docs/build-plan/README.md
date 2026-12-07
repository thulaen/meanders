# Meanders Atomic Build Plan (Stages B0.5 to B5)

Status: Approved by the owner on 2026-12-07 (ADR-0089, ADR-0097, ADR-0098, ADR-0099, ADR-0100, ADR-0103, ADR-0104, ADR-0105, ADR-0107, ADR-0108, ADR-0109)
Authoritative parent: [Part 33: Build order and maintenance](../spec/33-build-order-and-maintenance.md)

## Purpose

Under [ADR-0099](../adr/0099-atomic-400k-context-build-task-decomposition.md),
every build stage after `B0` (`B0.5` through `B5`) is decomposed into small,
self-contained atomic tasks that each complete cleanly inside a single
**400,000-token context window** (targeting `80k to 280k` tokens so at least 30
percent headroom remains for reading, coding, `GanitEvolve`, and all mandatory
reviews). No task spans multiple days, and no task depends on prior chat
history.

## Stage Summary (221 Atomic Tasks)

| Stage | Plan file | Atomic tasks | Exit gate | Scope summary |
|---|---|---|---|---|
| B0.5 | [B0.5-pipeline-and-host.md](B0.5-pipeline-and-host.md) | 16 (`B0.5-01` to `B0.5-15` + `B0.5-EXIT`) | `B0.5-EXIT` | Dell toolchain on `/srv/data`, host/cgroup/UPS hardening, egress proxy, `meanders-ctl`, 3 spikes, Tier 3 Dagger CI, path protection |
| B1 | [B1-walking-skeleton.md](B1-walking-skeleton.md) | 20 (`B1-01` to `B1-19` + `B1-EXIT`) | `B1-EXIT` | Gradle build, synthetic bootstrap corpus, `kernel`/`security`/`observability`/`settings`/`storage`/`jobs`/`operations`, 16-service Compose stack, Slice 1 BDD, measurement harness |
| B2 | [B2-data-and-retrieval.md](B2-data-and-retrieval.md) | 27 (`B2-01` to `B2-26` + `B2-EXIT`) | `B2-EXIT` | `modelhub`, `xenforo`, `google`, `nlp` (CoreNLP subprocess + Qwen BPE + streaming late chunking), `embedding`, `knowledge`, `linkgraph`, `retrieval` (zero BM25), `policy` (OPA/Z3/ADR-0056/ADR-0063), `searchmodel`, Slice 2/3 BDD |
| B3 | [B3-engines-and-decisions.md](B3-engines-and-decisions.md) | 104 (`B3-01` to `B3-103` + `B3-EXIT`) | `B3-EXIT` | `settings.yaml` extractor/codegen, engine APIs/SPIs, 70 single-family modules (`C1`–`C20`, `L1`–`L30`, `M1`–`M20`), `ranking`, `meta` (`autotuner` + ADR-0059 synthesis), `ledger`, `bridge`, `xenforo/` PHP add-on, Slice 4/5/6 BDD |
| B4 | [B4-surfaces-and-aegis.md](B4-surfaces-and-aegis.md) | 28 (`B4-01` to `B4-27` + `B4-EXIT`) | `B4-EXIT` | `mcp` (taint barrier, Approval Inbox, Diagnostic MCP), `web` backend REST/SSE/OpenAPI + all 14 `frontend/` dashboard pages (WCAG 2.2 AA), isolated `backend/aegis/` service & weekend runner, 24-hour 16-service soak, Slice 7 BDD |
| B5 | [B5-hardening-and-release.md](B5-hardening-and-release.md) | 26 (`B5-01` to `B5-25` + `B5-EXIT`) | `B5-EXIT` | 4-language mutation audit, Jazzer fuzzing, Gatling load, chaos/fault injection, Runbooks 1–12 drills, N-1 Flyway check, SBOM/signing, flag graduation & gain-rule eval, enterprise linking SLO spikes (Gaps 262–265), enterprise judgement upgrades (Gaps 266–272), defect-reduction and airtight-review spikes (Gaps 273–275), all 7 release gates |
| **Total** | **6 stage files** | **221 atomic tasks** | **6 exit gates** | **Complete Release 1 (`700` methods, `275` gaps closed)** |

## Six Invariants for Every Task (ADR-0099)

1. **400k-token ceiling:** Every task targets `80k to 280k` tokens and never
   exceeds `400k` tokens including reading required docs, implementing code and
   tests, running `GanitEvolve`, and running all mandatory core (`10` in
   `0.7.0`–`0.9.0`; `11` adding `jit-tests` in `0.10.0+`, ADR-0104) + required domain
   reviews.
2. **Single-commit scope:** Each task lands as one focused commit directly on
   `main` (`<= 400` non-test changed lines, `<= 300` lines/class, `<= 400`
   lines/non-class script, `<= 80` chars/line per ADR-0069).
3. **One method family per task in Stage B3:** Every one of the 70 method
   families (`C1`–`C20`, `L1`–`L30`, `M1`–`M20`) is its own atomic task (`B3-03`
   to `B3-72`). Never bundle two method families into one session.
4. **Zero hidden context:** Every task card explicitly lists `Task ID`,
   `Stage`, `Depends On`, `Owning Module / Paths`, `Required Reading`,
   `REQ IDs`, `Deliverable`, `Verification Commands`, and `Est. Context Budget`.
5. **Fresh-session resumability:** Any coding agent (Claude Code, Antigravity,
   or another agent) can open a brand-new session, read `AGENTS.md` + the single
   task card + its `Required Reading`, complete the task, and push cleanly.
6. **Strict stage-gate discipline:** No task in Stage `N+1` starts until Stage
   `N`'s `*-EXIT` task passes at **100 percent** on every unit, integration,
   E2E, smoke, contract, fuzzing, property-based test, code coverage, static
   analysis, accessibility, and readiness gate, and **>= 90 percent** on
   mutation testing (`gates.mutation.min_score`, ADR-0098).

## Fresh-Session Agent Execution Runbook

Run these exact steps for every atomic task:

1. **Sync and check health:** Run `git pull --rebase`, run
   `bash tools/hooks/check-heavy-gate.sh` (ADR-0100: any failed heavy run or
   unreviewed heavy-run fault/finding blocks all commits, pushes, and releases
   globally until fixed locally and re-run green or explicitly overridden by
   the owner), and check Aegis (or latest gate results and open P0/P1 GitHub
   Issues through Stage B3 per ADR-0089). Fix any open P0/P1 or heavy-run block
   first.
2. **Claim the task:** Open or claim the task's GitHub Issue (`<Task ID>`) and
   check `docs/ownership.md` so no second agent edits the same paths in
   parallel.
3. **Read only what is listed:** Load only the files listed under `Required
   Reading` on the task card (plus the owning module's existing public API if
   already built). Do not load unrelated spec parts or method families.
4. **Run GanitEvolve (zero-skip, ADR-0086, ADR-0098):**
   * Use **Mode A (`standard`)** for non-algorithmic tasks (`>= 2` candidate
     implementations evaluated).
   * Use **Mode B (`ultra`)** automatically for any task touching algorithmic
     paths (`ranking`, `retrieval`, `embedding`, `nlp`, `knowledge`,
     `linkgraph`, `searchmodel`, `contentmethods`, `linkmethods`, `meta`) or
     containing `// EVOLVE-BLOCK-START`.
   * Write `${MEANDERS_EVIDENCE_DIR:-/srv/data/meanders/ganitevolve}/<run-id>/evidence.json`
     matching `git write-tree` with `tests_passed: true`, `mutants_total`,
     `mutants_killed`, `surviving_mutants`, and `mutation_score_pct >= 90`
     (`GATE_VERSION` `0.8.0+`).
5. **Verify 100% gates + >= 90% mutation:** Run every command listed in
   `Verification Commands`, annotate all changed code and test files with
   `REQ:` markers (R8/R9), update the `Code` cell in `docs/traceability/`
   (R10), and verify `check-staged.sh` and `check-readiness.sh --all`.
6. **Run all reviews and record receipt:** Run all mandatory core reviews (`10`
   in `0.7.0`–`0.9.0`; `11` adding `jit-tests` in `0.10.0+`, ADR-0104) plus every
   skill reported by `bash tools/hooks/review-receipt.sh required --domain-only`.
   Run `adversarial-review` in a **fresh independent subagent** with a distinct
   session ID. Record all `PASS` verdicts via `tools/hooks/review-receipt.sh`.
7. **Commit and push:** Commit directly to `main` with `Reviews:`,
   `Domain-Reviews:`, `Spec:`, and `GanitEvolve:` trailers (plus
   `Owner-Approval: ADR-NNNN` only if approved hook/skill files change), run
   `git pull --rebase && git push` (or let `auto-sync-github.sh` fast-forward
   sync `main`), and close the task issue.
8. **Minimum 2 subagents per task and max-2 concurrency cap (`ADR-0104`, `ADR-0105`, `ADR-0108`, `ADR-0109`):** Every agent across
   Gemini (`AGENTS.md`), Claude Code (`CLAUDE.md`), and Codex (`CODEX.md`)
   orchestrates at least **2 distinct subagents per task** with non-overlapping
   roles (verified via `>= 2` distinct session IDs across `author_session` and
   recorded path-required `skill=` lines in `0.10.0+` review receipts; for
   example: `1. Author / Implementation Worker` + `2. Independent Review &
   Adversarial Reviewer` whose session ID differs from `author_session`, plus
   optional sequential specialist or helper workers), enforces a hard cap of
   **at most 2 running subagents at a time in total**
   (`process.max_concurrent_subagents`, counting the active orchestrator/worker
   plus any active nested, worker, or review subagent: `1` active
   orchestrator/worker + `<= 1` active reviewer/helper at a time, running
   additional reviewers sequentially one at a time so zero mandatory core or
   domain reviews are ever skipped, including the explicit runtime errors and
   crash paths check in `code-review` and `qa-review` (`ADR-0109`) and the
   explicit test fixtures check in `tdd-review` (`ADR-0110`)), uses `<= 5m` subagent
   watchdogs strictly as non-destructive liveness checks ("re-arm if healthy,"
   with zero timeout on agent thinking, coding, writing docs, or reviewing),
   and never lets two subagents edit the same file concurrently.
9. **Enforce `<= 15m` target / `<= 30m` hard SLA, `<= 3m` Dell promotion, and `<= €50/mo` AWS CodeBuild guard (`ADR-0104`, `ADR-0105`, `ADR-0107`):**
   Dell keeps only `<= 3m` local test loops (`flock -n` overflows to AWS
   CodeBuild when busy), while promoted heavy suites, code/hook/pipeline/release
   pushes, and full suites run serverlessly on AWS CodeBuild in `eu-west-1`
   (`BUILD_GENERAL1_2XLARGE` `72 vCPUs / 144 GiB RAM / 824 GB NVMe SSD` +
   per-second `BUILD_LAMBDA_10GB` for docs-only pushes, 3-layer warm cache,
   all 8 accelerators, `<= 15m` warn/auto-split, `<= 30m` hard SLA, `45m` AWS
   kill-switch, `5m` hung-test stall killer, immediate post-upload exit, full
   defect-capture mode with `batch.fast-fail: false` / `--continue` / full-run
   mutation, dual `€35` warn / `€45` Dell fallback / AWS Budgets 95% IAM deny
   at `€50/mo`, and compact 7-day / `2 GB` pruning).

## Cross-Stage Dependency Order

```mermaid
flowchart LR
  B0["B0: Spec Readiness (Done)"] --> B05["B0.5: Pipeline & Host (16 tasks)"]
  B05 --> B1["B1: Walking Skeleton (20 tasks)"]
  B1 --> B2["B2: Data & Retrieval (27 tasks)"]
  B2 --> B3["B3: Engines & 700 Methods (104 tasks)"]
  B3 --> B4["B4: Surfaces & Aegis (28 tasks)"]
  B4 --> B5["B5: Hardening & Release (26 tasks)"]
```
