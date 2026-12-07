# Ranking, learning and evaluation

Status: Approved by the owner on 2026-12-06 (ADR-0091, ADR-0096, ADR-0105)
Part: 8 of the Meanders specification
Related: [part 7](07-methods-framework.md), [part 21](21-search-model.md),
[part 22](22-operations-and-reliability.md),
[ADR-0002](../adr/0002-release-gates-six-and-seven.md),
[ADR-0003](../adr/0003-interim-ranking-gate-and-agent-labeling.md),
[ADR-0017](../adr/0017-method-catalog-approval-and-balance.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[ADR-0021](../adr/0021-library-licences-and-versions.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[handoff brief](../handoff-brief.md)

## Context

Internal link suggestions are ranked by a pipeline that learns from the owner's
decisions and from outcomes in Search Console and GA4. The brief fixes the
pipeline, the autotuner and the evaluation gates, and leaves open the labeled
set, the shadow mode and the audit workflow. This part specifies them. It
covers gaps 3, 4, 14, 57 to 65 and the evaluation side of 41.

## Goals and non-goals

### Goals

1. A ranking pipeline with clear stages, where each stage is bounded and
   explained.
2. An autotuner that works fully automatically (ADR-0020), inside hard bounds
   and with automatic rollback.
3. A labeled set that exists from the start, built by agents with safeguards,
   and a way to judge new models against the champion.
4. A model registry, feature store, experiment tracking, drift detection and
   interleaving, all in PostgreSQL and the existing stack.
5. Every recommendation explainable, and every result reproducible.

### Non-goals

* Neural fine-tuning and two-tower training. They wait for a GPU worker.
* Serving live traffic. Meanders ranks suggestions for one owner, so there is no
  traffic canary. Shadow mode takes its place.

## Design

### Ranking pipeline

1. **Candidate generation.** Dense and keyword retrieval, knowledge-graph
   entity overlap, link-graph neighbors and co-visitation (part 6, L1 to L4).
2. **Rescoring (L12).** The `0.6B` reranker scores the top candidates.
3. **Final ranking.** LambdaMART through XGBoost4J ranks candidates using the
   features below. XGBoost runs in the worker process (part 3).
4. **Business rules.** Diversity (maximal marginal relevance, L14), link limits
   and pacing (L11), cooldowns, cannibalization safety (L15), placement safety
   (L10) and the content policy. They run after final ranking, as in the brief
   and part 7. A rule veto removes a candidate and never changes a score.
5. **Explanation.** L20 builds the "why this?" text (gap 57).

The pipeline is a pure function of its inputs, the model version and the
settings version, so a result can be reproduced (gap 58).

### Features and the feature store (gap 61)

* **Two-level aggregation & `L13` training losses (Gap 244 / ADR-0097):** Each
  weighted method family outputs a `[0, 1]` intra-family weighted score (part
  7); `L13` LambdaMART (`XGBoost4J`, running in `worker`) ranks candidates over
  both per-family scores and orthogonalized `M19.3`/`M19.10` components, while
  outer linear blending (cold-start fallback before `L13` has enough owner
  labels) enforces `M1.1` / `M19.6` correlation-cluster share caps (Gap 261).
  `L13.7` and `L13.8` are training loss objectives rather than runtime scorers,
  and `L13.5`/`L13.9` use CPU GBDT/linear surrogates in Release 1 while neural
  network training waits for a future GPU worker (Gap 237).
* **One definition, two uses.** A feature is defined once, in a Java class that
  computes it from stored inputs. Training reads the stored values at the
  decision time, and serving computes the same class on current inputs. A test
  runs both paths on a sample and fails on any difference. This gives training
  and serving parity.
* **Storage.** Feature values are stored by entity and time in the `ranking`
  schema, with the feature version. Snapshots for training are written as
  Parquet (ADR-0025).
* **Leakage guard.** Training rows use only data known at decision time. A
  feature that reads outcome data is marked, and only the tuner and evaluation
  use it.

### Learning on the CPU

* LambdaMART retraining on decisions and outcomes, weekly and when enough new
  labels arrive. The label threshold is `ranking.retrain.min_new_labels`,
  default 200 (confirmed by the owner in ADR-0041).
* Small models over fixed embeddings, through Tribuo where it fits.
* Unbiased learning to rank with position-bias correction (L18). The position
  where a suggestion was shown is recorded for every suggestion.
* Exploration through contextual bandits (L19) and active learning for labels.
* Continual learning with drift checks (below).
* Neural work waits for a GPU worker.

### Labels and the labeled set (gaps 3, 65 and ADR-0003)

**Sources of labels.**

| Source | Meaning | Rank |
|---|---|---|
| Owner decisions in the add-on | Accept, reject with reason, edit | Highest. Always outrank agent labels |
| Outcome signals | Clicks on placed links, engagement, lift | Medium, used with care for noise |
| Agent labels | An agent judges whether a pair is a good link | Lowest, with safeguards below |

**Label schema** (`ranking.label`): label id, site, source post, destination
page, anchor text, label value (graded 0 to 3), label source (owner, outcome,
agent), labeler identity and model, rubric version, evidence text, timestamp,
batch id, and a flag for audited. Labels are append-only, and a correction is a
new label that supersedes the old.

**Agent labeling safeguards** (ADR-0003).

* The labeling agent is a different model from the one being graded, and the
  model identity is stored.
* Labels never train the model they grade. The registry records which labels a
  model trained on, and the evaluation excludes them.
* A random audit sample goes to the owner. The sample size is the setting `ranking.audit.sample_per_week` (default
  20 labels a week, accepted by the owner) and the dashboard shows agreement. Audit labels from the
  owner enter as owner labels.
* If agent and owner agree less than a threshold (`ranking.audit.min_agreement`, default 80 percent) over the last
  audit window, the dashboard warns, and agent labels are down-weighted in
  training until the agreement recovers.
* The rubric is versioned and stored. A new rubric version starts a new label
  family, so old and new labels are never mixed silently.

**The labeled set.** The evaluation set is built from labels with the highest
rank available per pair, stratified by topic group, so no topic dominates.
The set is frozen per evaluation version. A new version supersedes it, and
older versions stay for comparison. A held-out portion is never used for
training or tuning, and every look at it is counted (part 22 item 11).

**Gate behavior.** Until the set reaches its minimum size, a
candidate must score no worse than the champion on nDCG@10 and Precision@6, and
each metric stays above a floor from the first measured baseline (ADR-0003).
The 0.95 target for nDCG@10 applies once the set reaches its size.
The minimum size is `ranking.eval.min_set_size`, default 500 labeled pairs
(confirmed by the owner in ADR-0041). The size that applies is the larger of the
setting and the size that the power check needs to detect the tolerance at 80
percent power (M2.1), and the dashboard shows it. This interim
gate is a release gate and stays hard: the report-only cases of the autotuner
check (Statistics for "no worse" below) never soften it.

### Statistics for "no worse" (part 22 item 11)

* The tolerance for "no worse" must exceed the champion's variability against
  itself: run the current champion against itself over at least 30 seeds, and
  use the ninety-ninth percentile of the paired difference as the floor for that
  metric.
* If the set is too small to detect the tolerance with 80 percent power, the
  autotuner's no-worse check reports but does not block. Apart from the
  first-baseline case below, this is the only case where it does not block. The release gates stay hard in every case, so a
  weight set that fails one is never published (part 21). The shortfall is
  recorded. The 30-seed champion run is made on the
  first baseline before any challenger is judged, and power is computed from
  its spread. Until that run exists, the check reports only, so a first
  baseline does not depend on a floor.
* Confidence intervals come from a paired bootstrap stratified by topic group.
  Holm correction applies across the protected metrics.
* **Per-topic-cluster non-regression guard (Gap 143 / #47):** Promotion requires
  no statistically significant regression in any major topic cluster (preventing
  a large subforum from masking drops in smaller specialty subforums).
* **Conformal set-width inflation monitor (Gap 142 / #46):** Tracks average
  prediction-interval width alongside coverage (ADR-0046) and raises a warning
  alert if set width inflates past the usefulness ceiling so recalibration runs.
* **AI Overview / zero-click CTR drop detector & GA4 capture calibration
  (Gaps 126, 131 / #30, #35):** When impressions remain stable and average rank
  holds `#1–#3` while CTR drops `>= 40%`, outcomes flag `ZERO_CLICK_SERP_SHIFT`
  so M1.3 does not falsely roll back recently placed internal links; engagement
  lift adjusts by per-cluster `GA4 / GSC` capture ratios.
* **Bounded "Why Wasn't Page X Suggested?" rejection log & Minimal Repro Bundle
  (Gaps 227, 231 / #131, #135):** Records compact 30-day runner-up veto/drop
  stage counters (for example `Dropped at L11: cap reached` or `Vetoed by L15`)
  and supports one-click anonymized numerical feature-fixture export for a
  single `(source, target)` pair so agents can reproduce non-crashing ranking
  anomalies in unit tests without live text.
* **Vacation Mode freeze (Gap 195 / #99):** When owner Vacation Mode is active,
  data ingestion continues while autonomous model promotions and weekly owner
  label-audit overdue alarms pause cleanly.
* "Same quality" needs an equivalence test, where the interval sits inside the
  tolerance.
* Pareto selection among candidates uses a fixed, versioned tie-break order.
* A holdout counter in PostgreSQL counts every look.
* Promotions are limited to one a day. A safety rollback is exempt.
* The statistics libraries are Apache Commons Statistics and Numbers for
  statistical distributions and hypothesis tests and Hipparchus strictly for
  linear algebra and numerical optimization (ADR-0018, ADR-0021, ADR-0025,
  ADR-0036, Gap 237 / ADR-0097).

### Shadow mode (gap 4)

* A challenger scores the same live inputs as the champion and its results are
  logged but never shown.
* A challenger needs a minimum number of days (M4.6) and a minimum number of decisions (`ranking.shadow.min_decisions`,
  default 50, confirmed by the owner in ADR-0041) and stays inside the extra CPU limit.
* The comparison uses the statistics above on the logged scores and on
  eventual decisions where the owner acts on a champion suggestion that the
  challenger also scored.
* Promotion happens automatically after the release gates and shadow mode pass
  (M4.7, ADR-0020). M1 can reverse it, and the previous champion stays
  available.
* Candidate link-adaptation multipliers from `searchmodel`'s
  `LinkAdaptationProfile` (`ADR-0105`) enter `SHADOW` mode first alongside
  `ranking.shadow.min_decisions` and `M4.6` duration, passing forward-in-time
  holdout validation (`nDCG@10` and `Precision@6` above the `ADR-0003` floor)
  before promotion.

### Interleaving (gap 64)

M4.5 compares two whole rankers by mixing their lists and crediting the
owner's accepts. It needs far less data than a split test and runs alongside
shadow mode when the owner decisions are enough.

### Model registry (gap 60) and experiments (gap 62)

* The PostgreSQL model registry is owned by `modelhub` (part 32, ADR-0088);
  `ranking` registers every trained model version, tuned configuration, and
  feature set via `modelhub.api`: identity, type, training data snapshot,
  feature versions, settings version, seed, metrics with intervals, sealed
  state (`STAGED`, `SHADOW`, `ACTIVE`, `RETIRED`, part 26 and part 32), and
  artifact path with SHA-256 digest.
* Every model record for an embedding or reranking model also declares its
  embedding space (an identifier of the vector space and its dimension count).
  The policy of part 11 compares the old and the new value when
  `models.set_active` swaps a model, and a record without one counts as
  changing the space. The vector version of part 4 refers to the model record
  and its embedding space, and the dashboard reads both from the registry
  (part 4, read path).
* Every experiment is a row: hypothesis, groups, page assignment (M4.3, M4.4),
  start and end, window, metrics, result and the update windows excluded
  (M1.4).
* The dashboard shows each tuned version with its result, the "why this
  changed" note (M5.5) and a one-click rollback (M1.3).

### Autotuner (gap 14 and ADR-0020)

* **Offline.** A weekly TPE search over ranking weights and model settings on
  held-out data (nDCG@10 and Precision@6), from the "max search budget" preset. The TPE is
  a clean-room Java implementation of the published idea.
* **Online.** Pages, not visitors, are split into test and control groups.
  Lift comes from difference-in-differences or a clean-room Bayesian
  time-series model after 4 to 8 weeks.
* **Allocation.** Thompson sampling gives winning configurations more
  placements, with a minimum share for every option (M4.1).
* **Guardrails.** M1 sets hard bounds and a step limit. Minimum sample sizes and
  significance gate any promotion. Update windows flag data and never pause
  tuning (ADR-0020). Spiking pages are ignored (M1.5). In one window both apply: the data stays in the measurement with its update-window flag, and a page that spikes inside the window is excluded from that window by the spike filter. Automatic rollback fires
  when key measures drop (M1.3), and large changes are announced after the fact
  with a one-click rollback (M1.6).
* **Data lag.** Search Console and GA4 reporting lags are governed by the
  per-source settings `guard.fresh.gsc_lag_days` (part 9) and
  `guard.fresh.ga4_lag_days` (part 5), enforced by M1.9 (ADR-0074).
* **Noisy data.** Tuning requires a minimum number of pages per group
  (`evidence.sample.min_pages`, default 30, M2.1) and a minimum window length
  (`evidence.did.window_weeks`, default 6, limits 4 to 8, M2). Under these, the tuner records "insufficient data" and
  changes nothing.
* **Link-adaptation profile consumption (ADR-0105).** `ranking` and the `meta`
  autotuner consume `searchmodel`'s immutable `LinkAdaptationProfile`
  (`signal-weights.updated`, part 21). Candidate link-adaptation multipliers
  enter `SHADOW` mode first, pass forward-in-time holdout validation (`nDCG@10`
  and `Precision@6` with the `ADR-0003` floor) alongside
  `ranking.shadow.min_decisions` and `M4.6` duration, respect `M1.1`/`M1.2` step
  bounds (`search_model.link_adaptation.*`, part 21) and `M1`/`M5` vetoes,
  trigger `M1.3` automatic rollback if key metrics regress, and continuously
  adapt placement weights across `PRE_ANNOUNCED`, `ROLLING_OUT`, `COMPLETE`,
  and `UNCONFIRMED` update windows without pausing placement (`ADR-0020`).

### Drift detection (gap 63)

* Input drift: population stability index on key feature distributions,
  computed daily against the training window.
* Output drift: changes in the score distribution and in the accept rate by
  position.
* A drift past its limit raises an incident, triggers a retrain candidate and
  never changes the champion by itself. The candidate then runs the normal gates.

### Reproducibility and lineage (gaps 58 and 59)

A result is reproducible from the model version, the feature versions, the
settings version, the seed and the data snapshot. M5.7 stores these. Every
dashboard number links to its sources: the query, the data range, the
provisional flag and the version (part 12).

### Owner feedback as labels (gap 65)

Every accept, reject (with reason) and edit is stored with the suggestion's
context, the position shown and the model version. These become labels of the
highest rank. A reject reason code list is fixed in the add-on (part 10).

### Conformal prediction layer (ADR-0046)

* Built on technique 25 calibrated probabilities, the `ranking` module computes
  a split conformal non-conformity score `s(x, y) = 1 - p_hat(y | x)` over a
  rolling calibration window (`ranking.conformal.window_days`, default 90;
  `ranking.conformal.min_samples`, default 200) at target miscoverage
  `ranking.conformal.alpha` (default `0.05`).
* Link suggestions and duplicate verdicts carry conformal prediction sets and
  empirical coverage badges in the dashboard and MCP responses; multi-label
  ambiguous sets are never auto-applied.
* Gated by OpenFeature flag `ranking.conformal_prediction` (ADR-0028), off by
  default during development and active in Release 1 once calibration data
  reaches `min_samples` (ADR-0091).

### Active learning acquisition (ADR-0047)

* The `ranking` module selects the next unlabeled items for the owner's weekly
  labeling queue by combining calibrated uncertainty (or ADR-0046 conformal
  ambiguity) with embedding-space diversity, while reserving a random control
  slice (`ranking.active_learning.control_ratio`, default `0.20`) for unbiased
  evaluation monitoring.
* Every selected item persists its `acquisition_reason`, uncertainty score,
  diversity distance, and model version for audit.
* Gated by OpenFeature flag `ranking.active_learning` (ADR-0028), off by
  default during development and active in Release 1 (ADR-0091).

### Position-bias corrected click modeling (ADR-0048)

* The `ranking` module estimates per-position examination propensities weekly
  in the offline batch worker over a rolling window (`ranking.ips.window_days`,
  default 90) with clipping (`ranking.ips.min_propensity`, default `0.10`).
* Clipped inverse propensity weights (`ips_weight`) are written to the ranking
  feature store strictly as training-only sample weights and are never used as
  inference-time features.
* Propensity curves are versioned in the model registry alongside the trained
  ranker and gated by OpenFeature flag `ranking.position_bias_ips` (ADR-0028),
  off by default during development and active in Release 1 (ADR-0091).

### Multi-objective Pareto autotuner (ADR-0051)

* The Release 1 weekly autotuner in the `ranking` module computes a non-dominated
  Pareto frontier across four objectives: ranking gain, crawl budget impact,
  link equity concentration, and owner effort (ADR-0091).
* The owner selects the active operating point as a versioned setting
  (`ranking.autotuner.pareto_point`, default `BALANCED`), and every frontier
  snapshot is persisted for audit and rollback.
* Gated by OpenFeature flag `ranking.pareto_autotuner` (ADR-0028), off by
  default during development and active in Release 1 (ADR-0091).

### Interleaving evaluation (ADR-0057)

* When a challenger ranker passes offline gates, the `ranking` module can run
  blind **team-draft interleaving** with the champion in ACP link suggestion
  batches surfaced through the XenForo add-on (part 10), keeping team
  assignments server-side and evaluating paired preference from polled feedback
  (ADR-0004) over `ranking.interleaving.min_sessions` (default `50`).
* Gated by OpenFeature flag `ranking.interleaving_eval` (ADR-0028), off by
  default during development and active in Release 1 (ADR-0091).

### Budgeted test-time reasoning cascade (ADR-0061)

* Owned by `ranking` in the heavy window (`Heavy-Native-AI` override, within
  `resources.heavy_job_ceiling_gb` and the `Heavy-Native-AI` pure-native RSS
  cap of part 34, ADR-0087): confidence routing sends only hard-tail items
  (ambiguous duplicates, borderline cannibalization, contested links, or
  ADR-0046 multi-label conformal sets) to a small local Apache-2.0/MIT
  reasoning model.
* Completion-first budget splits into `ranking.cascade.max_thinking_tokens`
  (default `2048`, tunable to `4096`) and
  `ranking.cascade.verdict_reserve_tokens` (default `512`), using `llama.cpp`
  `--reasoning-budget` soft-landing, DRY loop guards, `Q8_0` KV-cache (`n_ctx`
  6144/8192 within `resources.heavy_job_ceiling_gb` and the pure-native RSS cap
  of part 34), and GBNF JSON Schema verdicts with an automatic
  deterministic Finalizer Pass on thinking exhaustion (base-ranker fallback
  strictly for unrecoverable crashes).
* `ranking.cascade.max_items_per_run` (default `100`) and wall-clock limits are
  checked strictly between items; every trace logs completion mode
  (`natural_finish`, `soft_landing_verdict`, `finalizer_pass`, target >= 95%
  natural completion) and is retained for `ranking.cascade.trace_retention_days` (default `90`). Gated during rollout by
  `ranking.reasoning_cascade` (ADR-0028, off by default) with permanent kill
  switch in dashboard M1.10.

### RLAIF judge harness (ADR-0062)

* Owned by `ranking` in the heavy window (`Heavy-Native-AI` override, chunked
  within `resources.heavy_job_ceiling_gb` and the `Heavy-Native-AI` pure-native
  RSS cap of part 34, ADR-0087): a local Apache-2.0/MIT judge model scores
  candidate pairs against a versioned rubric and constitutional criteria.
* Judge labels carry `label_source = RLAIF_JUDGE`, decay with half-life
  `ranking.rlaif.decay_half_life_days` (default `60`), and never silently
  replace owner labels; `ranking.rlaif.audit_sample_rate` (default `0.10`) is
  spot-audited by the owner, and weekly A/B-swap and verbosity bias checks
  quarantine judge labels if agreement drops below 80%.
* Gated during rollout by OpenFeature flag `ranking.rlaif_judge` (ADR-0028, off
  by default), with permanent kill switch in dashboard M1.10; judge artifacts
  retained 180 days.

### Enterprise judgement upgrades (Gaps 266-272)

* **Gap 266 offline slate judgement (M8, `ranking`):** counterfactual slate
  evaluation of rankers without live exposure through doubly robust and
  self-normalized estimators; uses `ranking.offpolicy.dr_clip` (owned by
  part 8; see part 27).
* **Gap 267 always-valid sequential testing with CUPED (M4, `ranking`):**
  peeking-safe promotion from SHADOW to ACTIVE with variance reduction;
  uses `ranking.sequential.alpha` (owned by part 8; see part 27) and uses
  `ranking.sequential.cuped_min_samples` (owned by part 8; see part 27).
* **Gap 268 calibration with selective abstain (M9, `ranking`):**
  Venn-Abers and isotonic calibrated chances with a cost-aware pass instead
  of a weak guess; uses `ranking.calibration.bins` (owned by part 8; see
  part 27) and uses `ranking.calibration.abstain_cost` (owned by part 8; see
  part 27).
* **Gap 269 uplift per page and topic (M2, `searchmodel`):** heterogeneous
  treatment lift prediction that orders rescue and pacing priority; uses
  `searchmodel.uplift.min_samples` (owned by part 21; see part 27).
* **Gap 270 hierarchical reconciled forecasting (M12, `searchmodel`):**
  topic forecasts that sum to the site forecast with prediction intervals;
  uses `searchmodel.forecast.reconcile_method` (owned by part 21; see part
  27) and uses `searchmodel.forecast.horizon_months` (owned by part 21; see
  part 27).
* **Gap 271 slice finder with embedding and label health (M13,
  `operations`):** automatic weak-slice discovery with MMD drift and a label
  noise audit that reports to an IncidentKey; uses `operations.slice.min_pages`
  (owned by part 14; see part 27) and uses
  `operations.slice.drift_mmd_threshold` (owned by part 14; see part 27).
* **Gap 272 teacher to student distillation (M2, `retrieval`):** a two-tower
  and cross-encoder teacher distills to a CPU ONNX student that ships only
  when the gain rule passes; uses `retrieval.distill.temperature` (owned by
  part 6; see part 27) and uses `retrieval.distill.student_dim` (owned by
  part 6; see part 27).

#### Test cases

1. Given logged slate scores with propensities, when the offline judge runs,
   then doubly robust and SNIPS estimates agree within tolerance and no live
   exposure occurs.
2. Given a challenger in SHADOW, when the owner peeks at interim results, then
   the always-valid bound holds and promotion fires only after the CUPED
   sample bar is met.
3. Given uncalibrated ranker scores, when Venn-Abers calibration runs, then
   predicted chances match observed rates per bin and costly weak guesses
   pass to the owner queue.
4. Given pages with mixed rescue need, when uplift scores rank them, then
   high-lift pages order ahead of low-lift pages with equal base scores.
5. Given topic forecasts and a site total, when reconciliation runs, then the
   topic parts sum to the site forecast and every interval stays coherent.
6. Given a weak slice with drifting embeddings, when the health monitor runs,
   then it names the slice, reports MMD drift, and files an IncidentKey.
7. Given a teacher and a student ranker, when distillation finishes without a
   gain, then the student stays out of SHADOW and the teacher keeps serving.

#### Edge cases

* Logged propensities are clipped before weighting so tiny propensities never
  explode an estimate.
* Sequential peeking under repeated looks never inflates the false promotion
  rate above the named alpha setting.
* Empty calibration bins fall back to the global rate instead of a noisy
  local estimate.
* Uplift requests below the named sample bar record insufficient data and
  change nothing.
* Forecast reconciliation with a missing topic keeps the site total and marks
  the gap explicitly.
* A distilled student that regresses on the golden set is rejected even when
  its training loss improved.

## Alternatives considered

* **Champion comparison only.** A weak first champion would let quality drift
  (ADR-0003).
* **Owner-labeled seed set.** Costs owner time, and small sets give noisy
  scores (ADR-0003).
* **A traffic canary.** Not applicable, since Meanders serves no live traffic.
* **A separate experiment tracking tool.** Rejected: memory, and PostgreSQL does
  the job.

## Cross-cutting concerns

* **Security.** Registry artifacts are checksummed and signed (part 16). Labels
  contain no personal data.
* **Privacy.** Anchor text and snippets come from public posts only (part 13).
* **Testing.** Parity tests, golden ranking tests, property tests for stats, and
  a deterministic replay of a tuning run.
* **Observability.** Metrics for each stage latency, candidate counts per
  source, model version in use and drift scores (part 14).
* **Rollout (ADR-0091, ADR-0089).** Release 1 consolidates the previously
  phased rollout: Search Console/GA4/crawl ingestion, the XenForo add-on and
  owner decision recording, all 700 methods, the learned ranker, ADR-0003's
  ranking gates, and the full autotuner (including weekly TPE search) build
  across stages `B2`–`B5` and ship active in Release 1. Before sufficient owner
  labels accumulate on a brand-new site, suggestions score with bounded method
  weights until the ranker trains on collected labels.

## Open questions

Open questions: none. Resolved by ADR-0029. The accepted recommendations are in
the design: the minimum set size comes from the first baseline and the power
check and is shown in the dashboard, the audit sample is 20 labels a week, and
the agreement threshold is 80 percent (`ranking.audit.min_agreement`), a setting.
