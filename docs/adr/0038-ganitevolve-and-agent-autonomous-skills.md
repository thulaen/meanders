# ADR-0038: Add GanitEvolve evolutionary coding skill and require agents to run all skills autonomously

Status: Accepted (amended in part by ADR-0098: 90 percent mutation score bar in GanitEvolve)
Date: 2026-12-02
Decided by: Owner

## Context

The owner requested a full-fledged, ultra-grade evolutionary coding skill
called **GanitEvolve** (clean-room inspired by Google DeepMind's
*AlphaEvolve*), tailored to Meanders' constraints (Java 25 LTS, zero Python,
zero paid model APIs, 13 GB RAM cap per ADR-0034, Aegis lessons per
ADR-0030, and 100% quality-gate pass bar per ADR-0032). The owner also
decided that **all agents** (Claude Code, Antigravity, and any other build
agent) must run all applicable skills under `.claude/skills/` autonomously
rather than expecting the owner to invoke them manually.

Per ADR-0031, adding a skill requires a specification, test cases, edge
cases, and owner approval.

## Decision

1. **Add `GanitEvolve` (`.claude/skills/ganitevolve/SKILL.md`)** as a
   full-fledged evolutionary coding workflow skill (distinct from the 28
   review skills in ADR-0037, so `.claude/skills/` holds 28 review skills
   plus 1 evolutionary workflow skill).
2. **All agents run all skills autonomously:** Every build agent (Claude
   Code, Antigravity, and others) automatically selects and runs all
   applicable review skills (ADR-0037) and invokes `GanitEvolve` when
   algorithmic optimization or evolutionary search is needed, without asking
   the owner to run skills manually. `AGENTS.md` is updated to bind all
   agents to this rule.

### GanitEvolve specification

* **Clean-room inspiration:** Inspired by the published evolutionary-coding
  loop (LLM diff mutation + MAP-Elites multi-island archive + automated
  cascade evaluation). Implemented cleanly with zero copied code or
  proprietary prompts. Never claims any external product uses Meanders'
  methods.
* **Zero paid APIs, zero Python:** The active coding agent on the owner's
  subscription acts as the mutator. The archive, island manager, and
  evaluator run in Java 25 + Gradle + JMH + JFR on
  `/srv/data/meanders/ganitevolve/`.
* **Five Ultra pillars:**
  1. **Evolvable regions & whole-program diffs:** Evolves marked Java
     regions (`// EVOLVE-BLOCK-START` … `// EVOLVE-BLOCK-END`) or whole
     strategy classes while respecting 400-line / 80-char limits and locked
     module contracts.
  2. **Multi-island MAP-Elites archive:** Maintains 4–6 isolated islands
     indexed by behavioral descriptors (p95 latency bucket × allocation
     bucket × structural complexity) with periodic elite migration to
     preserve diversity.
  3. **3-stage fail-fast cascade evaluator:**
     - *Stage 1 (Hard gates):* `javac` (`--enable-preview`, ADR-0036), Error
       Prone/NullAway, unit + `jqwik` property tests, OPA/ADR-0017
       guardrails (no zero weight floors, no policy bypasses).
     - *Stage 2 (Performance & memory):* JMH microbenchmarks (p50/p95
       latency, allocation rate) and JFR memory check inside the 13 GB cap
       (ADR-0034).
     - *Stage 3 (Task fitness):* Held-out Meanders metrics (nDCG@10,
       Precision@6, recall@20, or F1) updating the multi-objective Pareto
       frontier.
  4. **Rich evolutionary context & Aegis reflection:** Each generation
     samples an elite parent, 2–3 diverse inspirations from other cells or
     islands, and failure traces plus Aegis lessons (ADR-0030), alternating
     between exploratory and deep analytical diffs.
  5. **Safe champion promotion:** Never commits directly to `main` during
     evolution. Winning candidates must beat the champion on a locked final
     holdout set, pass all applicable review skills (including fresh
     `adversarial-review`), and enter shadow mode (M4.6) /
     champion-challenger (M4.7) with reproducibility metadata (M5.7).

### Test cases and edge cases (ADR-0031)

* **Test cases:**
  1. `.claude/skills/ganitevolve/SKILL.md` exists with valid YAML
     frontmatter (`name: ganitevolve`, `description`), all five Ultra
     pillars, cascade stages, and safe promotion rules.
  2. `AGENTS.md` explicitly states that all agents run all applicable skills
     autonomously without requiring the owner to run them.
  3. A candidate that breaks Stage 1 (compile, unit test, or ADR-0017
     guardrail) is rejected before Stage 2/3 and its failure trace is logged
     for reflection.
  4. A candidate that improves evolution-set fitness but regresses on the
     locked final holdout set is rejected from promotion.
* **Edge cases:**
  1. **RAM pressure during evaluation:** If JFR/cgroup telemetry approaches
     the 13 GB cap, Stage 2 aborts the candidate cleanly and records an OOM
     guardrail failure.
  2. **Stagnant island:** If an island shows zero Pareto improvement for `k`
     generations, `GanitEvolve` triggers cross-island migration and switches
     to high-novelty exploratory mutations.
  3. **Interrupted overnight run:** Every generation checkpoints its island
     archive on `/srv/data/meanders/ganitevolve/` so a later agent resumes
     cleanly without losing lineage.

## Alternatives considered

* **Manual skill invocation by the owner.** Rejected; the owner explicitly
  directed that all agents run all skills autonomously.
* **Mini single-hill-climber without MAP-Elites islands or cascade stages.**
  Rejected; the owner requested full, ultra-grade AlphaEvolve parity.

## Consequences

* **Easier:** All agents run every applicable review skill and can
  autonomously evolve high-value Java algorithms (ranking, retrieval, SIMD
  kernels, meta-algorithms) under strict quality gates.
* **Harder:** Overnight `GanitEvolve` runs require a locked holdout fixture
  and JMH benchmark harness per target module before running.
* **To revisit:** Wire `GanitEvolve`'s Java archive runner into Gradle and
  the Dagger pipeline (ADR-0033) once Phase 1 code begins.
