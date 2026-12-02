---
name: ganitevolve
description: Full-fledged, ultra-grade evolutionary coding agent skill (clean-room inspired by AlphaEvolve) for discovering superior Java 25 algorithms, ranking features, and SIMD kernels under Meanders' 13 GB cap and 100% quality gates (ADR-0038).
---

# GanitEvolve

Run this skill autonomously whenever Meanders needs algorithmic discovery or
multi-objective optimization (such as `L1` hybrid fusion, `L7`/`L8`
sentence/anchor scoring, `L13` ranking features, `C7` SIMD kernels, `L4.9`
EASE solvers, or `M2`/`M3` meta-algorithms). All agents (Claude Code,
Antigravity, and others) execute `GanitEvolve` directly; never ask the owner
to run it manually.

## Hard rules

* **Zero Python, zero paid model APIs:** The active coding agent on the
  owner's subscription acts as the evolutionary mutator. All evaluation,
  archive storage, and benchmarking run in Java 25 + Gradle + JMH + JFR on
  `/srv/data/meanders/ganitevolve/`.
* **Specification first (ADR-0031):** Evolve only inside approved module
  specifications and locked public interfaces.
* **Code limits:** Every candidate stays within 400 lines per file and 80
  characters per line.
* **Never commit mid-evolution:** Evolution runs in scratch/archive state on
  `/srv/data/meanders/ganitevolve/` and never commits unvalidated candidates
  to `main`.

## The 5 Ultra pillars

1. **Evolvable regions & whole-program diffs**
   - Mark target regions with `// EVOLVE-BLOCK-START` … `// EVOLVE-BLOCK-END`
     (or evolve a whole strategy class behind a fixed interface).
   - Propose clean, structured diffs; never break public contracts or
     hardcode settings.

2. **Multi-island MAP-Elites archive (Quality-Diversity)**
   - Maintain 4–6 isolated islands stored under
     `/srv/data/meanders/ganitevolve/<run-id>/`.
   - Index each island's MAP-Elites grid by behavioral descriptors (for
     example `p95 latency bucket × allocation bucket × complexity bucket`).
   - Checkpoint after every generation so interrupted overnight runs resume
     cleanly.
   - Migrate top elites across islands every `N` generations (or immediately
     when an island stagnates).

3. **3-stage fail-fast cascade evaluator**
   - **Stage 1 — Hard gates (fail fast):** Compile with Java 25
     (`--enable-preview`, ADR-0036), Error Prone, NullAway, unit tests,
     `jqwik` property tests, and OPA/ADR-0017 guardrails (no zero weight
     floors, no loosened owner rules). Reject immediately on any failure.
   - **Stage 2 — Performance & memory (JMH + JFR):** Measure p50/p95 latency,
     throughput, and allocation rate; hard-fail any candidate that threatens
     the 13 GB RAM cap (ADR-0034).
   - **Stage 3 — Task fitness (multi-objective):** Score surviving candidates
     on held-out Meanders metrics (nDCG@10, Precision@6, recall@20, or F1)
     and update the island's MAP-Elites grid and Pareto frontier.

4. **Rich prompt sampling & Aegis reflection**
   - Before each mutation, sample:
     - the active island's elite parent,
     - 2–3 diverse inspirations from other MAP-Elites cells or islands,
     - recent failure traces and Aegis lessons (ADR-0030) so dead ends are
       never repeated.
   - Alternate between **exploratory mutations** (structural/algorithmic
     leaps) and **deep analytical mutations** (targeted mathematical or
     memory refinements).

5. **Safe champion promotion**
   - Validate the final Pareto winner against a **locked final holdout set**
     never seen during evolution. Reject if it regresses on the holdout.
   - Run all applicable review skills from `.claude/skills/` (all 9 core
     reviews including a fresh `adversarial-review` subagent, plus all
     applicable domain skills from ADR-0037).
   - Promote only through shadow mode (M4.6) and champion-challenger (M4.7)
     with full reproducibility metadata (M5.7).

## Output

At the end of a `GanitEvolve` run, report:
* Run ID, target module/region, generations completed, and island archive
  path on `/srv/data/meanders/ganitevolve/`.
* Baseline vs. champion scores across Stage 2 (p50/p95 latency, memory) and
  Stage 3 (evolution set and locked final holdout).
* Whether the winner passed all applicable review skills and is ready for
  commit/shadow mode.
