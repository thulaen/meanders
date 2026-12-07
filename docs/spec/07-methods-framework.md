# Methods framework

Status: Approved by the owner on 2026-12-06 (ADR-0017, ADR-0029, ADR-0059, ADR-0087, ADR-0088, ADR-0091, ADR-0096, ADR-0105)
Part: 7 of the Meanders specification
Related: [part 3](03-architecture.md),
[method catalog](../methods/README.md),
[Appendix A](appendix-a-patent-research.md),
[ADR-0014](../adr/0014-patent-research-process.md),
[ADR-0017](../adr/0017-method-catalog-approval-and-balance.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[handoff brief](../handoff-brief.md)

## Context

The catalog describes 700 methods across 70 families (ADR-0091, expanding the
initial 450-method catalog): 200 content methods in families C1 to C20, 300
internal-linking methods in families L1 to L30 (adding 100 biology, physics,
law, and game-theory cross-pollination methods in L21 to L30), and 200
meta-algorithms in M1 to M20 (adding 150 math and statistics methods in M6 to
M20). The family files hold what each method does. This part specifies how the
methods run: the interface, composition, weights, flags, telemetry, versioning
and testing. It covers gaps 30, 69 and the method side of gap 13.

## Goals and non-goals

### Goals

1. One interface for all three kinds, so the engines stay small.
2. Weights, floors, ceilings and share caps from ADR-0017 enforced in one
   place (M1.1).
3. Every method is testable alone, deterministic and free of input and output.
4. A method that is unfinished stays hidden behind a flag.

### Non-goals

* Loading new method code into a running application (part 3).
* Defining the methods themselves. The catalog holds them.

## Design

### Three kinds (700 methods across 70 families, ADR-0091)

| Kind | Families | Output | Weight |
|---|---|---|---|
| Scoring method | Content (`C1`–`C20`), core linking (`L1`–`L20`), and cross-pollination linking (`L21`–`L30`: Biology, Physics, Law, Game Theory) | A score from 0 to 1 and a reason code | Yes, bounded (`floor > 0`, ceiling, share cap) from the family's weight table, tuned by autopilot |
| Rule or check | Methods marked "none (rule)" (`M1` guardrails, `M5` audit/governance, and hard safety rules in `C`/`L`) | Pass, fail or flag with a reason code | No (un-overridable hard veto; weights can never outvote `M1` or `M5`) |
| Meta-algorithm (weighted) | `M6`–`M20` (150 math/stats meta-algorithms) and scoring/evidence/search/allocation methods in `M2`–`M4` (ADR-0091) | A bounded tuning, calibration, or control signal/proposal with evidence | Yes, bounded (`floor > 0`, ceiling, share cap, never zero, never too high), tuned by autopilot |

A rule that also feeds a soft score has a weight for the score only, and the
rule stays fixed (ADR-0017, ADR-0091).

### Two-speed execution for 700 methods (ADR-0091)

* Heavy whole-site graph, biology, physics, legal-precedent, game-theory
  (`L21`–`L30`), and deep mathematical/statistical meta-optimizer (`M6`–`M20`)
  computations run during the scheduled `Heavy-JVM` window (part 34) and write
  compact per-page/per-edge lookup tables to PostgreSQL and bounded Caffeine
  caches.
* Online daytime scoring evaluates all `300` linking methods (`L1`–`L30`) in
  parallel via Java 25 `StructuredTaskScope` and Vector API over those cached
  features, keeping online p95 latency under `2` seconds and memory strictly
  within `resources.cap_gb` (part 34).

### Interface

Each method is a Java class that implements a small interface for its kind.

* `MethodDescriptor`: identifier (`L9.3`), family, version, kind, settings
  schema, input declaration, and the source record in the catalog.
* Scoring method: `score(Input, Settings) -> Result(score, reasonCode,
  evidence)`. The input is an immutable record holding only the data the method
  declared.
* Rule: `check(Input, Settings) -> Verdict(pass|fail|flag, reasonCode)`.
* Meta-algorithm typed SPI roles (Gap 244 / ADR-0097): instead of forcing all
  200 `M` methods through one generic `propose()` interface, `M1`–`M20`
  implement one of five typed pure Java interfaces dispatched in `M5.1`'s
  explicit intra-cycle DAG order: `EvidenceEvaluator` (statistical power,
  lift, drift, and tail-risk checks), `DiagnosticGuard` (hard `M1` vetoes,
  R-hat/KS/condition-number health checks), `SolverSubroutine` (simplex
  projection, prox operators, duality-gap stopping, matrix decompositions
  invoked by proposers), `ProposalGenerator` (candidate setting/weight
  proposers in `M3`/`M16`–`M20`), and `AllocationPolicy` (`M4` bandits,
  interleaving, shadow, pacing). Setting `apply` runs only inside the `settings`
  module after `M1` checks.

A method has no field that holds state between calls, performs no input or
output and uses no clock or random source except one passed in. The engine
passes in a seeded random source and a clock.

### Engines

* The **content engine** (module 12) runs C methods for an article plan, a page
  or a draft.
* The **linking engine** (module 13) runs all 300 `L` methods (`L1`–`L30`) for a
  source post and its candidate destinations: candidate generation (`L1`–`L4`),
  destination need and source suitability (`L5`–`L6`), sentence/anchor selection
  (`L7`–`L9`), cross-pollination biology/physics/law/game-theory signals
  (`L21`–`L30`, scored in parallel over `Heavy-JVM` pre-computed lookup tables,
  ADR-0091), rescoring (`L12`), final ranking (`L13`), business rules (`L14`,
  `L11`, `L15`, `L10`, `L16`, `L17` and the content policy, as in part 8), then
  explanation (`L20`). Learning (`L18`, `L19`) runs beside the pipeline on
  decisions and outcomes and feeds the next ranker version.
* The **meta engine** (module 14) runs all 200 `M` methods (`M1`–`M20`) on
  schedules and on events, in the order that `M5.1` sets, combining bounded
  autopilot weights across `M2`–`M4` (scoring/evidence/search/allocation) and
  `M6`–`M20` strictly under `M1`'s un-overridable hard veto (ADR-0091).

Each engine reads the registry of descriptors, resolves flags and settings for
the site, runs methods in parallel where they are independent (bounded
`StructuredTaskScope`), and merges results. Zero BM25 scoring exists in any
method (`C14.4`, `L1`, and `L7.3` use ONNX Learned Sparse + exact/phrase
filters per ADR-0052 and Gap 243 / ADR-0097). Under Gap 260 / ADR-0097, heavy
matrix/graph methods enforce strict scale and cold-start guards: `L24.4` dense
pseudoinverse runs only on induced subgraphs `<= 500` nodes (switching to
iterative conjugate-gradient / Hutchinson stochastic trace above `500` nodes),
`M5.4` enforces per-family nightly CPU/wall-clock budgets across `L21`–`L30`
and `M6`–`M20`, and every method requiring longitudinal history (`L22`–`L30`,
`M8`/`M11`/`M15`/`M19`) enforces explicit `min_observations` / Day 1–60
`"not run"` guards and zero-denominator protection so zero `NaN` or `Infinity`
values ever propagate.

### Combining scores and weights

* **Two-level weight hierarchy & correlation-cluster share caps (Gap 244, Gap
  261 / ADR-0097).** Within each weighted family, the 10 methods combine as a
  bounded weighted sum summing to `1.00` (producing one `[0, 1]` family score
  plus individual method features). Across families, `C1`–`C20` and `L1`–`L30`
  feed into two explicit aggregation layers: (1) nonlinear `L13` LambdaMART /
  GBDT ranking (`ranking` module, part 8) consumes both per-family weighted
  scores and `M19.3`/`M19.10` orthogonalized components (training loss entries
  `L13.7` and `L13.8` are training objectives, not runtime scorers); and (2)
  cold-start / outer linear score blending (`C` audit composite and pre-GBDT
  `L` fallback) applies bounded inter-family weights (`floor > 0`, ceiling,
  share cap) constrained further by `M19.6` **correlation-cluster share caps**
  enforced in `M1.1` so 5 to 8 collinear families (for example overlapping
  PageRank/similarity/clutter signals) cannot sum together to drown out
  orthogonal signals. Weights come from the family tables, are per site, and
  live in settings (versioned).
* **Bounds.** M1.1 stores for each weight a floor above zero, a ceiling and a
  share cap. A weight outside bounds is rejected on write, and a computed
  weight is clamped and recorded. The engine reads weights only from the
  settings module, never from its own copy.
* **Normalization.** The engine renormalizes the weights of the methods that
  ran so they sum to 1. A method that could not run because data was missing
  contributes nothing, and the result lists it as "not run," so a missing input
  does not look like a score of zero.
* **Rules.** In the linking engine, rules run in the business rules stage, after
  final ranking (part 8 and the brief). A failing rule vetoes a candidate,
  removes it from the list and never changes the score of any other
  candidate. Flags go to the explanation. In the content engine, rules run
  beside the scoring methods of an article plan, page or draft, and a failing
  rule blocks the plan item the same way.
* **Reason codes.** Every result carries a code from a published list, so
  explanations (L20) and the dashboard use the same words.
* **Search-model link adaptation (`searchmodel -> linkmethods`, ADR-0105).**
  `linkmethods` (`L1`–`L30`) remains pure and stateless while consuming
  immutable `LinkAdaptationProfile` snapshots derived from `searchmodel.api` /
  `searchmodel.events` (`signal-weights.updated`, governed by
  `search_model.link_adaptation.*`, part 21). Bounded multipliers adjust
  relative emphasis across `L1`–`L30` families and topic, anchor, and placement
  clusters strictly inside each family's `ADR-0017` `floor > 0`, `ceiling`, and
  `M19.6` correlation-cluster share cap (never setting any method weight to
  zero), while `M1` hard guardrails and `M5` audit/governance rules remain
  un-overridable vetoes and link placement never pauses during Google updates
  (`ADR-0020`).

### Feature flags and lifecycle

* A method has a flag `methods.<family>.<number>`. The flag exists only while
  the method is not built, defaults to off, and is removed when the method is
  built (ADR-0017). A built method can be switched off only by the owner, for
  safety, through M1.10. Agents and the tuner never switch a method off or set
  a weight to zero.
* **States.** Planned (flag off, hidden), built (no flag, in use), and
  switched off by the owner (shown on the dashboard).
* **Order of building (ADR-0091, ADR-0089).** Release 1 ships all `700` methods
  (`200 C + 300 L + 200 M`) active and tuned by the autopilot (amending
  ADR-0001 and ADR-0081 item 5). During development across stages `B2`–`B4`
  (part 33), unbuilt methods stay behind `methods.<family>.<number>` flags
  (default `off`) in build order: foundation content/duplicate methods (`C1`–`C20`),
  core and cross-pollination linking (`L1`–`L30`), and full meta-algorithms
  (`M1`–`M20`), with every method flag graduated and active before Release 1
  launch.

### Versioning

* A method's version changes when its output for the same input changes. The
  version is recorded in every result, in training data and in experiments.
* A change that moves scores for the same inputs needs a migration note and a
  new version. Experiments in progress keep the old version until they end.
* Settings carry their own versions (part 3). Method version and settings
  version together identify a result for reproducibility (gap 58).

### Telemetry

Every method reports, with the same names across the catalog:
runs, duration p50 and p95, not-run count by reason, score distribution and
reason-code counts. Meta-algorithms add actions proposed, applied, vetoed and
rolled back. Metric tags are family and method identifier, never page text or
user names.

### Tests required for each method

* A unit test per behavior in the record's "Tests" field.
* Property tests (jqwik) for invariants: a score lies within bounds, the same
  input gives the same output, and a settings change inside limits never breaks
  the contract.
* Core logic (the ranking, ledger, methods and data-safety paths) gets 100
  percent line, branch, and MC/DC-equivalent coverage and meets
  `gates.mutation.min_score` (part 15, ADR-0098).
* A contract test runs every method against the interface's rules, so a new
  method cannot break the engine.

### Weight table check

A Tier 2 test reads the weight table of every family that has scoring or
weighted meta methods (`C1`–`C20` scoring families, `L1`–`L30` scoring families,
weighted `M2`–`M4` methods, and `M6`–`M20`; all 70 families installed under
`docs/methods/` per ADR-0091 and ADR-0095) and checks ADR-0017:
starting weights sum to 1.00, every floor is above zero, every starting weight
is inside its floor and ceiling, and every share cap is at least its ceiling. A
pure rule/measurement family (`C9`, `C18`, `C19`, `L10`, `M1` hard guardrails,
and `M5` audit/governance rules) passes a different check: its file must either
say "no weights" (or "no weight applies") in its introduction, or every method
record in it must say `Weight: none (rule)`. The test accepts either form and
fails on a family with neither.

Bounds win over the sum. Renormalization never lifts a weight past its
ceiling or share cap: M1.1 clamps it again and records the clamp. The excess
goes to the methods that still have room, and this repeats until no weight
exceeds its bound. If every method sits at its bound and the weights still
sum to less than 1, the engine keeps the clamped weights, records "weight sum
below 1," and divides the weighted sum by the weight sum so that the score
stays between 0 and 1.

### Catalog as source & machine-readable settings schema (Gap 245 / ADR-0097)

The family files in `docs/methods/*.md` remain the human-readable research and
clean-room source, paired with one canonical machine-readable schema file
`contracts/methods/settings.yaml` declaring `key`, `owner_family`, `type`,
`default`, `min`, `max`, `unit`, `tier`, `restart`, and structured tooltip
(`what_it_does`, `pros`, `cons`, `recommended`) for all method settings and
weights. A Tier 2 build generator reads `contracts/methods/settings.yaml`,
verifies 1-to-1 parity against `docs/methods/*.md` (and `R14` catches
cross-file duplicate declarations), and emits typed Java settings records,
validation bounds, OpenAPI schemas, and collapsible family grouped Settings UI
metadata (part 12). Any drift fails Tier 2.

### Cross-cutting forum and SEO method guards (ADR-0096)

Four forum-scale quality guards live directly in their owning method families
and are verified across `contentmethods` and `linkmethods` (all per-method
catalog records under `docs/methods/` for these guards and all 25 ADR-0091
families `L21`–`L30` and `M6`–`M20` are installed and approved):

* **Mega-thread splitter radar (Gap 119 / #23, `C19`/`C20`):** Flags
  mega-threads containing recurring, distinct subtopic clusters that perform
  better when split into standalone guide topics.
* **Multi-thread SERP pack vs. cannibalization separation (Gap 127 / #31,
  `C6`):** Distinguishes healthy simultaneous multi-thread SERP co-ranking
  from destructive URL flip-flopping before recommending consolidation.
* **Site-wide exact-anchor repetition cap and phrase-boundary check (Gap 144 /
  #48, `L8`/`L9`):** Caps identical exact-match anchors pointing to the same
  target URL across the whole forum and verifies clean phrase boundaries so
  anchors never split clauses or over-optimize one phrase.
* **Small-loop and clique detector (Gap 145 / #49, `L3`/`L16`):** Detects and
  penalizes tight 2-node (`A <-> B`) and 3-node (`A -> B -> C -> A`) closed
  link cycles so internal link equity flows toward hubs and solutions rather
  than trapping crawlers in local loops.

### Self-improving method synthesis loop (ADR-0059)

* Owned by `meta` (coordinating `contentmethods` and `linkmethods`, extending
  `GanitEvolve`, ADR-0038, ADR-0088) in the heavy window (`Heavy-Native-AI`
  override, chunked within `resources.heavy_job_ceiling_gb` and the
  `Heavy-Native-AI` pure-native RSS cap of part 34, ADR-0087).
* A local Apache-2.0/MIT LLM proposes candidate methods against the part 7
  method interface using Aegis defect patterns and the clean-room patent
  appendix; candidates are accepted only on statistically significant paired
  bootstrap gain in simulation plus 100% Tier 2 gate compliance, and every
  accepted method carries a version and migration note.
* Gated during rollout by OpenFeature flag `methods.synthesis_loop` (ADR-0028,
  off by default), with permanent kill switch in dashboard M1.10; rejected
  candidates prune after `methods.synthesis.rejected_retention_days` (default
  `90`).

### Enterprise linking SLOs (Gaps 262-265)

Four weekly linking SLOs bound production link operations; numeric ranges
live in part 27 and are not restated here.

* Link equity budget (Gap 262, `L11`): the business rules stage vetoes further
  outbound placements from a strong source once its rolling-week spend is
  exhausted, emitting `VETOED_L11_EQUITY_BUDGET`; uses
  `ledger.link.equity_budget_per_source_per_week` (owned by part 9; see part
  27), uses `ledger.link.strong_source_threshold` (owned by part 9; see part
  27), and uses `ledger.link.equity_warn_ratio` (owned by part 9; see part 27).
* Orphan rescue (Gap 263, `L5`): new pages below the inlink bar get an `L5`
  need boost and enter a daily rescue queue with an SLA clock in the ledger;
  uses `orphan.rescue_min_inlinks` (owned by part 9; see part 27) and uses
  `orphan.rescue_window_days` (owned by part 9; see part 27).
* Freshness recrawl and rescore (Gap 264, `C6`): changed threads flow through
  change-class priority queues guarded by crawl-lag and rescore-lag histograms
  so co-ranked packs are rescored without false consolidation; uses
  `freshness.recrawl_sla_hours` (owned by part 5; see part 27) and uses
  `freshness.rescore_sla_hours` (owned by part 7; see part 27).
* Broken-link detect and fix (Gap 265, `L17`): probes raise a finding and the
  fix workflow lands a reversible edit; uses `linkhealth.detect_sla_hours`
  (owned by part 7; see part 27), uses `linkhealth.fix_sla_hours` (owned by
  part 7; see part 27), and uses `linkhealth.check_cadence_hours` (owned by
  part 7; see part 27).

#### Test cases

1. Given a strong source at its weekly budget, when the linking engine scores
   one more candidate from that source, then `L11` vetoes it with
   `VETOED_L11_EQUITY_BUDGET` and the ledger rolling-week counter is unchanged.
2. Given a new page with fewer inlinks than the bar, when the rescue window
   elapses, then the page appears in the daily rescue queue with an `L5` need
   boost and an SLA clock entry in the ledger.
3. Given a changed thread past its recrawl lag bar, when the scheduler runs,
   then the thread is queued in its change-class priority queue and the crawl
   lag and rescore lag histograms record the wait.
4. Given a placed link whose target starts failing probes, when the detect bar
   elapses, then a finding is raised and the fix workflow lands a reversible
   edit before the fix bar elapses.

#### Edge cases

* A source exactly at its warn ratio emits a warning but is not vetoed; the
  veto fires only once spend exceeds the budget.
* A page gaining its final needed inlink on the last day of the rescue window
  leaves the rescue queue with its SLA clock marked met.
* A thread edited twice in one day is queued once per change class with a
  single rescore, never double-counted.
* A probe flake that recovers before the detect bar raises no finding and
  records only a retried check.
* A fix that cannot land reversibly stays flagged for the owner instead of
  applying an irreversible edit.

## Alternatives considered

* **Dynamic code loading.** Rejected (part 3).
* **A rules language for methods.** Rejected: too limiting for scoring math.
  Open Policy Agent handles policy rules only (part 11).
* **One monolithic scoring function.** Rejected: it would defeat per-method
  telemetry and tests.

## Cross-cutting concerns

* **Security.** Methods get only declared inputs and do no input or output.
  Settings changes go through M1.
* **Privacy.** Text-handling methods receive only what they need, and no
  method logs page text.
* **Testing.** See above and part 15.
* **Observability.** The telemetry names above.
* **Rollout.** All 700 methods ship active in Release 1 across build stages
  `B2`–`B4` (part 33, ADR-0089, ADR-0091), with flags hiding only unbuilt
  methods during development.

## Open questions

Open questions: none. Resolved by ADR-0029. The accepted recommendations are in
the design: a method that could not run is shown as "not run" with
renormalized weights and appears in the explanation (Combining scores and
weights), and the registry is generated from the family files (Catalog as
source).
