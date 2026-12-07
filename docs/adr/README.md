# Architecture decision records

Each file records one significant decision. Copy `0000-template.md` for a new
one. An accepted ADR changes only by a new ADR that supersedes it.

## Index

| ADR | Decision |
|---|---|
| 0001 | First release scope and phase order |
| 0002 | Release gates six and seven |
| 0003 | Interim ranking gate and agent-made labels |
| 0004 | Pull-based forum sync |
| 0005 | Meanders does not use DataForSEO |
| 0006 | Meanders never publishes articles |
| 0007 | The second project is out of scope |
| 0008 | mcp-remote bridge for Windows |
| 0009 | OpenSearch is the only vector store |
| 0010 | Apache AGE for the knowledge graph |
| 0011 | Docker Engine with Testcontainers and seven-day pruning |
| 0012 | Source Sans 3 as the interface font |
| 0013 | Drive layout and external backups |
| 0014 | Patent research starts with the family list |
| 0015 | Review skills and hooks before specification approval |
| 0016 | Process decisions for part 17 |
| 0017 | Method catalog approval, balance rules and research rules |
| 0018 | Add the search-model module and new data sources |
| 0019 | License under the GPL and keep the owner's sites out of the repository |
| 0020 | Search-model decisions: phasing, full automation and no freezes |
| 0021 | Library licences and versions checked on 2026-12-02 |
| 0022 | Use Java SE 25 LTS |
| 0023 | Deploy with Docker Compose so the stack can move between PCs |
| 0024 | Take selected ideas from the retired design pack |
| 0025 | Enterprise Spring Boot, Apache, and Java 25 stack additions |
| 0026 | Infrastructure decisions left open by ADR-0023 |
| 0027 | Release engineering decisions |
| 0028 | Feature flags with OpenFeature |
| 0029 | Owner approval of the specification |
| 0030 | Aegis, the defect and lessons system |
| 0031 | Specification readiness before any code |
| 0032 | 100 percent pass bar and waivers |
| 0033 | Dagger pipeline in TypeScript |
| 0034 | Dell memory cap, observability stack and the role of the second machine |
| 0035 | Java vendor, release signing and sibling-link rule |
| 0036 | Amend ADR-0025 for 13 GB cap, math library split, and Java 25 preview |
| 0037 | Expand mandatory and domain review skills to 28 non-overlapping skills |
| 0038 | Add GanitEvolve evolutionary coding skill and require agents to run all skills autonomously |
| 0039 | Path-aware hard-blocking commit hook for all 28 review skills |
| 0040 | Make GanitEvolve a mandatory step in every coding workflow |
| 0041 | Owner confirms the proposed defaults of the closing pass |
| 0042 | Readiness check and its hook changes |
| 0043 | Pre-push hook handles SHA-256 object ids |
| 0044 | Reliability engineering upgrade, checkpointing, recovery, and anti-OOM guardrails |
| 0045 | RotatE and ComplEx knowledge graph embeddings (techniques 29 and 30) |
| 0046 | Conformal prediction layer for link suggestions and duplicate verdicts |
| 0047 | Active learning acquisition for the labeled set |
| 0048 | Position-bias corrected click modeling for learning to rank |
| 0049 | Mutation testing gate in Tier 2 |
| 0050 | Spec-level traceability gate from gaps to code |
| 0051 | Multi-objective autotuner with Pareto frontier |
| 0052 | Learned sparse retrieval replacing BM25 across OpenSearch hybrid search |
| 0053 | Temporal knowledge graph with valid-time edges |
| 0054 | SMT-checked policy invariants in the policy engine |
| 0055 | Adaptive degradation ladder under the 13 GB memory cap |
| 0056 | Owner preference model for per-site policy defaults |
| 0057 | Interleaving evaluation for live link suggestions through the add-on |
| 0058 | World model and Monte Carlo tree search planning |
| 0059 | Self-improving method synthesis loop |
| 0060 | GraphRAG over the knowledge graph |
| 0061 | Budgeted test-time reasoning cascade |
| 0062 | RLAIF judge harness with rubric, owner audits, and bias checks |
| 0063 | Process reward verifier for multi-step plans |
| 0064 | LoRA adapter continual learning with model merging and rollback |
| 0065 | Synthetic query and clickstream generation for cold start |
| 0066 | Agentic episodic memory for coding agents in Aegis |
| 0067 | Ban WebAssembly (WASM) and preserve compile-time method loading |
| 0068 | Self-healing operations loop with Temporal repair playbooks |
| 0069 | Ultra-quality engineering gates, anti-cheating checks, compile-time null safety, and blast-radius limits |
| 0070 | Evidence-bound GanitEvolve foresight workflow |
| 0071 | Hardening plan for agent-written code |
| 0072 | Part 23 readiness amendments from the build reviews |
| 0073 | Accept the method catalog recommendations |
| 0074 | Single source of truth for the specification |
| 0075 | One Compose project, no on-demand agents, and queue scope rules |
| 0076 | One balanced profile, the `0.6B` reranker only, and the app heap rule |
| 0077 | Evolution and compatibility policy |
| 0078 | Balanced profile states and the L12.9 model |
| 0079 | Staged weekend suites on the Dell |
| 0080 | Weekend run window, on-demand stages and priority |
| 0081 | Owner approval of parts 27 to 33 and the locked stack versions |
| 0082 | Method record traceability in the readiness check |
| 0083 | Retry, late-approval and plan-expiry setting ownership |
| 0084 | Method record setting ownership |
| 0085 | Review receipts bound to the staged patch, with a CI backstop |
| 0086 | Mandatory GanitEvolve on every coding task and hook/skill enforcement updates |
| 0087 | Heavy-window worker memory modes, 3.0 GB job cap, and degradation trigger alignment |
| 0088 | Modular monolith topology fixes, single ownership, outbox schema, and canonical repository layout |
| 0089 | Unified Day-1 build sequence reconciling ADR-0071, Part 33, and Part 23 |
| 0090 | Close all twelve method-record setting ownership conflicts |
| 0091 | 700-method catalog expansion, bounded autopilot weights, and two-speed execution |
| 0092 | Stanford CoreNLP in Heavy-JVM and two-speed chunking for llm-embed |
| 0093 | Full Grafana LGTM enterprise observability 24/7 inside 13.00 GB and Agent Diagnostic MCP Toolkit |
| 0094 | Maximum autonomy self-healing, prompt-injection barrier, and Async Approval Inbox |
| 0095 | Tenth mandatory core review (maintainability-review), GATE_VERSION 0.7.0, and multi-language mutation gates |
| 0096 | Closing 136 real-world hardening gaps (Gaps 97–232) in Release 1 |
| 0097 | Close 29 pre-coding blockers and real-world gaps (Gaps 233 to 261) and upgrade hooks to GATE_VERSION 0.8.0 |
| 0098 | 90 percent mutation testing pass bar while keeping 100 percent on all other quality gates |
| 0099 | Atomic 400k-token self-contained build task decomposition for Stages B0.5 to B5 |
| 0100 | Global zero-exception commit, push, and release blocking on heavy-run failures and flagged findings (GATE_VERSION 0.9.0) |
| 0101 | Local Dell-only backup target mode with optional `{BACKUP_HOST}` SSH expansion |
| 0102 | Narrow Rule 4 exception for `gcloud` CLI and optional ephemeral Spot VM guardrails |
| 0103 | Angular 22.3.2 with Material 3 Expressive, BBC GEL, GOV.UK, and Kraken palette |
| 0104 | 32-vCPU Spot standard, 5-min test blocks, auto-P0/Aegis, jit-tests, Meta Infer, test libraries, and auto-sync |
| 0105 | <= 3-min target, €50/mo GCP cap, 5-min watchdogs, enforced >= 5 subagents, and searchmodel -> linkmethods adaptation |
| 0106 | Hook test git-environment isolation, tamper guard, and temp-root refusal |
| 0107 | AWS CodeBuild in Ireland (`eu-west-1`) and full GCP removal |
| 0108 | Three-subagent floor (`>= 3` distinct sessions) and max-3 concurrency cap (`<= 3` running subagents, batched reviews) |
| 0109 | Explicit runtime errors and crash paths checklist (`code-review`, `qa-review`), two-subagent floor (`>= 2` distinct sessions), and max-2 concurrency cap (`<= 2` running subagents) |
| 0110 | Explicit test fixtures checklist (hermetic, realistic and schema-aligned, deterministic, redacted) in `tdd-review` |

