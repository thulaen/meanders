# Methods framework

Status: Approved by the owner on 2026-12-02
Part: 7 of the Meanders specification
Related: [part 3](03-architecture.md),
[method catalog](../methods/README.md),
[Appendix A](appendix-a-patent-research.md),
[ADR-0014](../adr/0014-patent-research-process.md),
[ADR-0017](../adr/0017-method-catalog-approval-and-balance.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[handoff brief](../handoff-brief.md)

## Context

The catalog describes 450 methods: 200 content methods in families C1 to C20,
200 internal-linking methods in families L1 to L20 and 50 meta-algorithms in
M1 to M5. The family files hold what each method does. This part specifies how
the methods run: the interface, composition, weights, flags, telemetry,
versioning and testing. It covers gaps 30, 69 and the method side of gap 13.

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

### Three kinds

| Kind | Families | Output | Weight |
|---|---|---|---|
| Scoring method | Most C and L methods | A score from 0 to 1 and a reason code | Yes, from the family's weight table |
| Rule or check | Methods marked "none (rule)" | Pass, fail or flag with a reason code | No |
| Meta-algorithm | M1 to M5 | A proposed or applied settings action, with evidence | No |

A rule that also feeds a soft score has a weight for the score only, and the
rule stays fixed (ADR-0017).

### Interface

Each method is a Java class that implements a small interface for its kind.

* `MethodDescriptor`: identifier (`L9.3`), family, version, kind, settings
  schema, input declaration, and the source record in the catalog.
* Scoring method: `score(Input, Settings) -> Result(score, reasonCode,
  evidence)`. The input is an immutable record holding only the data the method
  declared.
* Rule: `check(Input, Settings) -> Verdict(pass|fail|flag, reasonCode)`.
* Meta-algorithm: `propose(Observations, Settings) -> Proposal` and `apply` is
  done only by the settings module after M1 checks.

A method has no field that holds state between calls, performs no input or
output and uses no clock or random source except one passed in. The engine
passes in a seeded random source and a clock.

### Engines

* The **content engine** (module 12) runs C methods for an article plan, a page
  or a draft.
* The **linking engine** (module 13) runs L methods for a source post and its
  candidate destinations, in the pipeline order of the brief: candidate
  generation (L1 to L4), then rescoring (L12), then final ranking (L13), then
  business rules (L14, L11, L15, L10 and the content policy, as in part 8),
  then explanation (L20). Learning (L18, L19) runs beside the pipeline on
  decisions and outcomes and feeds the next ranker version.
* The **meta engine** (module 14) runs M methods on schedules and on events,
  in the order that M5.1 sets and under M1's veto.

Each engine reads the registry of descriptors, resolves flags and settings for
the site, runs methods in parallel where they are independent (bounded
`StructuredTaskScope`), and merges results.

### Combining scores and weights

* A family's scoring methods combine as a weighted sum. Weights come from the
  family file's table, are per site and live in settings (versioned).
* **Bounds.** M1.1 stores for each weight a floor above zero, a ceiling and a
  share cap. A weight outside bounds is rejected on write, and a computed
  weight is clamped and recorded. The engine reads weights only from the
  settings module, never from its own copy.
* **Normalization.** The engine renormalizes the weights of the methods that
  ran so they sum to 1. A method that could not run because data was missing
  contributes nothing, and the result lists it as "not run", so a missing input
  does not look like a score of zero.
* **Rules.** In the linking engine, rules run in the business rules stage, after
  final ranking (part 8 and the brief). A failing rule vetoes a candidate,
  removes it from the list and never changes the score of any other
  candidate. Flags go to the explanation. In the content engine, rules run
  beside the scoring methods of an article plan, page or draft, and a failing
  rule blocks the plan item the same way.
* **Reason codes.** Every result carries a code from a published list, so
  explanations (L20) and the dashboard use the same words.

### Feature flags and lifecycle

* A method has a flag `methods.<family>.<number>`. The flag exists only while
  the method is not built, defaults to off, and is removed when the method is
  built (ADR-0017). A built method can be switched off only by the owner, for
  safety, through M1.10. Agents and the tuner never switch a method off or set
  a weight to zero.
* **States.** Planned (flag off, hidden), built (no flag, in use), and
  switched off by the owner (shown on the dashboard).
* **Order of building.** Phase 1 builds the foundation methods that the ledger
  and duplicate checks need (C6 and its inputs: the ledger of part 9, Search Console data of
  part 5, and hybrid retrieval with near-duplicate hashes of part 6), run by
  the content engine in a reduced form. Phase 2 builds the link methods that do not depend on a learned
  ranker, and the linking engine ranks suggestions with their weighted sum
  alone. Phase 3 builds the rest and the learned ranker (part 1).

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
* Core logic (the ranking, ledger, methods and data-safety paths) gets line,
  branch and MC/DC-equivalent coverage and full mutation coverage (part 15).
* A contract test runs every method against the interface's rules, so a new
  method cannot break the engine.

### Weight table check

A Tier 2 test reads the weight table of every family that has scoring methods
and checks ADR-0017: starting weights sum to 1.00, every floor is above zero,
every starting weight is inside its floor and ceiling, and every share cap is
at least its ceiling. A family with no scoring methods (rules, checks,
measurements and the meta-algorithms M1 to M5) passes a different check. Its
file must either say "no weights" (or "no weight applies") in its
introduction, or every method record in it must say `Weight: none (rule)`. The
test accepts either form and fails on a family with neither.

Bounds win over the sum. Renormalization never lifts a weight past its
ceiling or share cap: M1.1 clamps it again and records the clamp. The excess
goes to the methods that still have room, and this repeats until no weight
exceeds its bound. If every method sits at its bound and the weights still
sum to less than 1, the engine keeps the clamped weights, records "weight sum
below 1", and divides the weighted sum by the weight sum so that the score
stays between 0 and 1.

### Catalog as source

The family files are the source for the descriptors' text: names, sources,
settings and tests. A build step reads them and generates the registry and the
settings declarations, so the code and the catalog cannot drift. A mismatch
fails Tier 2.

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
* **Rollout.** Flags and the phase order of part 1.

## Open questions

Open questions: none. Resolved by ADR-0029. The accepted recommendations are in
the design: a method that could not run is shown as "not run" with
renormalized weights and appears in the explanation (Combining scores and
weights), and the registry is generated from the family files (Catalog as
source).
