# Configuration registry specification

Status: Approved by the owner on 2026-12-07 (ADR-0074, ADR-0090, ADR-0092, ADR-0093, ADR-0094, ADR-0096, ADR-0097, ADR-0098, ADR-0105, ADR-0107, ADR-0108, ADR-0109)
Part: 27 of the Meanders specification
Related: [part 1](01-context-goals-non-goals.md),
[part 2](02-domain-model-and-glossary.md), [part 3](03-architecture.md),
[part 4](04-infrastructure.md), [part 5](05-data-and-integrations.md),
[part 6](06-language-and-retrieval.md), [part 7](07-methods-framework.md),
[part 8](08-ranking-learning-evaluation.md),
[part 9](09-ledger-and-planning.md), [part 10](10-xenforo-add-on.md),
[part 11](11-mcp-toolkit-and-policy.md),
[part 13](13-security-and-privacy.md),
[part 14](14-reliability-and-operations.md), [part 15](15-quality-gates.md),
[part 17](17-process-and-documentation.md),
[part 21](21-search-model.md),
[part 22](22-operations-and-reliability.md),
[part 23](23-aegis-and-quality-loop.md),
[part 24](24-foresight-workflow.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 28](28-failure-analysis.md),
[part 32](32-evolution-strategy.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0076](../adr/0076-single-balanced-profile-and-budget-decisions.md),
[ADR-0079](../adr/0079-staged-weekend-suites-on-the-dell.md),
[ADR-0080](../adr/0080-weekend-run-window-on-demand-stages-and-priority.md),
[ADR-0090](../adr/0090-close-method-setting-ownership-conflicts.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[ADR-0108](../adr/0108-three-subagent-floor-and-concurrency-cap.md),
[ADR-0109](../adr/0109-runtime-errors-checklist-and-two-subagent-cap.md)

## Purpose

This part is the single index of every operational setting that has a default
in parts 1 to 34, in the accepted ADRs, and in the owner decisions of ADR-0041,
and of every specification single-source-of-truth (SSOT) owner (ADR-0074). It
registers each of those settings with its owner part, default, allowed range,
unit, who can change it, and restart behavior. Feature flags (ADR-0028) are
registered here too, with the default `off`. Settings of the method records in
`docs/methods/` are owned by their method record (ADR-0017) and are not copied
here. This part also defines the SSOT owner table and specifies readiness rule
R14 (implemented in `tools/hooks/readiness/rules-r14.sh`, ADR-0086, `REQ-23-090`).

## Rules

* **Single owner.** Every setting, constraint, budget, schema, state machine,
  and error code has exactly one owning part or ADR listed in the tables below
  (ADR-0074).
* **Cite, never restate.** Non-owning parts cite the owner part or requirement
  ID and setting name, and never restate the numeric value or table. Memory
  numbers live only in part 34. The default in each registry row equals the
  value stated in its owner part.
* **Naming a value.** A value that a part states without a name gets a setting
  name, written next to the value in the owner part. The value stays in the
  owner part, and this registry only indexes it.
* **Range status.** The Range status column says where the allowed range
  comes from. `approved` marks a range approved with this part (ADR-0074).
  `stated` marks a range that the owner part, an accepted ADR or ADR-0028
  states. `proposed` marks a range that no part states: it is a safe starting
  limit from this registry, never a new default, and it stays `proposed` until
  an ADR of the owner confirms or changes it.
* **Startup validation.** The `settings` module validates every setting against
  its allowed range on startup. A value outside the allowed range fails startup
  immediately with a typed configuration error naming the setting, the value,
  and the allowed range.
* **Change authority.** Settings marked `Owner (ADR)` require an accepted ADR
  before their default or range changes. Settings marked `Owner` can be changed
  by the owner in the dashboard or environment file. Settings marked `Operator`
  can be changed by the owner or an authorized MCP tool call within the allowed
  range.
* **Restart behavior.** A setting marked `Restart: Yes` is read at process
  start and requires a service restart (or Compose recreate) to take effect. A
  setting marked `Restart: No` reloads dynamically through the `settings`
  module and emits a configuration-change audit event.

## Configuration registry

| Setting | Owner part | Default | Allowed range | Unit | Who can change | Restart | Range status |
|---|---|---|---|---|---|---|---|
| `holdout.share_pct` | 1 | 5 | 1 to 20 | percent of pages | Owner | No | proposed |
| `chunking.max_tokens` | 2 | 8000 | 1000 to 8000 | tokens | Owner (ADR) | No | proposed (the upper bound is the `Heavy-Native-AI` late-chunking window of part 6, ADR-0092) |
| `chunking.day_max_tokens` | 2 | 1024 | 512 to 1024 | tokens | Owner (ADR) | No | approved (ADR-0092, Gap 136 / #40 daytime `llm-embed` window) |
| `chunking.target_tokens` | 2 | 1000 | 200 to 4000 | tokens | Owner | No | proposed |
| `chunking.min_tokens` | 2 | 100 | 50 to 500 | tokens | Owner | No | proposed |
| `temporal.closed_workflow_retention_days` | 3 | 14 | 7 to 60 | days | Owner | Yes | approved |
| `worker.clock_skew_max_seconds` | 3 | 2 | 1 to 30 | seconds | Operator | No | proposed |
| `metrics.retention_days` | 4 | 15 | 7 to 90 | days | Owner | Yes | approved |
| `metrics.retention_size_gb` | 4 | 2 | 1 to 10 | GB | Owner | Yes | approved |
| `logs.retention_size_gb` | 4 | 4 | 1 to 32 | GB | Owner | Yes | approved (ADR-0093) |
| `traces.retention_days` | 4 | 14 | 7 to 90 | days | Owner | Yes | approved (ADR-0093) |
| `traces.retention_size_gb` | 4 | 2 | 1 to 16 | GB | Owner | Yes | approved (ADR-0093) |
| `postgres.wal.max_local_gb` | 4 | 8 | 2 to 32 | GB | Owner | No | approved (ADR-0096) |
| `opensearch.knn.circuit_breaker_mb` | 4 | 256 | 128 to 512 | MB | Owner | Yes | approved (ADR-0097, Gap 251) |
| `opensearch.bool.max_clause_count` | 4 | 4096 | 1024 to 16384 | clauses | Owner | Yes | approved (ADR-0097, Gap 251) |
| `opensearch.watermark.low_pct` | 4 | 80 | 70 to 90 | percent | Owner | No | approved (ADR-0096) |
| `opensearch.watermark.high_pct` | 4 | 92 | 85 to 95 | percent | Owner | No | approved (ADR-0096) |
| `opensearch.watermark.flood_stage_pct` | 4 | 97 | 90 to 98 | percent | Owner | No | approved (ADR-0096) |
| `kafka.log.retention_hours` | 4 | 168 | 48 to 336 | hours | Owner | Yes | approved (ADR-0096) |
| `kafka.log.retention_bytes_gb` | 4 | 4 | 1 to 16 | GB | Owner | Yes | approved (ADR-0096) |
| `docker.log.max_size_mb` | 4 | 50 | 10 to 200 | MB | Owner | Yes | approved (ADR-0096) |
| `docker.log.max_files` | 4 | 3 | 2 to 10 | files | Owner | Yes | approved (ADR-0096) |
| `storage.inode_warn_pct` | 4 | 80 | 70 to 95 | percent | Owner | No | approved (ADR-0096) |
| `scheduler.quiet_hours_start` | 4 | 01:00 | 00:00 to 23:59 | local wall time | Owner | No | proposed |
| `scheduler.quiet_hours_end` | 4 | 06:00 | 00:00 to 23:59 | local wall time | Owner | No | proposed |
| `storage.free_warn_pct` | 4 | 20 | 10 to 40 | percent free | Owner | No | proposed |
| `storage.free_stop_pct` | 4 | 8 | 5 to 30 | percent free | Owner | No | proposed |
| `storage.free_hard_pct` | 4 | 3 | 2 to 15 | percent free | Owner | No | proposed |
| `codebuild.cost.soft_warn_eur` | 4 | 35 | 10 to 45 | EUR/month | Owner | No | approved (ADR-0107) |
| `codebuild.cost.hard_cutoff_eur` | 4 | 45 | 15 to 49 | EUR/month | Owner | No | approved (ADR-0107; strictly < codebuild.cost.monthly_cap_eur) |
| `codebuild.cost.monthly_cap_eur` | 4 | 50 | 20 to 100 | EUR/month | Owner (ADR) | No | approved (ADR-0107) |
| `codebuild.kill_timeout_minutes` | 4 | 45 | 15 to 60 | minutes | Owner | No | approved (ADR-0107; AWS safety kill-switch, distinct from 15m/30m test SLA) |
| `codebuild.stall_kill_minutes` | 4 | 5 | 2 to 15 | minutes | Owner | No | approved (ADR-0107; no-output/no-progress hung-test stall killer) |
| `codebuild.artifact_retention_days` | 4 | 7 | 1 to 30 | days | Owner | No | approved (ADR-0107) |
| `codebuild.dell_artifact_cap_gb` | 4 | 2 | 1 to 10 | GB | Owner | No | approved (ADR-0107) |
| `codebuild.shard.max_modules_per_build` | 4 | 3 | 1 to 6 | modules | Owner | No | approved (ADR-0107) |
| `guard.fresh.ga4_lag_days` | 5 | 2 | 1 to 3 | days | Owner | No | approved (ADR-0090) |
| `retention.rendered_text_days` | 5 | 90 | 30 to 365 | days | Owner | No | proposed |
| `retention.rejected_raw_days` | 5 | 30 | 7 to 90 | days | Owner | No | proposed |
| `crawl.concurrency` | 5 | 1 | 1 to 4 | concurrent requests | Owner | No | proposed |
| `migration.parallel_run_weeks` | 5 | 2 | 1 to 8 | weeks | Owner | No | proposed |
| `wikidata.min_distinct_threads` | 5 | 3 | 2 to 20 | distinct threads | Owner | No | approved (ADR-0096, Gap 114 / #18) |
| `nlp.corenlp.english_min_confidence` | 6 | 0.85 | 0.50 to 0.99 | confidence | Owner | No | approved (ADR-0097, Gap 259) |
| `nlp.corenlp.max_sentence_tokens` | 6 | 120 | 40 to 250 | tokens | Owner | No | approved (ADR-0097, Gap 259) |
| `nlp.corenlp.max_mentions_per_post` | 6 | 250 | 50 to 1000 | mentions | Owner | No | approved (ADR-0097, Gap 259) |
| `nlp.corenlp.post_timeout_seconds` | 6 | 30 | 5 to 120 | seconds | Owner | No | approved (ADR-0097, Gap 259) |
| `retrieval.first_pass.candidates` | 6 | 200 | 50 to 1000 | candidates | Owner | No | proposed |
| `retrieval.rerank.top_n` | 6 | 50 | 10 to 200 | candidates | Owner | No | proposed |
| `retrieval.late_interaction.min_gain` | 6 | 0.01 | 0.001 to 0.05 | absolute nDCG@10 | Owner | No | proposed |
| `retrieval.lora.rank` | 6 | 16 | 4 to 64 | rank | Owner | No | proposed |
| `retrieval.sparse.batch_mode` | 6 | doc-only | doc-only or asymmetric | mode | Owner | No | proposed (the default is derived: asymmetric mode is off by default in part 6) |
| `knowledge.embeddings.dim` | 6 | 1024 | 256 to 2048 | dimensions | Owner (ADR) | Yes | proposed |
| `knowledge.graphrag.min_support_score` | 6 | 0.60 | 0.30 to 0.95 | score | Owner | No | proposed |
| `knowledge.rotate_embeddings` | 6 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `knowledge.complex_embeddings` | 6 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `knowledge.temporal_graph` | 6 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `knowledge.graphrag` | 6 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `retrieval.lora_continual_learning` | 6 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `retrieval.sparse_asymmetric` | 6 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `methods.synthesis.rejected_retention_days` | 7 | 90 | 30 to 365 | days | Owner | No | proposed |
| `methods.synthesis_loop` | 7 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `ranking.retrain.min_new_labels` | 8 | 200 | 50 to 5000 | labels | Owner | No | proposed |
| `ranking.audit.sample_per_week` | 8 | 20 | 5 to 200 | labels per week | Owner | No | proposed |
| `ranking.audit.min_agreement` | 8 | 80 | 50 to 99 | percent | Owner | No | proposed |
| `ranking.eval.min_set_size` | 8 | 500 | 100 to 10000 | labeled pairs | Owner | No | proposed |
| `ranking.shadow.min_decisions` | 8 | 50 | 10 to 1000 | decisions | Owner | No | proposed |
| `evidence.sample.min_pages` | 8 | 30 | 10 to 500 | pages | Owner | No | proposed |
| `evidence.did.window_weeks` | 8 | 6 | 4 to 8 | weeks | Owner | No | stated (part 8) |
| `ranking.conformal.window_days` | 8 | 90 | 30 to 365 | days | Owner | No | proposed |
| `ranking.conformal.min_samples` | 8 | 200 | 50 to 5000 | samples | Owner | No | proposed |
| `ranking.conformal.alpha` | 8 | 0.05 | 0.01 to 0.20 | miscoverage ratio | Owner | No | proposed |
| `ranking.active_learning.control_ratio` | 8 | 0.20 | 0.05 to 0.50 | ratio | Owner | No | proposed |
| `ranking.ips.window_days` | 8 | 90 | 30 to 365 | days | Owner | No | proposed |
| `ranking.ips.min_propensity` | 8 | 0.10 | 0.01 to 0.50 | propensity | Owner | No | proposed |
| `ranking.autotuner.pareto_point` | 8 | BALANCED | the named operating-point presets (only BALANCED is defined) | preset | Owner | No | proposed (no other preset is named in part 8 or ADR-0051) |
| `ranking.interleaving.min_sessions` | 8 | 50 | 20 to 1000 | sessions | Owner | No | proposed |
| `ranking.cascade.max_thinking_tokens` | 8 | 2048 | 256 to 4096 | tokens | Owner | No | proposed (the upper bound is stated in part 8) |
| `ranking.cascade.verdict_reserve_tokens` | 8 | 512 | 128 to 1024 | tokens | Owner | No | proposed |
| `ranking.cascade.max_items_per_run` | 8 | 100 | 10 to 1000 | items | Owner | No | proposed |
| `ranking.cascade.trace_retention_days` | 8 | 90 | 30 to 365 | days | Owner | No | proposed |
| `ranking.rlaif.decay_half_life_days` | 8 | 60 | 14 to 365 | days | Owner | No | proposed |
| `ranking.rlaif.audit_sample_rate` | 8 | 0.10 | 0.01 to 0.50 | ratio | Owner | No | proposed |
| `ranking.offpolicy.dr_clip` | 8 | 0.10 | 0.01 to 0.50 | ratio | Owner | No | proposed |
| `ranking.sequential.alpha` | 8 | 0.05 | 0.01 to 0.20 | ratio | Owner | No | proposed |
| `ranking.sequential.cuped_min_samples` | 8 | 200 | 50 to 5000 | samples | Owner | No | proposed |
| `ranking.calibration.bins` | 8 | 10 | 5 to 20 | bins | Owner | No | proposed |
| `ranking.calibration.abstain_cost` | 8 | 0.30 | 0.05 to 0.90 | ratio | Owner | No | proposed |
| `searchmodel.uplift.min_samples` | 21 | 200 | 50 to 5000 | samples | Owner | No | proposed |
| `searchmodel.forecast.reconcile_method` | 21 | bottom-up | bottom-up, top-down, or optimal | method | Owner | No | proposed |
| `searchmodel.forecast.horizon_months` | 21 | 6 | 3 to 12 | months | Owner | No | proposed |
| `operations.slice.min_pages` | 14 | 30 | 10 to 500 | pages | Owner | No | proposed |
| `operations.slice.drift_mmd_threshold` | 14 | 0.10 | 0.01 to 0.50 | distance | Owner | No | proposed |
| `retrieval.distill.temperature` | 6 | 2.0 | 1.0 to 8.0 | temperature | Owner | No | proposed |
| `retrieval.distill.student_dim` | 6 | 384 | 128 to 1024 | dimensions | Owner | No | proposed |
| `gates.mutation.changed_line_min` | 15 | 90 | 80 to 100 | percent | Owner | No | proposed |
| `gates.flaky.max_retries` | 15 | 2 | 0 to 5 | retries | Owner | No | proposed |
| `gates.simulation.seed` | 15 | 42 | 0 to 999999 | seed | Owner | No | proposed |
| `gates.per_family.mutation_min` | 15 | 90 | 80 to 100 | percent | Owner | No | proposed |
| `reviews.registrar.required` | 17 | true | true or false | boolean | Owner | No | proposed |
| `reviews.github_block_missing_receipt` | 17 | true | true or false | boolean | Owner | No | proposed |
| `ranking.conformal_prediction` | 8 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `ranking.active_learning` | 8 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `ranking.position_bias_ips` | 8 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `ranking.pareto_autotuner` | 8 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `ranking.interleaving_eval` | 8 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `ranking.rlaif_judge` | 8 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `ranking.reasoning_cascade` | 8 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `guard.fresh.gsc_lag_days` | 9 | 3 | 3 to 5 | days | Owner | No | approved (ADR-0090) |
| `ledger.run.max_articles` | 9 | 4 | 1 to 4 | articles | Owner | No | approved (ADR-0090) |
| `ledger.pull.days` | 9 | 90 | 28 to 90 | days | Owner | No | approved (ADR-0090) |
| `ledger.candidate.min_impressions` | 9 | 20 | 20 to 100 | impressions | Owner | No | approved (ADR-0090) |
| `ledger.link.max_per_run` | 9 | 1 | 1 to 3 | links per page | Owner | No | proposed |
| `ledger.link.min_gap_days` | 9 | 7 | 1 to 30 | days | Owner | No | proposed (the plugin rule is one link per page per 7 days, read as a 7-day gap) |
| `ledger.link.max_30_days` | 9 | 4 | 1 to 10 | links per page | Owner | No | proposed |
| `ledger.link.sibling_max` | 9 | 1 | 0 to 3 | links | Owner | No | proposed |
| `ledger.link.total_min` | 9 | 1 | 0 to 5 | links per article | Owner | No | proposed |
| `ledger.link.total_max` | 9 | 2 | 1 to 10 | links per article | Owner | No | proposed |
| `ledger.anchor.close_max_30` | 9 | 1 | 1 to 5 | anchors per page | Owner | No | proposed |
| `ledger.support.spacing_days` | 9 | 14 | 14 to 30 | days | Owner | No | approved (ADR-0090) |
| `ledger.support.round1_max` | 9 | 3 | 1 to 3 | articles | Owner | No | approved (ADR-0090) |
| `ledger.support.hold_weeks` | 9 | 8 | 8 to 16 | weeks | Owner | No | approved (ADR-0090) |
| `ledger.support.graduate_position` | 9 | 7 | 1 to 7 | search position | Owner | No | approved (ADR-0090) |
| `ledger.support.improve_places` | 9 | 3 | 3 to 10 | positions | Owner | No | approved (ADR-0090) |
| `ledger.support.round2_max` | 9 | 2 | 1 to 2 | articles | Owner | No | approved (ADR-0090) |
| `ledger.plan.expiry_hours` | 9 | 48 | 24 to 48 | hours | Owner | No | approved (ADR-0090) |
| `ledger.plan.late_approval_hours` | 9 | 24 | 12 to 24 | hours | Owner | No | approved (ADR-0090) |
| `ledger.check.pub_max` | 9 | 8 | 1 to 50 | rows | Owner | No | proposed |
| `ledger.check.rank_max` | 9 | 10 | 1 to 100 | pages | Owner | No | proposed |
| `ledger.check.rank_age_days` | 9 | 14 | 7 to 14 | days | Owner | No | approved (ADR-0090) |
| `ledger.check.index_days` | 9 | 28 | 28 to 42 | days | Owner | No | approved (ADR-0090) |
| `ledger.check.index_max` | 9 | 10 | 1 to 100 | rows | Owner | No | proposed |
| `ledger.group.demote_min` | 9 | 5 | 3 to 5 | articles | Owner | No | approved (ADR-0090) |
| `ledger.group.demote_ratio` | 9 | 0.20 | 0.20 to 0.40 | ratio | Owner | No | approved (ADR-0090) |
| `ledger.group.demote_age_weeks` | 9 | 6 | 6 to 12 | weeks | Owner | No | approved (ADR-0090) |
| `ledger.tier.t1_pos` | 9 | 8 | 2 to 20 | search position | Owner | No | proposed |
| `ledger.tier.t2_pos` | 9 | 31 | 21 to 100 | search position | Owner | No | proposed |
| `ledger.tier.t4_pos` | 9 | 1 | 1 to 3 | search position | Owner | No | proposed |
| `ledger.throttle.ratio` | 9 | 0.30 | 0.15 to 0.30 | ratio | Owner | No | approved (ADR-0090) |
| `ledger.throttle.window_days` | 9 | 60 | 30 to 60 | days | Owner | No | approved (ADR-0090) |
| `ledger.throttle.max_articles` | 9 | 2 | 1 to 2 | articles | Owner | No | approved (ADR-0090) |
| `ledger.publish.not_found_days` | 9 | 42 | 28 to 42 | days | Owner | No | approved (ADR-0090) |
| `ledger.publish.min_age_days` | 9 | 3 | 1 to 14 | days | Owner | No | proposed |
| `ledger.publish.max_searches` | 9 | 8 | 1 to 50 | searches | Owner | No | proposed |
| `ledger.read.days` | 9 | 120 | 30 to 365 | days | Owner | No | proposed |
| `ledger.dup.max_tries` | 9 | 3 | 1 to 3 | tries | Owner | No | approved (ADR-0090) |
| `ledger.link.equity_budget_per_source_per_week` | 9 | 10 | 1 to 50 | links per source per week | Owner | No | proposed |
| `ledger.link.strong_source_threshold` | 9 | 100 | 10 to 1000 | inbound links | Owner | No | proposed |
| `ledger.link.equity_warn_ratio` | 9 | 0.80 | 0.50 to 0.95 | ratio | Owner | No | proposed |
| `orphan.rescue_min_inlinks` | 9 | 3 | 2 to 10 | inbound links | Owner | No | proposed |
| `orphan.rescue_window_days` | 9 | 7 | 1 to 30 | days | Owner | No | proposed |
| `freshness.recrawl_sla_hours` | 5 | 168 | 24 to 720 | hours | Owner | No | proposed |
| `freshness.rescore_sla_hours` | 7 | 24 | 1 to 168 | hours | Owner | No | proposed |
| `linkhealth.detect_sla_hours` | 7 | 24 | 1 to 168 | hours | Owner | No | proposed |
| `linkhealth.fix_sla_hours` | 7 | 168 | 24 to 720 | hours | Owner | No | proposed |
| `linkhealth.check_cadence_hours` | 7 | 24 | 1 to 168 | hours | Owner | No | proposed |
| `addon.poll.interval_minutes` | 10 | 5 | 1 to 60 | minutes | Owner | No | proposed |
| `addon.request.max_body_kib` | 10 | 1024 | 64 to 8192 | KiB | Owner | No | proposed |
| `addon.request.max_per_minute` | 10 | 60 | 10 to 600 | requests per minute per endpoint | Owner | No | proposed |
| `addon.request.timestamp_window_minutes` | 10 | 5 | 1 to 15 | minutes | Owner | No | proposed |
| `addon.reject.note_max_chars` | 10 | 200 | 50 to 1000 | characters | Owner | No | proposed |
| `addon.health.green_max_intervals` | 10 | 2 | 1 to 5 | poll intervals | Owner | No | proposed |
| `addon.health.amber_max_intervals` | 10 | 6 | 2 to 20 | poll intervals | Owner | No | proposed |
| `addon.health.error_window_minutes` | 10 | 60 | 15 to 1440 | minutes | Owner | No | proposed |
| `addon.health.cron_stale_minutes` | 10 | 60 | 15 to 1440 | minutes | Owner | No | proposed |
| `mcp.approval.inbox_expiry_hours` | 11 | 72 | 24 to 168 | hours | Owner | No | approved (ADR-0094; replaces `mcp.approval.expiry_minutes`) |
| `mcp.response.max_bytes` | 11 | 65536 | 16384 to 262144 | bytes | Owner | No | approved (ADR-0097, Gap 258) |
| `policy.smt.timeout_ms` | 11 | 2000 | 500 to 30000 | milliseconds | Owner | No | proposed |
| `policy.preference.min_decisions` | 11 | 20 | 5 to 500 | decisions | Owner | No | proposed |
| `policy.prv.min_step_score` | 11 | 0.40 | 0.10 to 0.90 | score | Owner | No | proposed |
| `policy.smt_invariants` | 11 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `policy.owner_preference_model` | 11 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `policy.process_reward_verifier` | 11 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `security.recovery_codes.count` | 13 | 10 | 8 to 20 | codes | Owner (ADR) | No | proposed |
| `security.recovery_codes.length` | 13 | 20 | 16 to 64 | characters | Owner (ADR) | No | proposed |
| `security.recovery_codes.warn_below` | 13 | 3 | 1 to 5 | codes | Owner | No | proposed |
| `supply_chain.min_package_age_days` | 13 | 7 | 3 to 30 | days | Owner | No | approved (ADR-0096) |
| `reliability.degradation.thresholds_pct` | 14 | `[75, 82, 88, 93]` | four ascending integers in 50 to 98 | percent | Owner | No | approved |
| `postgres.statement_timeout_ms` | 14 | 30000 | 5000 to 120000 | milliseconds | Owner | No | approved (ADR-0096) |
| `postgres.lock_timeout_ms` | 14 | 5000 | 1000 to 30000 | milliseconds | Owner | No | approved (ADR-0096) |
| `postgres.idle_in_transaction_timeout_ms` | 14 | 60000 | 10000 to 300000 | milliseconds | Owner | No | approved (ADR-0096) |
| `host.cpu.temp_warn_c` | 14 | 85 | 70 to 95 | C | Owner | No | approved (ADR-0096) |
| `logs.retention_days` | 14 | 14 | 7 to 90 | days | Owner | No | approved |
| `traces.sampling_rate_pct` | 14 | 10 | 1 to 100 | percent | Operator | No | approved |
| `checkpoint.retention_days` | 14 | 30 | 7 to 90 | days | Owner | No | approved (kept together with `checkpoint.retention_min_runs`, see the rules below the table) |
| `checkpoint.retention_min_runs` | 14 | 3 | 1 to 20 | successful runs per job | Owner | No | proposed |
| `checkpoint.hysteresis_minutes` | 14 | 10 | 10 (fixed) | minutes | Owner (ADR) | Yes | stated (part 14 gives one fixed value) |
| `aegis.lessons_cache.ttl_minutes` | 14 | 15 | 1 to 60 | minutes | Operator | No | approved |
| `gates.mutation.min_score` | 15 | 90 | 80 to 100 | percent | Owner (ADR) | No | approved (ADR-0098; all other tests and coverage remain 100 percent) |
| `openevolve.standard.iterations` | 24 | 10 | 3 to 50 (deprecated, ADR-0112) | iterations | Owner | No | approved (ADR-0111) |
| `openevolve.standard.min_candidates` | 24 | 2 | 2 to 5 (deprecated, ADR-0112) | candidates | Owner | No | approved (ADR-0111) |
| `openevolve.ultra.iterations` | 24 | 100 | 10 to 1000 | iterations | Owner | No | approved (ADR-0111) |
| `openevolve.ultra.islands` | 24 | 2 | 1 to 8 | islands | Owner | No | approved (ADR-0111) |
| `openevolve.seed` | 24 | 42 | 0 to 2147483647 | seed | Operator | No | approved (ADR-0111) |
| `openevolve.model.endpoint` | 24 | `local` | `local` or an allowlisted endpoint identifier | endpoint identifier | Owner (ADR) | No | approved (ADR-0111) |
| `openevolve.timeout_minutes` | 24 | 30 | 5 to 240 | minutes | Owner | No | approved (ADR-0111) |
| `gates.block.target_seconds` | 15 | 900 | 180 to 1200 | seconds | Owner | No | approved (ADR-0107) |
| `gates.block.hard_cap_seconds` | 15 | 1800 | 300 to 2400 | seconds | Owner (ADR) | No | approved (ADR-0107; strictly > gates.block.target_seconds) |
| `process.ownership_expiry_days` | 17 | 7 | 1 to 30 | days | Owner | No | proposed |
| `process.min_subagents_per_task` | 17 | 2 | 2 to 10 | subagents | Owner (ADR) | No | approved (ADR-0109) |
| `process.max_concurrent_subagents` | 17 | 2 | 1 to 2 | subagents | Owner (ADR) | No | approved (ADR-0109) |
| `process.subagent_watchdog_seconds` | 17 | 300 | 60 to 300 | seconds | Owner (ADR) | No | approved (ADR-0105) |
| `process.reviews_watchdog_seconds` | 17 | 300 | 60 to 300 | seconds | Owner (ADR) | No | approved (ADR-0105) |
| `knowledge.temporal.decay_half_life_days` | 21 | 90 | 14 to 365 | days | Owner | No | proposed |
| `search_model.mcts.max_rollouts` | 21 | 500 | 50 to 5000 | rollouts | Owner | No | proposed |
| `search_model.synthetic.retire_after_real_days` | 21 | 90 | 30 to 365 | days | Owner | No | proposed |
| `search_model.link_adaptation.enabled` | 21 | true | true or false | boolean | Owner | No | approved (ADR-0105; boolean setting, preserving the 21-flag catalog) |
| `search_model.link_adaptation.min_multiplier` | 21 | 0.50 | 0.25 to 0.90 | multiplier | Owner | No | approved (ADR-0105) |
| `search_model.link_adaptation.max_multiplier` | 21 | 1.50 | 1.10 to 2.00 | multiplier | Owner | No | approved (ADR-0105) |
| `search_model.link_adaptation.max_step_delta` | 21 | 0.15 | 0.05 to 0.30 | multiplier delta per cycle | Owner | No | approved (ADR-0105) |
| `search_model.world_model_mcts` | 21 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `search_model.synthetic_cold_start` | 21 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `retry.max_attempts` | 22 | 5 | 1 to 10 | attempts | Owner | No | proposed |
| `retry.delays_seconds` | 22 | `[5, 15, 45, 120]` | ascending integers, each 1 to 3600 | seconds | Owner | No | proposed |
| `retry.jitter_pct` | 22 | 20 | 0 to 50 | percent | Owner | No | proposed |
| `scheduler.share.live_sync_pct` | 22 | 35 | 5 to 70 | percent of worker time | Owner | No | proposed |
| `scheduler.share.interactive_pct` | 22 | 25 | 5 to 70 | percent of worker time | Owner | No | proposed |
| `scheduler.share.backfill_pct` | 22 | 15 | 5 to 70 | percent of worker time | Owner | No | proposed |
| `scheduler.share.training_pct` | 22 | 15 | 5 to 70 | percent of worker time | Owner | No | proposed |
| `scheduler.share.maintenance_pct` | 22 | 10 | 5 to 70 | percent of worker time | Owner | No | proposed |
| `weekend.window_start` | 23 | Saturday 22:00 | Saturday 18:00 to Saturday 22:00 | local wall time | Owner | No | proposed |
| `weekend.window_end` | 23 | Sunday 23:59 | Saturday 22:00 to Monday 04:00 | local wall time | Owner | No | approved |
| `aegis.episodic.retention_days` | 23 | 365 | 30 to 730 | days | Owner | No | approved |
| `aegis.healing.audit_retention_days` | 23 | 365 | 90 to 730 | days | Owner | No | approved |
| `aegis.episodic_memory` | 23 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `aegis.self_healing_loop` | 23 | off | on or off | flag | Owner | No | stated (feature flag, ADR-0028) |
| `events.completed_retention_days` | 25 | 30 | 7 to 90 | days | Owner | No | approved |
| `events.resubmit_after_seconds` | 25 | 60 | 15 to 600 | seconds | Operator | No | approved |
| `lifecycle.shutdown_timeout_seconds` | 25 | 30 | 10 to 120 | seconds | Owner | Yes | approved |
| `idempotency.record_retention_days` | 26 | 30 | 7 to 90 | days | Owner | No | approved |
| `lease.claim_batch` | 26 | 1 | 1 to 10 | rows | Operator | No | approved |
| `lease.duration_seconds` | 26 | 60 | 30 to 300 | seconds | Operator | No | approved |
| `lease.heartbeat_seconds` | 26 | 20 | 5 to 100 | seconds | Operator | No | approved |
| `pagination.default_size` | 26 | 100 | 10 to 250 | rows | Operator | No | approved |
| `pagination.max_size` | 26 | 1000 | 100 to 5000 | rows | Owner | No | approved |
| `temporal.continue_as_new_batch` | 26 | 500 | 100 to 2000 | items | Owner | No | approved (ADR-0096) |
| `integration.http.connect_timeout_ms` | 28 | 3000 | 500 to 15000 | milliseconds | Operator | No | proposed |
| `integration.http.read_timeout_ms` | 28 | 15000 | 1000 to 60000 | milliseconds | Operator | No | proposed |
| `integration.model.read_timeout_ms` | 28 | 30000 | 5000 to 60000 | milliseconds | Owner | No | proposed |
| `integration.opa.timeout_ms` | 28 | 1000 | 200 to 5000 | milliseconds | Owner | No | proposed |
| `integration.crawl.page_timeout_ms` | 28 | 20000 | 5000 to 60000 | milliseconds | Operator | No | proposed |
| `integration.cb.sliding_window_size` | 28 | 20 | 5 to 100 | calls | Operator | No | proposed |
| `integration.cb.failure_rate_pct` | 28 | 50 | 10 to 90 | percent | Operator | No | proposed |
| `integration.cb.wait_open_seconds` | 28 | 60 | 10 to 600 | seconds | Operator | No | proposed |
| `integration.cb.half_open_calls` | 28 | 3 | 1 to 20 | calls | Operator | No | proposed |
| `resources.cap_gb` | 34 | 13.0 | 8.0 to 64.0 | GB | Owner (ADR) | Yes | approved |
| `resources.proof_headroom_gb` | 34 | 0.25 | 0.25 to 2.0 | GB | Owner (ADR) | Yes | approved |
| `resources.day_job_ceiling_gb` | 34 | 1.5 | 0.5 to 4.0 | GB | Owner (ADR) | Yes | approved |
| `resources.heavy_job_ceiling_gb` | 34 | 3.0 | 1.5 to 8.0 | GB | Owner (ADR) | Yes | approved |
| `resources.test_stage_ceiling_gb` | 34 | 2.4 | 1.0 to 6.0 | GB | Owner (ADR) | Yes | approved |
| `scheduler.admission_headroom_pct` | 34 | 10 | 5 to 25 | percent | Owner | No | approved (bounded further by the admission invariant below) |
| `resources.agent_active_pause_extra_jobs` | 34 | true | true or false | boolean | Owner | No | approved (ADR-0096) |

Meaning rules for rows that need more than a range:

* **Checkpoint retention.** A checkpoint is kept while it is younger than
  `checkpoint.retention_days` or while it belongs to the latest
  `checkpoint.retention_min_runs` successful runs of its job, whichever keeps
  more (part 14).
* **Hysteresis.** `checkpoint.hysteresis_minutes` is one fixed value. It is the
  wait before automatic resumption and before a degradation step back down
  (part 14, ADR-0044, ADR-0055). Changing it needs an ADR.
* **Weekend window.** `weekend.window_start` and `weekend.window_end` are
  wall times in the site time zone (part 23).
* **Quiet hours.** The two quiet-hour settings are site-time-zone wall times,
  and a window may cross midnight (part 4).
* **Feature flags.** Every OpenFeature flag stays default `off` (`REQ-27-008`)
  while its backing slice is under construction during `B1`–`B4` development
  and follows the `INTRODUCE -> VERIFY -> GRADUATE_AND_REMOVE` lifecycle of
  part 32 (never shipping default `on`). Under ADR-0091 Release 1 consolidation,
  the 18 build-rollout flags graduate (turning the capability always-on under
  its permanent M1.10 kill switch where listed, and deleting the flag check and
  registry row) at their owning build stage exit gate before Release 1 launch.
  The three evaluation-gated optimization flags (`knowledge.rotate_embeddings`,
  `knowledge.complex_embeddings`, and `retrieval.sparse_asymmetric`) remain
  subject to the technique 14 gain rule (`ADR-0045`, `ADR-0052`,
  `retrieval.late_interaction.min_gain`, evaluated once Stage B3 ranking labels
  exist; keeping `retrieval.sparse.batch_mode` default `doc-only`), graduating
  only when offline evaluation satisfies the gain rule (or removing at
  `Release 1 + 1 release`). The table below registers the owner module, purpose,
  M1.10 kill-switch handoff, and mandatory removal milestone for all 21
  OpenFeature flags. Method flags `methods.<family>.<number>` follow part 7 and
  are not listed here.
* **Retry delays.** `retry.delays_seconds` has one delay for each retry, so its
  length is `retry.max_attempts` minus one.

### Feature flag registry metadata (ADR-0028, part 32)

| Flag | Owner module / service | Purpose | M1.10 kill switch required? | Removal milestone (`removal_date` set at build stage start; ADR-0091 Release 1 consolidation) |
|---|---|---|---|---|
| `knowledge.rotate_embeddings` | `knowledge` | Roll out RotatE KG embeddings (ADR-0045) | Yes | Gain-rule gated (Stage B5 / Release 1 + 1 release, ADR-0045) |
| `knowledge.complex_embeddings` | `knowledge` | Roll out ComplEx KG embeddings (ADR-0045) | Yes | Gain-rule gated (Stage B5 / Release 1 + 1 release, ADR-0045) |
| `knowledge.temporal_graph` | `knowledge` | Roll out bitemporal AGE edges (ADR-0053) | No (schema feature) | Pre-Release 1 (Stage B2 exit, `GRADUATE_AND_REMOVE`) |
| `knowledge.graphrag` | `knowledge` | Roll out GraphRAG summaries and search (ADR-0060) | Yes | Pre-Release 1 (Stage B2 exit, `GRADUATE_AND_REMOVE`) |
| `retrieval.lora_continual_learning` | `retrieval` | Roll out LoRA adapter continual learning (ADR-0064) | Yes | Pre-Release 1 (Stage B2 exit, `GRADUATE_AND_REMOVE`) |
| `retrieval.sparse_asymmetric` | `retrieval` | Roll out asymmetric learned sparse batch mode (ADR-0052) | Yes | Gain-rule gated (Stage B5 / Release 1 + 1 release, ADR-0052) |
| `methods.synthesis_loop` | `meta` | Roll out self-improving method synthesis (ADR-0059) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `ranking.conformal_prediction` | `ranking` | Roll out split conformal prediction sets (ADR-0046) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `ranking.active_learning` | `ranking` | Roll out uncertainty/diversity labeling acquisition (ADR-0047) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `ranking.position_bias_ips` | `ranking` | Roll out IPS position-bias click weights (ADR-0048) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `ranking.pareto_autotuner` | `ranking` | Roll out multi-objective Pareto autotuner (ADR-0051) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `ranking.interleaving_eval` | `ranking` | Roll out blind team-draft interleaving (ADR-0057) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `ranking.rlaif_judge` | `ranking` | Roll out local RLAIF judge harness (ADR-0062) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `ranking.reasoning_cascade` | `ranking` | Roll out budgeted reasoning cascade (ADR-0061) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `policy.smt_invariants` | `policy` | Roll out Z3 SMT plan verification (ADR-0054) | No (safety gate) | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `policy.owner_preference_model` | `policy` | Roll out per-site preference proposals (ADR-0056) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `policy.process_reward_verifier` | `policy` | Roll out plan process reward verifier (ADR-0063) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `search_model.world_model_mcts` | `searchmodel` | Roll out world model and MCTS planning (ADR-0058) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `search_model.synthetic_cold_start` | `searchmodel` | Roll out calibrated synthetic cold-start data (ADR-0065) | Yes | Pre-Release 1 (Stage B3 exit, `GRADUATE_AND_REMOVE`) |
| `aegis.episodic_memory` | `aegis` | Roll out agentic episodic memory (ADR-0066) | Yes | Pre-Release 1 (Stage B4 exit, `GRADUATE_AND_REMOVE`) |
| `aegis.self_healing_loop` | `operations` | Roll out autonomous Temporal self-healing playbooks (ADR-0068, ADR-0087, ADR-0094) | Yes | Pre-Release 1 (Stage B4 exit, `GRADUATE_AND_REMOVE`) |

Cross-field invariants validated at startup:

* `lease.heartbeat_seconds` must be strictly less than `lease.duration_seconds`
  divided by 2.
* `pagination.default_size` must be less than or equal to
  `pagination.max_size`.
* For `resources.*`, the arithmetic proof of part 34 (`L + J + H <= C`) must
  hold for every profile state.
* The admission ceiling (`resources.cap_gb` minus `scheduler.admission_headroom_pct`
  of it) must be at least the always-on total of the day state in part 34
  (REQ-34-003, REQ-34-015). The range of `scheduler.admission_headroom_pct`
  alone cannot guarantee this, because the bound moves with the cap.
* `storage.free_hard_pct` must be less than `storage.free_stop_pct`, and
  `storage.free_stop_pct` must be less than `storage.free_warn_pct`.
* `scheduler.quiet_hours_start` must differ from `scheduler.quiet_hours_end`.
* `weekend.window_end` must be later than `weekend.window_start`.
* `chunking.min_tokens` must be less than `chunking.day_max_tokens`,
  `chunking.day_max_tokens` must be less than or equal to
  `chunking.max_tokens`, and `chunking.min_tokens` must be less than
  `chunking.target_tokens`, which must be less than or equal to
  `chunking.max_tokens` (ADR-0092).
* `addon.health.green_max_intervals` must be less than
  `addon.health.amber_max_intervals`.
* `ledger.link.total_min` must be less than or equal to `ledger.link.total_max`.
* The five `scheduler.share.*` settings must sum to 100.
* `retry.delays_seconds` must be ascending and have `retry.max_attempts` minus
  one entries.
* `reliability.degradation.thresholds_pct` must be strictly ascending.
* `opensearch.watermark.low_pct` must be strictly less than
  `opensearch.watermark.high_pct`, which must be strictly less than
  `opensearch.watermark.flood_stage_pct` (ADR-0096).
* `codebuild.cost.soft_warn_eur` must be strictly less than
  `codebuild.cost.hard_cutoff_eur`, which must be strictly less than
  `codebuild.cost.monthly_cap_eur` (ADR-0107).
* `codebuild.stall_kill_minutes` must be strictly less than
  `codebuild.kill_timeout_minutes` (ADR-0107).
* `gates.block.target_seconds` must be strictly less than
  `gates.block.hard_cap_seconds` (ADR-0105, ADR-0107), and
  `gates.block.hard_cap_seconds` must be strictly less than
  `codebuild.kill_timeout_minutes` multiplied by `60` (ADR-0107).
* `search_model.link_adaptation.min_multiplier` must be strictly less than
  `1.00`, which must be strictly less than
  `search_model.link_adaptation.max_multiplier` (ADR-0105).

## Single source of truth owner table

| Constraint or domain | Owning part | Citing parts |
|---|---|---|
| Memory limits, ceilings, headroom, and profile proof | 34 | 3, 4, 14, 15, 22, 23, 27, 29, 30, 31, 33 |
| Base package, module map, allowed dependencies, and event outbox rules | 25 | 3, 26, 27, 32, 33 |
| Idempotency path matrix, queue scope, locking forms, state machines, and pagination | 26 | 3, 22, 25, 27, 28, 31 |
| Configuration registry, ranges, and R14 specification | 27 | 3, 4, 14, 15, 17, 22, 23, 25, 26, 34 |
| Unified error reporting pipeline, integration failure modes, timeout/circuit-breaker defaults, and pathological edge cases | 28 | 3, 11, 14, 22, 26, 27, 30, 31 |
| Test pyramid, BDD scenarios, mutation/fuzz targets, and weekend stage mapping | 29 | 15, 23, 24, 32, 33 |
| Log fields, metric names, trace spans, probes, JFR, and alert thresholds | 30 | 14, 23, 28, 31 |
| Operational runbooks and Compose host move procedure | 31 | 4, 14, 22, 28, 30 |
| Evolution policy: migrations, index aliases, model registry, upcasters, API versions, flags, golden suite | 32 | 3, 8, 16, 22, 25, 29 |
| Build stage order, stack version table, walking skeleton, and maintenance calendar | 33 | 3, 4, 15, 16, 23, 25, 34 |
| Quality gate tiers, anti-cheating rules, block time budgets (`gates.block.*`), and mutation score bar | 15 | 4, 16, 17, 23, 24, 27, 29, 33 |
| Readiness rules R1 to R14, Aegis lifecycle, and weekend run window | 23 | 15, 17, 27, 29, 34 |
| Readiness rule R13 and the foresight evidence record, and the OpenEvolve workflow settings (`openevolve.*`) | 24 | 15, 17, 23, 29 |
| Trunk rules, mandatory reviews, subagent floor, concurrency cap, and watchdogs (`process.*`) plus documentation standard and ownership expiry | 17 | 15, 20, 23, 27, 29, 33 |
| Ledger planning rules and thresholds (`ledger.*`) and the Search Console lag window | 9 | 5, 7, 8, 11, 27 |
| Retry classes, retry budget, derivation key, fencing token, and scheduler class shares | 22 | 3, 14, 25, 26, 28 |
| Degradation ladder thresholds, checkpoint retention and hysteresis, `logs.retention_days`, `traces.sampling_rate_pct`, PostgreSQL session timeouts, host CPU thermal threshold, and Aegis lessons cache | 14 | 3, 4, 15, 22, 23, 30, 31, 34 |
| Metrics retention, `logs.retention_size_gb`, trace retention (`traces.retention_*`), WAL spool cap, OpenSearch watermarks, Kafka retention, Docker log rotation, storage free-space/inode levels, quiet hours, and AWS CodeBuild shard/kill-switch/retention/spend limits (`codebuild.*`) | 4 | 14, 15, 23, 29, 30, 31, 33, 34 |
| Holdout share | 1 | 7, 8 |
| Chunk size settings | 2 | 5, 6 |
| Worker clock skew and Temporal closed-workflow retention | 3 | 4, 22, 25 |
| GA4 lag window, page text and raw record retention, crawl concurrency, Wikidata multi-thread filter, and parallel run | 5 | 8, 21 |
| Retrieval, knowledge graph, and learned-model settings | 6 | 8, 21 |
| Method synthesis retention | 7 | 3, 8 |
| Ranking, evaluation, evidence, and click-model settings | 8 | 4, 6, 7, 10, 21 |
| XenForo add-on limits and health thresholds | 10 | 4, 5, 8 |
| MCP Async Approval Inbox expiry and policy verification settings | 11 | 4, 5, 8, 12, 23, 28, 29 |
| Recovery code settings and supply chain package cool-off age | 13 | 11, 14, 22, 33 |
| Temporal knowledge graph decay, world model rollouts, synthetic data settings, and search-status link adaptation bounds (`search_model.link_adaptation.*`) | 21 | 6, 8, 23, 29 |

## Readiness rule R14 specification

Readiness rule R14 is a whole-tree rule implemented in
`tools/hooks/readiness/rules-r14.sh` (`tools/hooks/check-readiness.sh --all`,
ADR-0086) and documented in part 23's rule table (`REQ-23-090`). R14 enforces
two automated checks across `docs/spec/*.md`, `docs/traceability/*.md`, and
`docs/methods/*.md` (respecting `uses <setting> (owned by ...)` references in
`docs/methods/`, ADR-0097 / Gap 234):

1. **No restated value.** If a file other than the owning part or its
   traceability file (and other than
   the Configuration registry table in part 27) writes a backticked setting name
   from the registry followed within the same sentence or table cell by a
   numeric literal with a unit or an explicit default value, R14 fails with
   `readiness: R14 <file>:<line> <setting> value restated outside owner part <N>`.
2. **No unowned setting.** If any spec file introduces a backticked setting
   name matching `^[a-z][a-z0-9_]*\.[a-z][a-z0-9_.]*$` next to the word
   `default` (using the same token grammar as R12) and that setting does not
   appear in the Configuration registry table of part 27, R14 fails with
   `readiness: R14 <file>:<line> <setting> is not registered in part 27`.

Exemptions for R14:

* Code blocks, example JSON/YAML payloads, and test case inputs that pass a
  deliberately out-of-range test value.
* The Configuration registry table in part 27 itself (which indexes defaults
  owned by each part).
* Historical ADRs under `docs/adr/` (ADR-0074 item 5).
* `docs/traceability/OWNER-DECISIONS.md`, the history file of ADR-0041, which
  records the owner's confirmed defaults as decided and is not changed later.
* A backticked token that names no setting: a product or library name such as
  `llama.cpp`, and a naming pattern such as `module.feature`.

## Test cases

1. Load a valid configuration with all defaults from the registry, expect
   startup validation to pass (REQ-27-001, REQ-27-002).
2. Set `lease.claim_batch` to `0` (below range `1 to 10`), expect startup to
   fail with a typed configuration error naming `lease.claim_batch` (REQ-27-002).
3. Set `lease.heartbeat_seconds` to `35` while `lease.duration_seconds` is
   `60`, expect startup to fail the cross-field invariant (REQ-27-003).
4. Set `pagination.default_size` to `1500` while `pagination.max_size` is
   `1000`, expect startup to fail the cross-field invariant (REQ-27-003).
5. Change a `Restart: No` setting (`events.resubmit_after_seconds`) within its
   allowed range through the `settings` module, expect the new value to apply
   without restart and an audit event to be recorded (REQ-27-004).
6. Attempt to change a `Restart: Yes` setting (`lifecycle.shutdown_timeout_seconds`)
   at runtime, expect the `settings` module to reject live application and
   mark a restart required (REQ-27-004).
7. Attempt to change an `Owner (ADR)` setting (`resources.cap_gb`) from an
   operator MCP tool, expect rejection with an authorization error (REQ-27-004).
8. Run the R14 checker against a fixture where part 14 writes
   `` `events.completed_retention_days` (default 30 days) ``, expect R14 to
   fail naming part 25 as owner (REQ-27-006).
9. Run the R14 checker against a fixture where part 28 introduces
   `` `sync.new_unregistered_flag` (default 5) `` without adding it to part 27,
   expect R14 to fail as unowned (REQ-27-006).
10. Run the R14 checker against a fixture where part 14 cites
    `` `events.completed_retention_days` (part 25) `` with no restated value,
    expect R14 to pass (REQ-27-005, REQ-27-006).
11. Set `scheduler.admission_headroom_pct` to the top of its range while
    `resources.cap_gb` has its default, expect startup to fail the admission
    ceiling invariant and the error to cite part 34 (REQ-27-003).
12. Set `weekend.window_start` to the latest value its range allows and
    `weekend.window_end` to the earliest value its range allows, expect startup
    to fail because the end is not later than the start (REQ-27-003).
13. Set `checkpoint.hysteresis_minutes` to any value other than its fixed
    value, expect startup to fail with a typed configuration error
    (REQ-27-002, REQ-27-009).
14. Compare every registry default with the value that its owner part or
    accepted ADR states, expect them to be equal for every row, and expect
    every row to have a Range status of `approved`, `stated` or `proposed`
    (REQ-27-007).
15. Load the registry, expect every row with the unit `flag` (all 21 flags) to
    have the default `off`, the range `on or off`, and a 1:1 matching row in
    the Feature flag registry metadata table naming its owner, purpose, M1.10
    kill-switch requirement, and removal milestone (REQ-27-008).
16. Give one job four successful checkpoints that are all older than
    `checkpoint.retention_days`, expect the latest `checkpoint.retention_min_runs`
    of them to be kept and the rest to be eligible for deletion
    (REQ-27-009).
17. Load and validate the 18 ADR-0105/ADR-0107/ADR-0108/ADR-0109 settings
    (`codebuild.*` (8), `gates.block.*` (2), `process.*` (4:
    `process.min_subagents_per_task`, `process.max_concurrent_subagents`,
    `process.subagent_watchdog_seconds`, `process.reviews_watchdog_seconds`),
    and `search_model.link_adaptation.*` (4)) together with their cross-field
    ordering invariants
    (`codebuild.cost.soft_warn_eur < codebuild.cost.hard_cutoff_eur <
    codebuild.cost.monthly_cap_eur`, `codebuild.stall_kill_minutes <
    codebuild.kill_timeout_minutes`, `gates.block.target_seconds <
    gates.block.hard_cap_seconds < codebuild.kill_timeout_minutes * 60`, and
    `search_model.link_adaptation.min_multiplier < 1.00 <
    search_model.link_adaptation.max_multiplier`), rejecting out-of-range values
    such as `process.min_subagents_per_task` set to `1` or `11` and
    `process.max_concurrent_subagents` set to `0` or `3`, while verifying the
    OpenFeature flag catalog remains unchanged at 21 flags (REQ-27-010).

## Edge cases

* A setting is removed or renamed: the old row is marked deprecated for one
  release (ADR-0077) before removal, and startup logs a warning if the old key
  is still present in the environment file.
* Two parts claim ownership of the same setting: R14 and the documentation
  review reject the commit until one owner is chosen.
* A `reliability.degradation.thresholds_pct` value is supplied out of ascending
  order (for example `[82, 75, 88, 93]`): startup validation fails with a typed
  configuration error.
* An environment variable overrides a database setting: precedence is
  environment file for `Restart: Yes` settings and database `settings` table
  for `Restart: No` settings; a conflict logs a warning at startup.
* An owner ADR confirms or changes a `proposed` range: the row's Range status
  changes to `stated` in the same change, and no setting value changes.
* `scheduler.quiet_hours_start` is later than `scheduler.quiet_hours_end`: the
  window crosses midnight and is valid, and equal values fail startup.
* A job has fewer successful checkpoints than `checkpoint.retention_min_runs`:
  all of them are kept.
* A feature flag passes its removal date (part 32): its row is removed from the
  registry in the same change that removes the flag check.

## Module contract

Owned by the `settings` module (`org.meanders.settings`). The `settings` module
exposes typed configuration records in `org.meanders.settings.api` and enforces
all range and cross-field invariants on startup and on dynamic update.

## Open questions

None. Every default in the registry equals the value that its owner part or
accepted ADR states (ADR-0074 through ADR-0080, ADR-0090, ADR-0092–ADR-0094,
and ADR-0096). A range marked `proposed` in
the Range status column is a limit that this registry sets until an owner ADR
changes it, so it is not an open question of this part.
