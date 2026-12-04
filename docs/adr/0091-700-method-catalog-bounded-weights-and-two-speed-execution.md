# ADR-0091: 700-method catalog expansion, bounded autopilot weights, and two-speed execution

Status: Accepted (amended in part by ADR-0097: two-level weights, typed M SPI, M5.1 DAG, correlation-cluster caps, and cold-start guards)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the expansion and hardening plan on
2026-12-03 after the design interview. Drafted by an agent.

## Context

The initial catalog (ADR-0017, ADR-0029, ADR-0073) specified 450 methods across
45 families (`C1`–`C20`, `L1`–`L20`, `M1`–`M5`). On 2026-12-03 the owner
decided to deepen cross-disciplinary internal linking and mathematical/statistical
autopilot coverage and require all 700 methods before first launch, while
keeping the stack strictly Java 25, TypeScript, and PHP (no C#/.NET runtime)
and staying strictly inside the `13.00 GB` memory proof (Part 34) and 2-second
online p95 latency target.

## Decision

This ADR amends ADR-0001, ADR-0003, ADR-0017, ADR-0073, ADR-0081 (item 5), and
ADR-0082 for Release 1 scope:

1. **700 methods in Release 1 (`200 C + 300 L + 200 M`).** Release 1
   consolidates the previously phased catalog (amending ADR-0001, ADR-0003, and
   ADR-0081 item 5): all 700 methods across 70 families (10 methods per family),
   internal linking, learning-to-rank, autopilot tuning, and ADR-0003's ranking
   gates are specified and required active before first launch. Individual
   methods sit behind OpenFeature flags (ADR-0017, ADR-0028) solely while
   unbuilt during development, and every flag transitions to active once built
   and verified before Release 1 ships:
   * **+100 cross-pollination internal linking methods (`L21`–`L30`):**
     * Biology (30): `L21` Foraging & Pheromone Trails, `L22` Ecology &
       Homeostasis, `L23` Neuro-Vascular Morphogenesis.
     * Physics (30): `L24` Diffusion & Thermodynamics, `L25` Fields, Gravity &
       Mechanics, `L26` Waves, Optics & Percolation.
     * Law (20): `L27` Precedent & Citation Authority, `L28` Evidence, Burden &
       Statutory Structure.
     * Game Theory (20): `L29` Cooperative & Auction Allocation, `L30`
       Equilibrium & Evolutionary Dynamics.
   * **+150 mathematical & statistical meta-algorithms (`M6`–`M20`, 200 meta
     methods total):** `M6` Bayesian Inference, `M7` Sequential & Bandit Tuning,
     `M8` Causal & Counterfactual Checks, `M9` Conformal Calibration, `M10`
     Robust & Nonparametric Stats, `M11` Information Theory & Optimal Transport,
     `M12` Time-Series & State-Space Control, `M13` Changepoint & Anomaly
     Detection, `M14` Survival & Decay Analysis, `M15` Extreme-Value & Tail-Risk
     Bounds, `M16` Convex & Constrained Solvers, `M17` Multi-Objective Pareto
     Balancing, `M18` Stochastic Control & Optimal Stopping, `M19` Spectral &
     Matrix Methods, `M20` Meta-Learning & Ensemble Stacking.
2. **Bounded weights ("never off, never zero, never too high") with un-overridable
   safety vetoes.** Every scoring method in `C1`–`C20` and `L1`–`L30`, every
   meta-algorithm in `M6`–`M20`, and every scoring/evidence/search/allocation
   meta-method in `M2`–`M4` carries a starting weight, a strictly positive floor
   (`floor > 0`), a ceiling, and a share cap tuned continuously by the autopilot
   so the autopilot tunes every operational parameter of Meanders. Hard safety
   guardrails (`M1`) and audit/governance rules (`M5`) remain non-overridable
   hard vetoes that weights can never outvote.
3. **Two-speed execution inside 13.00 GB RAM.** Heavy whole-site graph, physics,
   biology, legal-precedent, game-theory, and deep meta-optimizer computations
   execute during the scheduled `Heavy-JVM` window (3.70 GB override, ADR-0087)
   and write compact per-page/per-edge lookup tables to PostgreSQL and bounded
   Caffeine caches. Online daytime scoring evaluates all 300 linking methods in
   parallel via Java 25 `StructuredTaskScope` and Vector API over those cached
   features, preserving the `<= 2s` p95 online latency target and exact `13.00 GB`
   memory proof.
4. **Strict clean-room primary-source provenance (ADR-0014) and readiness hook
   regex expansion (amending ADR-0082).** Every one of the 250 new methods is
   backed by a verified primary patent or peer-reviewed academic paper with an
   explicit clean-room note, bounded weight table, test cases, edge cases, and
   per-family traceability file under `docs/traceability/methods/`. To validate
   `L21`–`L30` and `M6`–`M20`, `FAM_RE` in `tools/hooks/readiness/common.sh`
   expands from `C([1-9]|1[0-9]|20)|L([1-9]|1[0-9]|20)|M[1-5]` to
   `C([1-9]|1[0-9]|20)|L([1-9]|[12][0-9]|30)|M([1-9]|1[0-9]|20)` (authorized
   under `Owner-Approval: ADR-0095` alongside the hook upgrade and Part 23
   `REQ-23-081` update).
5. **No C# / .NET runtime.** The application stack stays strictly Java SE 25 LTS,
   TypeScript/React, and PHP 8 (XenForo add-on), avoiding a fourth runtime,
   extra RAM overhead, and split build gates.

## Alternatives considered

* **Defer the +250 methods to Release 2:** Rejected by the owner; Release 1 must
  ship with the full 700-method catalog wired up and tuned by the autopilot.
* **Make `M1` guardrails and `M5` audit rules soft-weighted:** Rejected; safety
  and governance invariants must never be outvoted by statistical scorers.
* **Compute whole-site physics/game-theory graphs live per request:** Rejected;
  breaks the 2-second online latency budget and 13.00 GB memory proof.
* **Add C#/.NET for math/tooling:** Rejected; adds 300–500 MB RAM and a fourth
  build/test toolchain without solving anything Java 25 + Smile / Hipparchus /
  Apache Commons Statistics & Numbers / Vector API (ADR-0021, ADR-0036) cannot
  already do natively.

## Consequences

* `docs/methods/` expands from 45 to 70 family files (`700` methods), and
  `docs/traceability/methods/` expands from 45 to 70 traceability files.
* Parts 1, 7, 8, 23, 25, 27, 29, 30, 33, 34, Appendix A, `docs/methods/README.md`,
  and `tools/hooks/readiness/common.sh` (`FAM_RE`, under `Owner-Approval: ADR-0095`)
  reflect the 700-method catalog, bounded meta-weights, and two-speed execution.
