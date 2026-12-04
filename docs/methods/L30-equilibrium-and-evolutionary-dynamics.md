# Family L30: equilibrium and evolutionary dynamics (game theory)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This game-theory family ensures the forum's internal-link network remains
balanced under strategic traffic flows and long-term adaptation. It models
reader routing via Nash and Wardrop traffic equilibria, guards against Braess-
paradox links that actually worsen navigation latency or cannibalize rankings,
uses potential games and correlated equilibria to coordinate cross-cluster
linking, and adapts anchor-destination pairings via evolutionary replicator
dynamics and regret matching.

All ten methods are paper-inspired from foundational peer-reviewed game-theory
and evolutionary-dynamics literature and implemented clean-room in Java. Under
the two-speed execution architecture (ADR-0091, Part 34), Wardrop traffic
flows, Braess-paradox sensitivity checks, potential-game states, and replicator
population shares pre-compute during the nightly `Heavy-JVM` window into
PostgreSQL and Caffeine lookup tables; daytime candidate scoring reads those
tables in parallel via `StructuredTaskScope` inside the live latency budget
(`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L30 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L30.1 | Wardrop reader-flow traffic equilibrium | Paper-inspired (Wardrop 1952) | 0.12 | 0.04 | 0.22 | 0.26 |
| L30.2 | Braess-paradox link-addition guard | Paper-inspired (Braess 1968) | 0.12 | 0.04 | 0.22 | 0.26 |
| L30.3 | Exact potential-game layout convergence | Paper-inspired (Monderer & Shapley 1996) | 0.11 | 0.04 | 0.20 | 0.24 |
| L30.4 | Price-of-anarchy routing efficiency ratio | Paper-inspired (Roughgarden & Tardos 2002) | 0.11 | 0.04 | 0.20 | 0.24 |
| L30.5 | Nash equilibrium cannibalization stability | Paper-inspired (Nash 1950) | 0.10 | 0.03 | 0.18 | 0.22 |
| L30.6 | Correlated-equilibrium anchor coordination | Paper-inspired (Aumann 1974) | 0.10 | 0.03 | 0.18 | 0.22 |
| L30.7 | Evolutionarily stable strategy (ESS) filter | Paper-inspired (Maynard Smith & Price 1973) | 0.09 | 0.03 | 0.17 | 0.21 |
| L30.8 | Replicator dynamics anchor-target fitness | Paper-inspired (Taylor & Jonker 1978) | 0.09 | 0.03 | 0.17 | 0.21 |
| L30.9 | Regret-matching adaptive pair selection | Paper-inspired (Hart & Mas-Colell 2000) | 0.08 | 0.03 | 0.16 | 0.20 |
| L30.10 | Stochastic convention emergence stability | Paper-inspired (Young 1993) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L30.1 Wardrop reader-flow traffic equilibrium

* **Origin:** paper-inspired (Wardrop 1952).
* **What it does:** Models multi-path reader navigation from high-impression
  entry threads to core answer guides using congestion-aware Wardrop flow
  assignment, rewarding candidate links that equalize reader effort across
  alternative pathways and relieve congested detour routes.
* **Sources:** John Glen Wardrop, *Some Theoretical Aspects of Road Traffic
  Research*, Proceedings of the Institution of Civil Engineers 1(3), 1952,
  pages 325 to 362, DOI 10.1680/ipeds.1952.11259.
* **Clean-room note:** Uses the published user-equilibrium path-equalization
  principle, solved independently in Java via Frank-Wolfe traffic assignment
  over GA4 session flows during `Heavy-JVM`; returns `"not run"` during Day
  1–60 cold start whenever observed session transitions fall below
  `l30.wardrop.min_observations` or any path-flow denominator is zero (Gap 260
  / ADR-0097).
* **Settings:** `l30.wardrop.fw_iters` (default 25, limits 10 to 80),
  `l30.wardrop.congestion_beta` (default 1.5, limits 1.0 to 3.0),
  `l30.wardrop.min_observations` (default 30, limits 10 to 500).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Aligns
  new links with natural multi-path reader traffic equilibrium.
* **Tests:** adding a fast parallel route around a congested intermediate node
  reduces equilibrium travel cost and scores higher than adding an unused spur;
  zero-flow cold start returns `"not run"` with zero `NaN`.
* **Verified:** 2026-12-04.

### L30.2 Braess-paradox link-addition guard

* **Origin:** paper-inspired (Braess 1968).
* **What it does:** Simulates the post-insertion traffic and link-equity
  equilibrium for each top candidate (capped at `l30.braess.max_candidates`
  within `M5.4`'s nightly wall-clock budget, Gap 260 / ADR-0097) and penalizes
  counter-intuitive "Braess" shortcuts that divert readers or internal crawl
  equity away from a strong pillar onto a dead-end or bounce-prone thread,
  leaving overall cluster performance worse off. Returns `"not run"` during Day
  1–60 cold start when baseline flow observations fall below
  `l30.wardrop.min_observations` or total cluster flow is zero.
* **Sources:** Dietrich Braess, *Uber ein Paradoxon aus der Verkehrsplanung*,
  Unternehmensforschung 12(1), 1968, pages 258 to 268, DOI 10.1007/BF01918335.
* **Clean-room note:** Uses the published paradox check (comparing equilibrium
  total cost before and after adding one edge), computed independently in Java
  during `Heavy-JVM` over sparse cluster flow graphs bounded by
  `l30.braess.max_candidates` and `M5.4` wall-clock caps with explicit
  zero-denominator guards.
* **Settings:** `l30.braess.max_cost_increase` (default 0.0, limits 0.0 to
  0.05), `l30.braess.penalty_scale` (default 0.60, limits 0.20 to 1.00),
  `l30.braess.max_candidates` (default 100, limits 20 to 500).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Guards
  against harmful shortcut links that degrade overall navigation quality.
* **Tests:** on a synthetic 4-node Braess diamond network, the paradoxical
  cross-edge increases equilibrium cost and receives the Braess penalty; empty
  Day 1–60 flow data returns `"not run"` with zero `NaN`.
* **Verified:** 2026-12-04.

### L30.3 Exact potential-game layout convergence

* **Origin:** paper-inspired (Monderer & Shapley 1996).
* **What it does:** Formulates site-wide topic-cluster linking as an exact
  potential game where every local link improvement strictly increases a global
  Lyapunov potential combining relevance, depth balance, and cluster cohesion,
  guaranteeing cycle-free convergence across weekly linking cycles.
* **Sources:** Dov Monderer and Lloyd S. Shapley, *Potential Games*, Games and
  Economic Behavior 14(1), 1996, pages 124 to 143, DOI 10.1006/game.1996.0044.
* **Clean-room note:** Uses the published exact-potential function property
  (individual payoff change equals global potential change), written
  independently in Java over per-cluster link states.
* **Settings:** `l30.potential.cohesion_lambda` (default 0.40, limits 0.10 to
  0.80), `l30.potential.min_delta` (default 0.01, limits 0.001 to 0.10).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Prevents
  oscillating link recommendations across consecutive runs.
* **Tests:** any single-link swap that improves local cluster utility increases
  the global potential monotonically without cycling.
* **Verified:** 2026-12-03.

### L30.4 Price-of-anarchy routing efficiency ratio

* **Origin:** paper-inspired (Roughgarden & Tardos 2002).
* **What it does:** Compares uncoordinated per-page greedy link routing against
  the globally optimal cluster routing plan, boosting candidate links that
  shrink the Price-of-Anarchy gap and keep decentralized link picks close to
  the site-wide optimum.
* **Sources:** Tim Roughgarden and Eva Tardos, *How bad is selfish routing?*,
  Journal of the ACM 49(2), 2002, pages 236 to 259, DOI 10.1145/506147.506153.
* **Clean-room note:** Uses the published ratio of equilibrium cost to socially
  optimal routing cost, evaluated independently in Java over cluster flow
  models during `Heavy-JVM`.
* **Settings:** `l30.poa.target_ratio_cap` (default 1.25, limits 1.05 to
  1.60), `l30.poa.gap_weight` (default 0.35, limits 0.10 to 0.70).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Keeps
  local page-level decisions aligned with whole-site SEO health.
* **Tests:** candidates that reduce the ratio of equilibrium cost to optimal
  cost score strictly higher than candidates that widen it.
* **Verified:** 2026-12-03.

### L30.5 Nash equilibrium cannibalization stability

* **Origin:** paper-inspired (Nash 1950).
* **What it does:** Models sibling pages competing for overlapping Search
  Console queries as players in a non-cooperative visibility game and favors
  link assignments that support a clean Nash-stable specialization (each page
  serving its primary sub-intent) rather than destabilizing query flip-flops.
* **Sources:** John F. Nash Jr., *Equilibrium points in n-person games*, PNAS
  36(1), 1950, pages 48 to 49, DOI 10.1073/pnas.36.1.48.
* **Clean-room note:** Uses the published mutual best-response stability
  concept, implemented independently in Java over C6 query-overlap payoff
  matrices.
* **Settings:** `l30.nash.query_overlap_floor` (default 0.15, limits 0.05 to
  0.50), `l30.nash.stability_bonus` (default 0.30, limits 0.10 to 0.70).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Works with
  C6 and L15 to keep multi-thread SERP neighborhoods stable.
* **Tests:** reinforcing the canonical primary page for an overlapping query
  yields higher equilibrium stability than boosting a weaker duplicate.
* **Verified:** 2026-12-03.

### L30.6 Correlated-equilibrium anchor coordination

* **Origin:** paper-inspired (Aumann 1974).
* **What it does:** Uses a central site-wide correlation signal (the weekly
  topic plan and anchor-style rotation schedule) to coordinate anchor-target
  selections across multiple posts edited in the same cycle so pages avoid
  simultaneously picking identical anchors or piling onto one target.
* **Sources:** Robert J. Aumann, *Subjectivity and correlation in randomized
  strategies*, Journal of Mathematical Economics 1(1), 1974, pages 67 to 96,
  DOI 10.1016/0304-4068(74)90037-8.
* **Clean-room note:** Uses the published correlated-signal coordination
  principle, implemented independently in Java over the weekly candidate queue
  so simultaneous suggestions stay mutually complementary.
* **Settings:** `l30.corr.queue_window_hours` (default 168, limits 24 to 336),
  `l30.corr.collision_penalty` (default 0.45, limits 0.15 to 0.90).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Prevents
  batch-level anchor and destination collisions before owner review.
* **Tests:** when two posts in the same batch target the same guide, the
  correlated signal steers them to complementary anchors and sub-targets.
* **Verified:** 2026-12-03.

### L30.7 Evolutionarily stable strategy (ESS) filter

* **Origin:** paper-inspired (Maynard Smith & Price 1973).
* **What it does:** Tests candidate linking patterns (source archetype, anchor
  style, destination tier) against historical owner-acceptance and click-yield
  payoffs to verify that a pattern remains resilient against mutant spammy or
  over-optimized link strategies.
* **Sources:** J. Maynard Smith and G. R. Price, *The Logic of Animal
  Conflict*, Nature 246, 1973, pages 15 to 18, DOI 10.1038/246015a0.
* **Clean-room note:** Uses the published evolutionary-stability invasion-
  resistance condition over pairwise strategy payoff matrices built in Java
  from first-party accept/click outcomes; returns `"not run"` during Day 1–60
  cold start whenever observations fall below `l30.ess.min_observations` (zero
  `NaN`/0-div, Gap 260 / ADR-0097).
* **Settings:** `l30.ess.min_observations` (default 20, limits 10 to 100),
  `l30.ess.invasion_margin` (default 0.05, limits 0.01 to 0.25).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Prefers
  proven durable linking patterns over brittle short-term tricks.
* **Tests:** a strategy archetype with consistently positive payoff against
  all tested variants outscores an archetype easily dominated by a mutant;
  fewer than `l30.ess.min_observations` decisions returns `"not run"`.
* **Verified:** 2026-12-04.

### L30.8 Replicator dynamics anchor-target fitness

* **Origin:** paper-inspired (Taylor & Jonker 1978).
* **What it does:** Evolves smooth bounded population shares across anchor-
  style and destination-role templates in proportion to each template's excess
  fitness above the site mean, clamping every share above a positive floor so
  diversity never collapses. Returns `"not run"` during Day 1–60 cold start
  when total observed clicks/accepts fall below `l30.replicator.min_observations`
  or mean site fitness is zero (Gap 260 / ADR-0097).
* **Sources:** Peter D. Taylor and Leo B. Jonker, *Evolutionary stable
  strategies and game dynamics*, Mathematical Biosciences 40(1-2), 1978, pages
  145 to 156, DOI 10.1016/0025-5564(78)90077-9.
* **Clean-room note:** Uses the published discrete-time replicator dynamics
  update with explicit ADR-0017 positive floor clamping and zero-denominator
  guard in Java over GA4 click and owner-acceptance fitness scores.
* **Settings:** `l30.replicator.step_eta` (default 0.10, limits 0.02 to 0.30),
  `l30.replicator.min_share_floor` (default 0.05, limits 0.02 to 0.15),
  `l30.replicator.min_observations` (default 20, limits 10 to 200).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Adapts
  linking style proportions organically as reader behavior evolves.
* **Tests:** templates outperforming mean fitness increase share smoothly while
  underperforming templates stay above `l30.replicator.min_share_floor`; zero
  mean fitness or cold start returns `"not run"` with zero `NaN`.
* **Verified:** 2026-12-04.

### L30.9 Regret-matching adaptive pair selection

* **Origin:** paper-inspired (Hart & Mas-Colell 2000).
* **What it does:** Tracks cumulative counterfactual regret across alternative
  destination choices within each topic cluster and tilts future selection
  probabilities proportionally to positive regret, converging toward correlated
  equilibrium without requiring parametric payoff assumptions.
* **Sources:** Sergiu Hart and Andreu Mas-Colell, *A Simple Adaptive Procedure
  Leading to Correlated Equilibrium*, Econometrica 68(5), 2000, pages 1127 to
  1150, DOI 10.1111/1468-0262.00153.
* **Clean-room note:** Uses the published positive-regret proportional update
  rule, implemented independently in Java with exponential forgetting so stale
  history fades cleanly.
* **Settings:** `l30.regret.forgetting_gamma` (default 0.95, limits 0.80 to
  0.99), `l30.regret.exploration_floor` (default 0.05, limits 0.01 to 0.15).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Learns
  quickly when previously overlooked destinations outperform older favorites.
* **Tests:** a destination showing positive counterfactual regret gains higher
  selection probability on the next cycle while all options keep positive floor.
* **Verified:** 2026-12-03.

### L30.10 Stochastic convention emergence stability

* **Origin:** paper-inspired (Young 1993).
* **What it does:** Favors consistent, predictable cross-linking conventions
  within each forum section (such as always linking troubleshooting threads to
  the section's canonical diagnostic checklist) while permitting bounded
  trembling-hand exploration so better new guides can peacefully replace old
  conventions.
* **Sources:** H. Peyton Young, *The Evolution of Conventions*, Econometrica
  61(1), 1993, pages 57 to 84, DOI 10.2307/2951778.
* **Clean-room note:** Uses the published bounded-memory adaptive play with
  low-rate experimentation concept, written independently in Java over section
  linking histories.
* **Settings:** `l30.convention.memory_window` (default 30, limits 10 to 100),
  `l30.convention.tremble_eps` (default 0.05, limits 0.01 to 0.15).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Builds
  familiar, consistent navigation habits for returning forum readers.
* **Tests:** a stable section convention is preserved across runs unless a new
  target consistently outperforms it over the memory window.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l30.<number>` (for example
  `methods.l30.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, Braess-paradox blocks, Price-of-Anarchy
  ratio, cache hit ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
