# ADR-0065: Synthetic query and clickstream generation for cold start

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

The world model (ADR-0058) and RLAIF judge harness (ADR-0062) require realistic
query and clickstream distributions to bootstrap before a new forum or new
section accumulates sufficient Search Console and GA4 history. However,
uncalibrated synthetic data can introduce distribution shift, and blending
synthetic records into real outcome learning without strict provenance would
corrupt live evaluation.

## Decision

Add **synthetic query and clickstream generation for cold start** to part 21
(`docs/spec/21-search-model.md`) and its traceability matrix
(`docs/traceability/21-search-model.md`, `REQ-21-075` and `REQ-21-076`):

1. **Owning module and lane:** Owned by `search_model` (no new module). Runs
   exclusively in the **overnight** (or optional GPU worker) lane inside the
   ephemeral worker container — never in the core Spring Boot web JVM.
2. **Memory estimate (ADR-0034):** Peak ephemeral worker budget <= 2.5 GB
   (within the 13 GB host cap; zero always-on RAM).
3. **Calibration and mandatory provenance:**
   - Synthetic queries and simulated clickstreams are generated from forum
     thread content and calibrated against the first real Search Console
     impression/click distributions once available (KS-distance / quantile
     calibration).
   - Used strictly to bootstrap the world model (ADR-0058) and RLAIF judge
     harness (ADR-0062).
   - Every synthetic row carries immutable `data_provenance = SYNTHETIC_COLD_START`
     and is **never blended into real outcome learning or release-gate
     evaluation** without an explicit provenance filter (real-only evaluation
     sets strictly exclude synthetic rows).
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `search_model.synthetic_cold_start` (ADR-0028, off by default); once
   shipped, the permanent kill switch lives in dashboard M1.10 (ADR-0028).
   Disabling it excludes all `SYNTHETIC_COLD_START` rows immediately; real
   Search Console and GA4 tables remain untouched.
5. **Evaluation evidence plan:** Calibrated synthetic distributions must pass
   statistical similarity checks against the first real Search Console window
   and improve cold-start world-model warm-up without degrading real holdout
   metrics.
6. **Data stored and retention:** Synthetic query/clickstream tables stored in
   the `search_model` schema in PostgreSQL (and Parquet snapshots per
   ADR-0025), automatically pruned once real Search Console history exceeds
   `search_model.synthetic.retire_after_real_days` (default `90`).
7. **Licence check (ADR-0021):** Uses an Apache-2.0 / MIT local LLM via
   `llama.cpp` (MIT) and verified Apache-2.0 Apache Commons Statistics /
   Hipparchus for calibration, with primary-source licence verification before
   first use per ADR-0021.

## Alternatives considered

* **Waiting months with zero world-model warm-up:** Delays phase 3 readiness on
  new sections.
* **Blending synthetic data silently into real training sets:** Corrupts real
  outcome metrics and violates auditability.

## Consequences

* Safely bootstraps the world model and judge harness during cold start while
  guaranteeing zero contamination of real outcome learning.
* Amends `docs/spec/21-search-model.md` and
  `docs/traceability/21-search-model.md`.
* Open question: Should synthetic cold-start data be automatically retired once
  real Search Console history reaches `90` days
  (`search_model.synthetic.retire_after_real_days = 90`) (proposed: yes, `90`
  days; owner to confirm on ADR acceptance)?
