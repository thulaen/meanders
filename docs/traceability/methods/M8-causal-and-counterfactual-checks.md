# Traceability: family M8, causal and counterfactual checks

Status: Approved 2026-12-03 with its part (ADR-0082, ADR-0091) (format: [README](../README.md))
Part: [M8](../../methods/M8-causal-and-counterfactual-checks.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-M8-001 | M8.1 computes trimmed doubly robust AIPW causal lift (`m8.aipw.propensity_trim`, `m8.aipw.min_treated_pages`). | M8.1 Doubly robust AIPW lift estimator | Recovers true synthetic lift accurately even when either propensity or outcome model is misspecified. | Treated pages below `m8.aipw.min_treated_pages` returns insufficient-data verdict cleanly (derived). | none yet |
| REQ-M8-002 | M8.2 constructs simplex-weighted synthetic control counterfactuals with placebo checks (`m8.synth.pre_weeks`, `m8.synth.max_donors`). | M8.2 Synthetic control counterfactual builder | Recovers injected +15% lift with top-tail placebo rank and near-zero lift on untreated placebos. | Zero eligible donors returns insufficient-controls verdict cleanly (derived). | none yet |
| REQ-M8-003 | M8.3 computes Callaway-Sant'Anna staggered cohort DiD (`m8.csdid.min_cohort_size`, `m8.csdid.pretrend_alpha`). | M8.3 Staggered cohort diff-in-diff estimator | Recovers heterogeneous staggered effects without sign flip where naive pooled DiD fails. | Pre-trend test failure flags parallel-trends violation before promotion (derived). | none yet |
| REQ-M8-004 | M8.4 runs cross-fitted double/debiased ML orthogonal lift (`m8.dml.cv_folds`, `m8.dml.min_samples`) during `Heavy-JVM`. | M8.4 Double debiased ML orthogonal lift | Achieves valid 95% CI coverage on nonlinear confounded data where naive regression biases heavily. | Samples below `m8.dml.min_samples` skips DML and reports insufficient data (derived). | none yet |
| REQ-M8-005 | M8.5 enforces propensity-score overlap and standardized-difference balance guards (`m8.ps.max_smd`, `m8.ps.overlap_min`). | M8.5 Propensity-score balance and IPW guard | Imbalanced split (SMD 0.45) is rejected; balanced split (SMD 0.04) passes. | Zero-variance covariate handled without divide-by-zero in SMD denominator (derived). | none yet |
| REQ-M8-006 | M8.6 computes Bayesian structural counterfactual lift intervals (`m8.bsts.credible_level`, `m8.bsts.pre_min_days`) during `Heavy-JVM`. | M8.6 Bayesian structural counterfactual lift | Injected +20% click shift sits inside 95% interval; zero-shift series contains 0. | Pre-period shorter than `m8.bsts.pre_min_days` returns insufficient-history verdict (derived). | none yet |
| REQ-M8-007 | M8.7 computes Rosenbaum hidden-confounder sensitivity bounds (`m8.rosenbaum.min_gamma`, `m8.rosenbaum.alpha`). | M8.7 Rosenbaum hidden-confounder sensitivity | Fragile result fails at Gamma 1.30; strong consistent gain stays significant above Gamma 1.30. | All-zero matched pair differences return non-significant bound without NaN (derived). | none yet |
| REQ-M8-008 | M8.8 verifies adjustment sets against Meanders' causal DAG backdoor criterion (`m8.dag.reject_colliders`, `m8.dag.max_adjustment_vars`). | M8.8 Causal DAG backdoor adjustment audit | Post-treatment descendant in covariates fails check; valid pre-treatment set passes. | Empty adjustment set allowed only when treatment is strictly randomized (derived). | none yet |
| REQ-M8-009 | M8.9 audits treated-control network spillover / SUTVA interference (`m8.sutva.max_cross_edge_ratio`, `m8.sutva.min_hop_buffer`). | M8.9 Potential-outcomes SUTVA interference guard | 40% direct cross-links from treated to controls triggers cluster-level separation. | Disconnected graph with zero cross-edges passes with 0.0 spillover ratio (derived). | none yet |
| REQ-M8-010 | M8.10 computes instrumental-variable local lift with first-stage strength guard (`m8.iv.min_first_stage_f`, `m8.iv.min_complier_share`). | M8.10 Instrumental-variable local lift check | Weak instrument (F = 2) rejected as under-identified; strong encouragement instrument recovers true complier lift. | Zero complier share rejected before Wald division to prevent infinity (derived). | none yet |
| REQ-M8-011 | Each M8 method is gated by OpenFeature flag `methods.m8.<number>` (default off while unbuilt) and removed once built so no agent or meta-algorithm can switch it off (ADR-0017, ADR-0091). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has flag removed and enforces positive floor weight (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-M8-012 | Each M8 method emits telemetry for calls, `Heavy-JVM` evaluation p50/p95 duration, balance/SUTVA rejections, Rosenbaum Gamma, and memory under `resources.cap_gb`. | Feature flags and telemetry | Execute M8 causal pipeline and verify all telemetry metrics are emitted (derived). | High-cardinality page IDs excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