## Where these decisions supersede the brief

The brief in `docs/handoff-brief.md` is the historical input document (edited
only for explicit owner-approved privacy or budget-citation updates per
ADR-0019, ADR-0074, and ADR-0076). Where an ADR changes it, the ADR wins.

| Brief text | Superseded by |
|---|---|
| Postgres 19 "with pgvector" (topology); pgvector open point | ADR-0009 |
| Knowledge graph on Postgres tables plus JGraphT; open AGE point | ADR-0010 |
| DataForSEO ownership; module 6 "and DataForSEO"; gaps 20 and 54 | ADR-0005 |
| Publishing path (gap 5); open question 6 | ADR-0006 |
| "Decided: all 96 gaps" | ADR-0005 (gaps 20 and 54 withdrawn) |
| Open questions 1 to 14 | ADR-0001 to ADR-0014 |
| Release gates 6 and 7 | ADR-0002 |
| "Every method is patent-inspired" (methods section) | ADR-0017 (three origins) |
| Per-method feature flags for every method (gap 69) | ADR-0017 (flags only hide unbuilt methods) |
| "Smile 3+ (licence)" rejected (technology table) | ADR-0018 (Smile allowed, conditional on the licence question) |
| Integrations limited to Search Console, GA4 and XenForo | ADR-0018 (adds Bing Webmaster, PageSpeed Insights, CrUX, the status feed and a forum crawl) |
| Module list of 23 modules | ADR-0018 (adds `search-model`) |
| ADR-0005 source list (Search Console, GA4, XenForo, own data) | ADR-0018 amends it |
| Site names, audience countries and topics in the brief and plugin files | ADR-0019 (replaced by placeholders) |
| 12 GB memory cap (hard constraints, runtime behavior, RAM budget) | ADR-0034 (13 GB) |
| "SonarQube self-hosted is out" and the quality gate tools | ADR-0034 (SpotBugs, PMD and CodeQL replace it) |
| Rule: no code until the owner approves the specification (AGENTS.md rule 1, ADR-0015 exception) | ADR-0031 (stricter, no exceptions) |
| Release gate and quality thresholds below 100 percent (part 15) | ADR-0032 |
| Backups on an external network share or NAS (ADR-0013) | ADR-0034 (the second machine, `{BACKUP_HOST}`); amended in part by ADR-0101 (local Dell-only default for initial deployment, `{BACKUP_HOST}` SSH mode kept configurable) |
| Java vendor and signing choices left open in ADR-0027 | ADR-0035 (Amazon Corretto 25; the pipeline signs with a key in the encrypted settings) |
| Repository public with no licence | ADR-0019, ADR-0020 (GPL-3.0-or-later) |
| ADR-0018 (licence question, competitor tracking) | ADR-0019 amends it |
| Autotuner: "Owner approval for large changes" | ADR-0020 (no approval gate, whole autotuner) |
| Autotuner: "Freeze during Google core updates" | ADR-0020 (no freezes; windows only flag data) |
| ADR-0001 Phase 1 scope | ADR-0020 supersedes it for search-model Steps A and B |
| Brief's "Smile 3+ (licence)" rejection | ADR-0021 (core libraries only, GPLv3) |
| Backend and technology table: "Java (current LTS ...)" | ADR-0022 (Java SE 25 LTS) |
| Hard constraints: Docker Desktop and WSL forbidden | ADR-0023 (allowed only as Docker Desktop's WSL 2 backend on a Windows host) |
| Ground rule 8: no Python and no WSL, anywhere | ADR-0023 (the Python ban stays; WSL only as that backend) |
| Runtime behavior: 12 GB cap through systemd and cgroups | ADR-0023 (per-service Compose limits, plus a parent cgroup on Linux hosts; part 4 specifies it) |
| Non-goal: nothing on the Windows PC beyond a browser and a bridge | ADR-0023 (the owner may choose to host the stack on a Windows PC) |
| ADR-0011: Docker Engine, not Docker Desktop | ADR-0023 (Docker Desktop is allowed on Windows hosts; the Dell stays Docker Engine) |
| Hard constraints "Where it runs" (everything on the Dell, the Windows PC only shows the dashboard) and the "Windows PC (thin)" section | ADR-0023 (the Dell stays the default host; these rows change only when the owner chooses a Windows host) |
| Hard constraints "RAM: Windows PC negligible" | ADR-0023 (not true for a Windows host, which needs its own memory budget) |
| Build section: "The Windows PC builds nothing" | ADR-0023 (pulled images are pinned; the application image build is decided in part 4) |
| "Scale-out" and "Future GPU worker" (workers register with the Dell) | ADR-0023 (a worker may be a container, and it still registers with the primary host) |
| Technology table: "Start-up and RAM" (AOT cache, native images) | ADR-0023 (not changed in principle; shipped inside the image) |
| BM25 lexical scoring in OpenSearch hybrid search, L1, and L7 | ADR-0052 (replaced by ONNX Learned Sparse + Dense + exact/phrase filters via RRF) |
| Restated budgets/settings across parts; `4B` reranker; "Ultra" tuning preset; overnight Compose profile | ADR-0074, ADR-0075, ADR-0076, ADR-0078 |
| Weekend reduced-product mode (8.0 GB / 5.0 GB) | ADR-0079, ADR-0080 (staged weekend suites S1–S6 <= 2.4 GB) |
| Framework/tool versions pinned only at build time | ADR-0081 (locked stack versions in Part 33) |
| Method traceability as 45 summary rows in Part 7 | ADR-0082 (45 per-family files in `docs/traceability/methods/`) |
| Text-only review trailers; `GanitEvolve: skipped (plumbing)` | ADR-0085 (patch-bound review receipts), ADR-0086 (mandatory GanitEvolve on every code task, zero skips) |
| Heavy-window JVM-only worker, 3.5 GB synthesis/judge jobs, Aegis weekend self-healing, raw-% degradation ladder | ADR-0087 (Heavy-JVM + Heavy-Native-AI worker overrides, <= 3.0 GB cap, `operations` self-healing, PSI/headroom ladder) |
| Part 25 latent cycle / per-schema outbox / split model registry / ambiguous repo folders | ADR-0088 (acyclic topology, `modelhub` registry, `observability` incidents, dedicated `outbox` schema, canonical layout) |
| Conflicting Day-1 order (ADR-0071 vs Part 33 vs Part 23 Aegis-first) | ADR-0089 (unified `B0 -> B0.5 -> B1..B5` build stages) |
| 12 deferred method-record setting-ownership conflicts | ADR-0090 (closed permanently with canonical names and stricter limits) |
| 450-method catalog; unweighted M2–M4; single-speed graph execution | ADR-0091 (700 methods in Release 1: `200 C + 300 L + 200 M`, bounded weights with `M1`/`M5` hard vetoes, two-speed execution, no C#) |
| 1k vs 8k `llm-embed` contradiction; no Stanford CoreNLP | ADR-0092 (full GPLv3 Stanford CoreNLP in `Heavy-JVM`; two-speed 1k daytime / 8k `Heavy-Native-AI` chunking) |
| OpenSearch log storage without Tempo/Loki; minimal agent MCP telemetry | ADR-0093 (full Grafana LGTM with 24/7 `loki` + `tempo` inside exact `13.00 GB` proof + Agent Diagnostic MCP Toolkit) |
| Dashboard approval on restarts/re-embeds/model delete; 15-min approval expiry | ADR-0094 (Maximum Autonomy self-healing & tuning, clean-session prompt-injection barrier, Async Approval Inbox) |
| 9 core reviews (`GATE_VERSION` 0.6.0); 45-family `FAM_RE`; unbudgeted TS/PHP & missing shell mutation harness | ADR-0095 (tenth core review `maintainability-review`, `GATE_VERSION` `0.7.0`, 70-family `FAM_RE`, `StrykerJS`/`Infection` budgets + shell mutation harness) |
| 96-gap register (`Part 19`) | ADR-0096 (232-gap register), ADR-0097 (261-gap register closing 29 pre-coding blockers and real-world gaps; `GATE_VERSION` `0.8.0`) |
| 100 percent mutation testing score bar (`ADR-0032`, `ADR-0038`, `ADR-0049`, `ADR-0070`, `ADR-0086`, `ADR-0095`) | ADR-0098 (90 percent mutation bar across all 4 languages and `GanitEvolve`; 100 percent retained on all other tests, coverage, fuzzing, PBT, integration, and E2E gates) |
| Coarse stage-only build plan (`ADR-0089`, `Part 33`) | ADR-0099 (atomic `<= 400k`-token self-contained task catalog in `docs/build-plan/` for Stages `B0.5` to `B5`) |
| Area-only P0/P1 commit blocking without heavy-run fault hook (`ADR-0030`, `ADR-0080`, `ADR-0085`) | ADR-0100 (global zero-exception commit, push, and release blocking on any failed heavy run or unreviewed heavy-run fault/finding via `check-heavy-gate.sh` and `GATE_VERSION` `0.9.0`) |
| No Python anywhere (`AGENTS.md` Rule 4, `ADR-0023`) | ADR-0102 (narrow host-only exception for Google `gcloud` CLI under `/srv/data/meanders/tools/google-cloud-sdk`; repo/containers/pipelines remain 100% Python-free; permanent Dell vs. `europe-west2` Spot VM placement matrix and 4-layer auto-shutdown guardrails) |
| React 19 + Vite + React Aria + Style Dictionary (`Part 12`, `Part 15`, `Part 33`, `ADR-0081`, `ADR-0095`, `ADR-0098`); Angular left out (`Part 22`) | ADR-0103 (Angular `22.3.2` + `@angular/material@22.3.2` M3 Expressive blended with BBC GEL, GOV.UK, and Kraken.com palette) |
| 10 core reviews (`GATE_VERSION` `0.7.0`–`0.9.0`), 16-thread max Gradle/PITest, 10-min integration stages, single-VM 2-hour/15-minute Spot timers, no Meta Infer/`auto-sync`/min-subagent floor (`ADR-0033`, `ADR-0069`, `ADR-0095`, `ADR-0102`) | ADR-0104 (horizontal parallel `N <= 6` 32-vCPU Spot VM fleet with zero sequential waves and `<= 5m`/`300s` total wall-clock, 5-min 4-layer auto-shutdown timers, 32-thread scaling on `>= 32 GiB` hosts, mandatory daily Aegis + pre-B4 spool + `[P0]` issue + `ADR-0100` block, mandatory `>= 5` subagents per task, eleventh core review `jit-tests` in `GATE_VERSION` `0.10.0`, Meta Infer `v1.3.0` `Pulse`+`RacerD`, locked Guava `33.8.0-jre`/AssertJ `3.27.7`/Chaos Monkey `4.0.0`, and `auto-sync-github.sh`) |
| `240s` warning, `4`–`6` modules per Spot shard, `15m` `--max-run-duration`, unbudgeted Spot disk spend, advisory-only 5-subagent rule, and missing `searchmodel -> linkmethods` edge (`ADR-0088`, `ADR-0102`, `ADR-0104`) | ADR-0105 (`<= 3m`/`180s` warn/auto-split target with `<= 2–3` modules per 32-vCPU Spot shard, `300s` hard `BLOCK_BUDGET_EXCEEDED` cap, `<= €50/mo` GCP cap with `€35` warn / `€45` cutoff -> Dell fallback + 1 persistent `80 GB` disk + ephemeral `--auto-delete` shards, `--max-run-duration=10m` and `<= 5-min` universal watchdogs, `CLAUDE.md`/`CODEX.md` + `review-receipt.sh` hard verification of `>= 5` distinct session IDs in `0.10.0+`, and acyclic `searchmodel -> linkmethods` Layer 3 -> Layer 4 edge with `LinkAdaptationProfile`) |
| Host-only `gcloud` CLI exception, GCP `europe-west2` Spot VM fleet, and global `3m`/`5m` (`180s`/`300s`) `gates.block.*` test SLA (`ADR-0102`, GCP/Spot and `3m`/`5m` SLA sections of `ADR-0104` and `ADR-0105`) | ADR-0107 (full GCP removal, host-only standalone AWS CLI v2 under `/srv/data/meanders/tools/aws-cli`, serverless AWS CodeBuild in `eu-west-1` `BUILD_GENERAL1_2XLARGE` + `BUILD_LAMBDA_10GB` docs builds, all 8 accelerators, 3-layer warm cache, `15m`/`30m` global SLA + `45m` AWS kill-switch + `5m` stall killer + immediate post-upload exit, full defect capture (`batch.fast-fail: false`, `--continue`, full-run mutation), dual `€45` local / `95%` of `€50` AWS Budgets IAM deny stop, and compact `7`-day / `2 GB` pruning) |
| Mandatory `>= 5` distinct subagents/sessions per task without a concurrent-subagent ceiling (`ADR-0104`, `ADR-0105`) | ADR-0108 (three-subagent floor `process.min_subagents_per_task` default `3`, range `3 to 10`, enforced as `>= 3` distinct session IDs in `0.10.0+` receipts while preserving independent `adversarial` != `author_session`, plus hard concurrency cap `process.max_concurrent_subagents` default `3`, range `1 to 3`, running mandatory reviews in sequential batches of `<= 2` concurrent reviewers with zero review skipping) |
| Implicit runtime-crash checks in `code-review`/`qa-review` and 3-subagent floor/cap (`ADR-0037`, `ADR-0108`) | ADR-0109 (explicit runtime errors and crash paths checklist item in both `code-review` and `qa-review`, two-subagent floor `process.min_subagents_per_task` default `2`, range `2 to 10`, enforced as `>= 2` distinct session IDs in `0.10.0+` receipts while preserving independent `adversarial` != `author_session`, plus hard concurrency cap `process.max_concurrent_subagents` default `2`, range `1 to 2`, running additional reviewers sequentially one at a time with zero review skipping) |
| Implicit fixture-hygiene checks under "Flaky or unrealistic tests" in `tdd-review` (`ADR-0037`) | ADR-0110 (explicit `Test fixtures:` checklist item in `tdd-review` covering hermetic, realistic and schema-aligned, deterministic, and `ADR-0019`-redacted fixtures, verified by automated assertions in `test-gate-0100-hooks.sh`) |
