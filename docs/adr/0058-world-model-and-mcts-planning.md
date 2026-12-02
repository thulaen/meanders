# ADR-0058: World model and Monte Carlo tree search planning

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 21 (`docs/spec/21-search-model.md`) models search outcomes and signals,
while part 8 evaluates individual link or content actions myopically. Multi-step
forum actions — such as inserting internal links, merging duplicate threads, or
refreshing decaying pages — interact over time through ranking, click share,
and cannibalization. A learned world model paired with Monte Carlo tree search
(MCTS) lets Meanders simulate multi-step action sequences under crawl and owner
effort budgets before proposing a plan.

## Decision

Add a **world model and MCTS planner** to part 21
(`docs/spec/21-search-model.md`) and its traceability matrix
(`docs/traceability/21-search-model.md`, `REQ-21-073` and `REQ-21-074`):

1. **Owning module and lane:** Owned by `search_model` (no new module).
   Training and MCTS planning run exclusively in the **overnight** (or optional
   GPU worker) batch lane inside the ephemeral worker container — never in the
   core Spring Boot web JVM.
2. **Memory estimate (ADR-0034):** Peak ephemeral worker budget <= 1.2 GB during
   overnight training/rollouts (within the 13 GB host cap; zero always-on RAM).
3. **Architecture and budgets:** The world model predicts 30/90-day ranking,
   click, and cannibalization deltas from bitemporal graph and Search Console
   snapshots (ADR-0044, ADR-0053). MCTS explores candidate action trees bounded
   by crawl budget, owner effort budget, and per-run simulation cap
   (`search_model.mcts.max_rollouts`, default `500`), passing proposed plans
   through the SMT policy verifier (ADR-0054).
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `search_model.world_model_mcts` (ADR-0028, off by default); once
   shipped, the permanent kill switch lives in dashboard M1.10 (ADR-0028).
   Disabling it immediately reverts planning to the deterministic phase 2/3
   heuristic planner, with previous model weights pinned in the model registry
   for instant rollback.
5. **Evaluation evidence plan:** Trained and evaluated in the offline
   simulation harness; promoted only on statistically significant paired
   bootstrap gain over the incumbent planner.
6. **Data stored and retention:** Rollout traces and predicted vs. observed
   outcome calibration rows stored in the `search_model` schema in PostgreSQL,
   retained for 365 days (or archived to Parquet per ADR-0025).
7. **Licence check (ADR-0021):** Implemented in clean-room Java 25 using
   verified Apache-2.0 libraries (XGBoost4J, Hipparchus); optional ONNX Runtime
   usage remains subject to primary-source MIT licence verification before
   first use per ADR-0021.

## Alternatives considered

* **Myopic single-step ranking only:** Misses multi-step cannibalization and
  link-equity compounding effects.
* **Online RL directly on live forum traffic:** Violates part 22 (no live
  traffic experiments) and risks harming search visibility.

## Consequences

* Enables multi-step, budget-aware strategic planning with auditable rollout
  traces and zero always-on memory overhead.
* Amends `docs/spec/21-search-model.md` and
  `docs/traceability/21-search-model.md`.
* Open question: Should the default overnight MCTS rollout cap be `500`
  simulations per planning run (`search_model.mcts.max_rollouts = 500`)
  (proposed: yes, `500` rollouts to bound overnight worker runtime and memory;
  owner to confirm on ADR acceptance)?
