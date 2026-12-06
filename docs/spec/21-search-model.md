# Search model

Status: Approved by the owner on 2026-12-06 (ADR-0091, ADR-0096, ADR-0105)
Part: 21 of the Meanders specification
Related: [ADR-0018](../adr/0018-search-model-module.md),
[ADR-0017](../adr/0017-method-catalog-approval-and-balance.md),
[ADR-0005](../adr/0005-no-dataforseo-in-meanders.md),
[ADR-0001](../adr/0001-first-release-scope.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[Appendix A](appendix-a-patent-research.md)

## Context

The owner asked for a module named `search-model`. Its purpose is to learn how
Google ranks {FORUM_ROOT}, and only that site, using hundreds of
variables, fully automatically. It should learn from winners and losers
around each Google update, support monthly trend forecasts, and publish
signal weights that the link ranking, the content methods, the autotuner and
the MCP toolkit consume.

The brief's autotuner measures outcomes (Search Console, GA4, add-on
decisions) and tunes weights. The search model adds a layer under it. It
explains what makes pages rise or fall, and it supplies the autotuner with
evidence-based starting points and priorities.

Three constraints shape the design:

* **Learning needs recorded history.** The module can't learn from data it
  never stored. Search Console keeps 16 months, and the owner wants that
  backfilled on first run and kept forever. Daily snapshots must start in
  release 1, even though training comes later (see
  [Phasing](#phasing-consolidated-into-release-1-per-adr-0091)).
* **No Python and no paid search data.** Everything is Java. DataForSEO is
  excluded (ADR-0005), so there is no source of other sites' ranking pages.
* **Models find patterns, not causes.** A model fitted to one site's history
  can mislead. The design treats every finding as a hypothesis that must pass
  guardrails before it changes anything.

## Goals and non-goals

### Goals

* Record a daily, versioned history of every signal that can move the site's
  rankings, including Google update windows.
* Turn each page into hundreds of numbers, grouped into families, all
  configurable.
* Measure winners and losers around each core and spam update.
* Train models that predict ranking position and update gain or loss, explain
  them with TreeSHAP, and keep them honest with forward-in-time validation.
* Estimate the effect of Meanders-placed links against control pages.
* Forecast trends monthly from Search Console, GA4 and Bing data.
* Publish a `signal-weights.updated` event only after the guardrails pass.
* Stay inside the memory cap (`resources.cap_gb`, [part 34](34-operating-profile-and-resource-budget.md)) and the one-schema-per-module rule.

### Non-goals

* Learning how Google ranks other sites. The module covers only this forum.
* Claiming how Google works, or that any patent is used. Findings are
  empirical patterns in this site's data.
* Writing articles or changing the forum directly. The module publishes
  weights and forecasts only.

## Design

### Data sources

| Source | What it gives | Notes |
|---|---|---|
| Search Console API | Daily clicks, impressions, average position per query and per page | Backfill 16 months on first run. Keep forever. Data ends 3 days back. |
| Bing Webmaster API | The same kind of data for Bing | New source (ADR-0018). The first run backfills as far as the API returns and keeps it forever. The module records the history limit that the API reports and never assumes one. |
| GA4 Data API | Engagement, engaged time, pages per session, clicks on placed links | Data ends 1 to 2 days back. The lag window is a setting, default 2 days (confirmed by the owner in ADR-0041). |
| Own forum crawl | Rendered page text, structure, links, canonicals, schema markup | Crawl as a logged-out visitor. Rendering only for pages that need it. |
| XenForo link events | When links were placed, edited, moved or removed | From the add-on and the sync. |
| PageSpeed Insights and CrUX | Speed and real-user experience metrics | Quotas apply. |
| Google Search Status incidents feed | Start and end dates of core and spam updates | Polled daily. Verified on 2026-12-01 as a JSON array with `begin`, `end` (absent or null while open), `external_desc` and `updates`. |

The feed holds other incident types too, such as serving disruptions and
Discover-only updates. They are stored but not used as update windows. A
filter setting selects update types by description. By default it accepts
core updates and spam updates and excludes Discover-only updates. The feed
holds only about a year of incidents (the oldest on 2026-12-01 was from
December 2025), while the Search Console backfill covers 16 months, so
earlier updates need manual entry in the dashboard.

An incident's `begin` is not always the rollout start. On 2026-12-01 the
open "December 2026 core update" incident began on 2026-11-24 and said
"Preannounced the December 2026 core update," so it was announced but not yet
released. The November 2026 incident, by contrast, began with "Released the
November 2026 core update" and ended with "The rollout was complete." The
module therefore keeps four states for an update. **Pre-announced** means
Google has said it is coming. **Rolling out** starts at release. **Complete** is
the incident's `end`. **Unconfirmed** means the module could not read the state from the text (rule 3 below). The before-window ends at the rollout
start, never at the pre-announcement. Update windows flag data. They never
pause link placement or tuning (ADR-0020).

The feed has no machine-readable rollout field, so the module detects states
from update text. Checked on 2026-12-01 against the incidents in the feed, the
earliest update (by its `when` time, not its array position, because the feed
lists updates newest first) of a released incident starts with "Released."
The earliest update of a pre-announced incident starts with "Preannounced."
Both patterns are settings.

The module applies these rules in order:

1. If any update text of the incident matches the release pattern, the
   update is **rolling out** from that time, or **complete** when the
   incident has an `end`.
2. Otherwise, if the earliest update text matches the pre-announcement
   pattern, the update is **pre-announced**. This is a watch state.
3. Otherwise, for example because Google changed its wording, the module uses
   the incident's `begin` as the rollout start and marks the update
   **unconfirmed**. It asks the owner to confirm it in the dashboard. An
   unconfirmed update is flagged and doesn't train models. An incident that
   has an `end` but no release text, such as a cancelled pre-announcement,
   also lands here and the owner decides.

The owner can set or correct the rollout start and end by hand at any time.
A manual value wins over the feed.

### Data model

All tables are in the `search_model` schema, carry a site identifier, and have
row-level security.

* **Immutable snapshots.** Raw crawled content and computed values are stored
  by page and snapshot date. A new variable computed from page text can be
  backfilled over the snapshots still held (see
  [Retention and compression](#retention-and-compression)). A new variable
  computed from Search Console, GA4 or Bing data can be backfilled over the
  whole history, so past updates can be re-tested without waiting for new
  data.
* **Feature store.** Features are stored at the page-day level and at the
  page-query-day level, grouped into families. Granularity and retention are
  settings, because storing every page for every day is large (the limits
  are decided in the table under Open questions). The ranking module owns
  its own feature store for ranking and link features. Part 3 decides that
  the search-model features stay in the `search_model` schema, and the two stores meet only through public APIs.
* **Update timeline.** One row per core or spam update, with start and end
  dates, plus the windows used for before and after comparison.
* **Provenance.** Every training run records its input columns, update
  window, settings version, seed, data snapshot and model hash, using Tribuo's
  provenance records.

### Retention and compression

All stored data is compressed. A setting picks the method, with compressed
columns for hot data and compressed columnar files for cold data.

* **Kept forever:** Search Console, GA4 and Bing history, the update timeline
  and the computed features.
* **Kept for 90 days (a setting):** full crawled page text and links.
* **After 90 days:** the module keeps a compressed hash of each page's text
  and a compressed diff whenever the page changed, plus the features already
  computed. This saves most of the space, because most pages rarely change,
  and keeps the history the models need to compare behavior across updates.

The trade-off is that a text-derived feature added later can be computed only
over the text still held, and over changes before that. The owner chose this
tiered approach (ADR-0020). Deleting everything after 90 days was rejected,
because the models compare several updates over months and need forward-in-time
validation.

### Feature families

The families are configurable. A feature is a versioned definition, and each
family has a setting that enables it.

| Family | Examples |
|---|---|
| Writing and freshness | Word count, opening lead-in, heading structure, author details, real text changes versus date bumps |
| Internal link graph | Weighted internal PageRank, click depth from the forum root, incoming anchor variety, broken or redirected paths |
| Word and meaning match | Keyword overlap and semantic closeness between a page and the queries it appears for (embeddings stay in OpenSearch, ADR-0009, and only scores are stored in Postgres) |
| Technical and layout | Rendered links, page speed, canonical tags, near-duplicate similarity within the site |
| Reader behavior | Satisfied reads versus quick bounces from GA4, click-through by position |
| Link events | Links placed by Meanders, their age and anchors |
| Patent-derived | Features that come from the patent research in Appendix A, tagged with the method that defines them |

The patent-derived family follows the research process. Each feature records
its method, origin and clean-room note.

### Outcome measurement around updates

When the status feed marks an update complete, the module compares each
page's average clicks and position before the rollout with the same measures
after it. Each page gets one outcome label: gained, held steady or dropped.
Updates that overlap, or that fall within the comparison span of another, are
flagged and handled by a setting (skip, or combine into one window).

Search Console data ends 3 days back, so a window that ends 14 days after an
update has only 11 settled days. The module therefore runs the analysis
twice, with all spans as settings:

* **Preliminary run, 14 days after the update ends** (the owner's schedule).
  It compares the 14 days before the rollout with the settled days after it
  (11 by default, the delay minus the data lag).
* **Final run, once a full 14 to 28 day after-window has settled.** For a
  28-day span that is 31 days after the update ends. Only the final run
  trains the per-update models and feeds signal weights. The preliminary run
  gives an early look and is marked as such.

The days between the rollout start and the rollout end are excluded from
both windows. The owner chose this timing (ADR-0020).

* **Seasonal baselines, Bing control, and AI Overview zero-click detection
  (Gaps 126, 128 / #30, #32):** Update attribution adjusts against per-cluster
  year-over-year seasonal baselines and Bing Webmaster control trajectories so
  holiday/seasonal shifts are never mistaken for Google Core Update effects,
  and flags queries showing stable `#1–#3` rank with `>= 40%` CTR drop as
  zero-click / AI Overview shifts.
* **Structured signals & synthetic quarantine (Gaps 118, 129, 133, 135, 146 /
  #22, #33, #37, #39, #50):** Feature families ingest Schema.org JSON-LD
  validity, evergreen vs. fast-expiring topic decay curves, template-grouped
  CrUX fallbacks, and optional Googlebot/Bingbot access-log crawl frequency.
  A hard SQL/ArchUnit quarantine gate guarantees `SYNTHETIC_COLD_START` rows
  can never enter holdout test sets, conformal calibration, lift reports, or
  owner-visible "Why this?" explanations during Days 1–90 before retirement.

### Models

| Model | Purpose |
|---|---|
| Ranking and position model | XGBoost4J predicts position or rank from the feature table. TreeSHAP gives per-feature weights. |
| Before and after models | One per update: predict gain or loss from the feature table taken before the update. |
| Placed-link effect model | Difference in differences on pages that received Meanders links against matched control pages (shared with M2.4 in Appendix A). |
| Challenger | A LightGBM model through a Java binding competes with the XGBoost champion. |

Libraries named by the owner: XGBoost4J (ranking and update models),
LightGBM
through a Java binding (challenger), Tribuo (provenance), Hipparchus and
Tablesaw (statistics and data frames), JGraphT (link graph and PageRank),
ONNX Runtime
Java (embeddings) and Smile.
The checks before first use are listed under Open questions: the LightGBM binding and its maintenance
status, and the licence of every library (ADR-0019).

### Guarding against overfitting

A few hundred pages with hundreds of columns will fool any model. The module
enforces these rules and records them in the model's provenance:

1. **Forward-in-time validation.** Train on earlier periods and test on later
   ones. Never split rows randomly across the same week.
2. **Shallow trees and stable signals.** A variable is trusted only if it
   keeps explaining wins and losses across several topic sections and at least
   two separate updates (the minimum is a setting).
3. **Hypotheses, not conclusions.** A finding becomes a hypothesis. Testing
   it means changing a group of pages and keeping a twin group untouched. In
   Meanders, that happens through placed-link experiments with page-level
   control groups (M4.3 and M4.10). Any content change stays with the owner.

### Schedules

Temporal runs these schedules (all settings):

* **Daily:** ingest from every source, take snapshots, update the update
  timeline, compute features.
* **Weekly:** retrain the models.
* **After each update ends, plus 14 days:** run the preliminary update
  analysis.
* **After each update ends, plus the final-run delay (31 days by default):**
  run the final update analysis, which trains the per-update models. The delay
  is the after-window span plus the data lag, and both are settings.
* **Monthly:** produce the trend forecasts.

Core and spam updates never pause link placement or tuning (ADR-0020). The
module flags every row that falls inside an update window, and excludes
flagged rows and placements made inside a window from lift estimates and from
training. A setting widens the window by a settling period. The feed is
polled daily, so the module may learn of a rollout up to a day late. It
records the rollout start from the update text, so the late-flagged rows are
still excluded afterwards.

### Forecasting

The module forecasts monthly trends of clicks, impressions and position per
topic group from Search Console, GA4 and Bing history. The baseline is a
seasonal naive forecast, and any other
method is used only if it beats the baseline on forward-in-time tests. Forecasts carry intervals, and
the module reports when data is too thin to forecast.

### Output and guardrails

The module publishes the Kafka event `signal-weights.updated` with an additive
`schemaVersion` extension (ADR-0077 / Gap 85) carrying an immutable
`LinkAdaptationProfile` payload. Direct consumers are `linkmethods` (`searchmodel ->
linkmethods`, part 25), `ranking`, `meta` autotuner, and `mcp` (while
`contentmethods` stays decoupled from `searchmodel` per part 25 and receives any
derived inputs via `kernel` snapshots populated by `ranking`, `meta`, or
`ledger`). The event schema lives in the repository with compatibility checks
(gap 85).

Weights publish only after all of these pass:

* The minimum number of samples.
* A time-based holdout.
* Champion and challenger: a new model replaces the champion only after it
  passes the release gates, and it runs in shadow mode first.
* The balance rules in ADR-0017: published weights stay inside each method's
  floor, ceiling and share cap. The module never switches a method off.

A failed guardrail publishes nothing and records why.

### Feeding the ranking system

Signal weights are inputs to the link ranking and the content methods. The
autotuner manages them like any other setting, so they can't run wild:

* They move only inside each method's floor and ceiling, and by no more than
  the maximum change per cycle (M1.1 and M1.2 in Appendix A).
* The system rolls back automatically when the key measures drop (M1.3), and
  the owner can roll back in one click.
* Nobody approves a weight change. The owner chose a fully automatic loop for
  the whole autotuner (ADR-0020). M1.6 announces large changes after they
  happen, and the guardrails above carry the safety.

The quality gates that stop regressions run in every tier (part 15):

* Leakage tests prove no feature uses data from after its timestamp.
* Time-split tests prove validation is forward in time.
* Reproducibility tests retrain from a recorded snapshot and compare model
  hashes.
* Contract tests cover the `signal-weights.updated` event schema.
* Ranking regression tests compare candidate weights against the current
  champion on held-out data (nDCG@10 and Precision@6, with the ADR-0003
  floor). This test is a release gate and stays hard: a candidate that fails
  it is never published (part 22 idea 11 does not soften it).
* Performance and memory gates keep training inside the memory cap (`resources.cap_gb`, part 34).

**Which rule governs a weight publication.** Two checks apply, and they do not
conflict:

1. The release gates above (part 15, part 16, and the ADR-0003 floor) are
   always hard. A weight set that fails one is never published.
2. The autotuner's own no-worse check (part 22 idea 11, part 8) compares a
   weight change against the champion within the tolerance. It blocks, with two
   exceptions. One is the first baseline: until the 30-seed champion run exists it
   only reports (part 8). The other is a labeled set too small to detect the
   tolerance with 80 percent power: the check reports the result and records
   the shortfall but does not block. The release gates still apply in both
   cases, so a failing candidate never gets through them.

A candidate that scores worse than the champion is therefore never published
when the set is large enough, and it still has to pass the hard gates when the
set is not.

#### Link adaptation profile for internal linking (ADR-0105)

`signal-weights.updated` (`schemaVersion` additive per ADR-0077 / Gap 85)
delivers an immutable `LinkAdaptationProfile` payload consumed directly by
`linkmethods` (`searchmodel -> linkmethods`, part 25), `ranking`, `meta`
autotuner, and `mcp` (with `contentmethods` receiving any derived inputs
strictly through `kernel` snapshots populated by `ranking`, `meta`, or `ledger`
per part 25), preserving `REQ-21-069` schema isolation via `searchmodel.api`
and `searchmodel.events`. Each `LinkAdaptationProfile` carries:

1. `updateState`: one of `PRE_ANNOUNCED`, `ROLLING_OUT`, `COMPLETE`, or
   `UNCONFIRMED` from the Google Search Status timeline.
2. TreeSHAP feature-importance deltas across the ranking/position model and
   per-update gain/loss models.
3. Placed-link uplift and decay estimates grouped by topic cluster and
   anchor/placement family from the difference-in-differences placed-link effect
   model.
4. Bounded per-family and per-cluster weight multipliers controlled by
   `search_model.link_adaptation.enabled` (boolean, default `true`), clamped to
   `[search_model.link_adaptation.min_multiplier, search_model.link_adaptation.max_multiplier]`
   where `search_model.link_adaptation.min_multiplier` (default `0.50`, range
   `0.25 to 0.90`) and `search_model.link_adaptation.max_multiplier` (default
   `1.50`, range `1.10 to 2.00`) bound relative weight scaling, and bounded per
   cycle by `search_model.link_adaptation.max_step_delta` (default `0.15`, range
   `0.05 to 0.30` per cycle).
5. Guardrails: forward-in-time shadow-mode holdout validation (`nDCG@10` and
   `Precision@6` against the `ADR-0003` floor), `ADR-0017` floor (`> 0`),
   ceiling, and `M19.6` correlation-cluster share-cap compliance (never setting
   any method weight to zero), `M1`/`M5` un-overridable hard vetoes, `M1.3`
   automatic rollback on key metric drops, and **never pausing link placement or
   tuning** during Google core or spam updates (`ADR-0020`).

* **Contract and regression checks (`LinkAdaptationProfile`).** Contract tests
  verify additive `schemaVersion` compatibility for `signal-weights.updated`
  (prior consumers ignore new optional fields and missing fields fall back to
  neutral `1.0` multipliers), forward-in-time shadow holdout gating (`nDCG@10`
  and `Precision@6` above the `ADR-0003` floor), clamping within
  `search_model.link_adaptation.min_multiplier`,
  `search_model.link_adaptation.max_multiplier`, and
  `search_model.link_adaptation.max_step_delta`, `M1.3` automatic rollback on
  key metric regression, and continuous non-pausing placement and tuning across
  all four `updateState` values (`ADR-0020`, `ADR-0105`).

### Phasing (consolidated into Release 1 per ADR-0091)

The owner approved Steps A to D (ADR-0020) and consolidated all four steps into
Release 1 across build stages `B2`–`B4` (ADR-0089, ADR-0091):

* **Step A (Stage B2, Release 1):** ingestion and snapshots from Search Console,
  GA4, Bing, the status feed, and PageSpeed Insights and CrUX, plus forum crawl
  snapshots, update timeline, and 16-month backfill. History records on day one.
* **Step B (Stage B2–B3, Release 1):** feature families computed over stored
  snapshots, browser rendering where needed, and update outcome labels.
* **Step C (Stage B3, Release 1):** XenForo add-on link events and the
  placed-link effect model.
* **Step D (Stage B3–B4, Release 1):** ranking and update models, forecasts, and
  the `signal-weights.updated` event (unbuilt steps stay behind feature flags
  during development and activate before Release 1 launch).

### Temporal knowledge graph signals (ADR-0053)

* `search_model` consumes entity/edge velocity and half-life decay signals
  (`knowledge.temporal.decay_half_life_days`, default `90`) from the
  `knowledge` module's public API (preserving `REQ-21-069` schema isolation),
  gated by `knowledge.temporal_graph` (ADR-0028).

### World model and MCTS planning (ADR-0058)

* Owned by `search_model` in the heavy window (`worker`, within
  `resources.heavy_job_ceiling_gb`, part 34, ADR-0075), predicting ranking,
  click, and cannibalization outcomes of candidate forum actions and planning
  sequences via MCTS under crawl, effort, and rollout budgets
  (`search_model.mcts.max_rollouts`, default `500`).
* Gated during rollout by OpenFeature flag `search_model.world_model_mcts`
  (ADR-0028, off by default), with the permanent kill switch in dashboard M1.10
  once shipped; promoted only on paired bootstrap gain in the simulation
  harness, with rollout traces retained 365 days.

### Synthetic cold-start generation (ADR-0065)

* Owned by `search_model` in the heavy window (`Heavy-Native-AI` worker
  override, within `resources.heavy_job_ceiling_gb` and the `Heavy-Native-AI`
  pure-native RSS cap of part 34, ADR-0087): generates synthetic queries and
  clickstreams calibrated against the first real Search Console data to
  bootstrap the world model (ADR-0058) and RLAIF judge harness (ADR-0062).
* Every row carries immutable `data_provenance = SYNTHETIC_COLD_START`, is
  strictly excluded from real release-gate evaluation, and retires after
  `search_model.synthetic.retire_after_real_days` (default `90`).
* Gated during rollout by OpenFeature flag `search_model.synthetic_cold_start`
  (ADR-0028, off by default), with permanent kill switch in dashboard M1.10.

## Alternatives considered

* **A Python training pipeline.** Rejected: no Python anywhere (brief).
* **One model for everything.** A single model can't separate the effect of
  one update from another. Per-update models and a position model together
  give both views.
* **Learning from other sites' data.** Not possible without a search results
  source (ADR-0005), and the owner wants this site only.
* **Automatic content changes to test hypotheses.** Rejected: Meanders never
  writes or publishes content (ADR-0006).

## Cross-cutting concerns

* **Security.** API credentials and tokens live in the encrypted settings and
  the Linux keyring. The crawl runs as a logged-out visitor so it never reads
  members-only content. Each source has a quota guard and a timeout.
* **Privacy.** Data is aggregate (queries, pages, sessions). No personal data
  is stored. Search Console and Bing history is kept forever, as the owner
  asked, and part 5 sets retention for everything else. Crawled forum text
  is stored as content, and author details are features about a page, not
  member profiles.
* **Testing.** Leakage tests prove no feature uses data from after its
  timestamp. Time-split tests prove the validation is forward-in-time.
  Reproducibility tests retrain from a recorded snapshot and compare model
  hashes. Contract tests cover the Kafka event schema.
* **Observability.** Each job reports progress and ETA. Metrics cover rows
  ingested, feed lag, feature drift, model error by window and guardrail
  results. The dashboard shows data lineage for every number (gap 59).
* **Performance and memory.** The memory budget for training and rendering
  is not set here. [Part 34](34-operating-profile-and-resource-budget.md) sets
  the heap and job limits, and this module must fit them. Training and
  rendering are scheduled jobs under the resource scheduler, so they never
  overlap past `resources.cap_gb` (part 34). Browser rendering runs only for
  pages that need it.
* **Rollout.** Models run in shadow mode before they publish. Every
  published weight set is versioned and can be rolled back in one click.

## Open questions

Open questions: none. Resolved by ADR-0019, ADR-0020, ADR-0021 and ADR-0029.

| Question | Decision |
|---|---|
| 1. Smile and licensing | License Meanders under GPL-3.0-or-later. Use only Smile's core libraries (ADR-0019, ADR-0021). |
| 2. Competitor tracking | Removed from scope. |
| 3. Bing Webmaster API | Add it in Step A. The owner has an account. |
| 4. Feature store size | Page-day features only for pages with impressions, and page-query-day features for each page's top queries, with both limits as settings. |
| 5. Phasing | Steps A to D are approved, so history starts recording in release 1. This widens ADR-0001's Phase 1 (ADR-0020 supersedes it). |
| 6. How automatic | Fully automatic. No owner approval gate for the whole autotuner (ADR-0020). |
| 7. Forecast method | A seasonal naive baseline. Other methods are used only if they beat it on forward-in-time tests. |
| 8. Library check | Done on 2026-12-02 (ADR-0021). The checks below remain as build-time checks. |
| 9. Timing of the update analysis | A preliminary run 14 days after an update ends, and a final run once the full after-window has settled. Only the final run trains models. |
| 10. Freeze point | Placement and tuning never freeze for updates. Update windows only flag data (ADR-0020). |
| 11. GPL version | GPL-3.0-or-later. |
| 12. Bing scope and history | Backfill as far as the API returns, keep it forever, and record the limit that the API reports. |
| 13. Feature store location | The `search_model` schema, decided in part 3. |

### Checks before first use

These are build-time checks with a pass or fail result, not open questions.
Each one has a test case and a stated outcome, and none changes the design:

1. **Java SE 25 support.** Each library (XGBoost4J, LightGBM binding, Tribuo,
   Hipparchus, Tablesaw, JGraphT, ONNX Runtime Java, Smile) loads and passes
   its smoke test on Amazon Corretto 25 (ADR-0035). A library that fails is
   replaced through a new ADR, not skipped. Native libraries (LightGBM,
   XGBoost) run in an isolated process (gap 32).
2. **ONNX Runtime licence and release.** Verify the licence and the release
   number from the primary source and record both in the dependency
   inventory.
3. **Licence re-check.** Re-run the licence scan when versions are pinned
   (tier 4 licence scan). A licence that conflicts with GPL-3.0-or-later fails
   the gate.
