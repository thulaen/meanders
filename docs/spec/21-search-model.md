# Search model

Status: Draft for owner review
Part: 21 of the Meanders specification
Related: [ADR-0018](../adr/0018-search-model-module.md),
[ADR-0017](../adr/0017-method-catalog-approval-and-balance.md),
[ADR-0005](../adr/0005-no-dataforseo-in-meanders.md),
[ADR-0001](../adr/0001-first-release-scope.md),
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
  [Phasing](#phasing)).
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
* Stay inside the 12 GB cap and the one-schema-per-module rule.

### Non-goals

* Learning how Google ranks other sites. The module covers only this forum.
* Claiming how Google works, or that any patent is used. Findings are
  empirical patterns in this site's data.
* Tracking competing pages. Without a search results source (ADR-0005) there
  is none, so it is out of scope until the owner names one (open question 2).
* Writing articles or changing the forum directly. The module publishes
  weights and forecasts only.

## Design

### Data sources

| Source | What it gives | Notes |
|---|---|---|
| Search Console API | Daily clicks, impressions, average position per query and per page | Backfill 16 months on first run. Keep forever. Data ends 3 days back. |
| Bing Webmaster API | The same kind of data for Bing | New source (ADR-0018). Scope and history limits to confirm (open question 3). |
| GA4 Data API | Engagement, engaged time, pages per session, clicks on placed links | Data ends 1 to 2 days back. |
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
"Preannounced the December 2026 core update", so it was announced but not yet
released. The November 2026 incident, by contrast, began with "Released the
November 2026 core update" and ended with "The rollout was complete". The
module therefore keeps three states for an update. **Pre-announced** means
Google has said it is coming. **Rolling out** starts at release, and
**complete** is the incident's `end`. The before-window ends at the rollout
start, never at the pre-announcement. The freeze starts at rollout start by
default (open question 10).

The feed has no machine-readable rollout field, so the module detects states
from update text. Checked on 2026-12-01 against the incidents in the feed, the
earliest update (by its `when` time, not its array position, because the feed
lists updates newest first) of a released incident starts with "Released".
The earliest update of a pre-announced incident starts with "Preannounced".
Both patterns are settings.

The module applies these rules in order:

1. If any update text of the incident matches the release pattern, the update is **rolling
   out** from that time, or **complete** when the incident has an `end`.
2. Otherwise, if the earliest update text matches the pre-announcement
   pattern, the update is **pre-announced**. This is a watch state with no
   freeze.
3. Otherwise, for example because Google changed its wording, the module uses
   the incident's `begin` as the rollout start and marks the update
   **unconfirmed**. It asks the owner to confirm it in the dashboard. An
   unconfirmed update still freezes placement but doesn't train models. An
   incident that has an `end` but no release text, such as a cancelled
   pre-announcement, also lands here and the owner decides.

The owner can set or correct the rollout start and end by hand at any time.
A manual value wins over the feed.

### Data model

All tables are in the `search_model` schema, carry a site identifier, and have
row-level security.

* **Immutable snapshots.** Raw crawled content and computed values are stored
  by page and snapshot date. A new variable can be backfilled over old
  snapshots, so past updates can be re-tested without waiting for new data.
* **Feature store.** Features are stored at the page-day level and at the
  page-query-day level, grouped into families. Granularity and retention are
  settings, because storing every page for every day is large (open question
  4). The brief's ranking and learning module also owns a shared feature
  store. Part 3 decides whether the search-model features live there or in
  the `search_model` schema.
* **Update timeline.** One row per core or spam update, with start and end
  dates, plus the windows used for before and after comparison.
* **Provenance.** Every training run records its input columns, update
  window, settings version, seed, data snapshot and model hash, using Tribuo's
  provenance records.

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
both windows. Open question 9 asks the owner to confirm the timing.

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
Verification tasks before first use: the LightGBM binding and its maintenance
status, and the licence of every library (open question 1).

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
* **After each update ends, plus 14 days:** run the update analysis.
* **Monthly:** produce the trend forecasts.

Link placement freezes automatically during core updates (meta-algorithm M1.4
in Appendix A). The freeze starts when the status feed shows an update
rolling out, and it ends when the feed shows an end date, plus a settling
period (a setting). Spam updates are analysed but don't freeze placement by
default, and a setting changes that. The feed is polled daily, so the freeze
can start up to a day after the rollout begins. The module records the
rollout start from the update text, flags any placement made in that gap, and
excludes flagged placements from the analysis.

### Forecasting

The module forecasts monthly trends of clicks, impressions and position per
topic group from Search Console, GA4 and Bing history. The method is chosen
during research. The baseline is a seasonal naive forecast, and any other
method must beat it on forward-in-time tests. Forecasts carry intervals, and
the module reports when data is too thin to forecast.

### Output and guardrails

The module publishes the Kafka event `signal-weights.updated`. Consumers are
the link ranking, the content methods, the autotuner and the MCP toolkit. The
event schema lives in the repository with compatibility checks (gap 85).

Weights publish only after all of these pass:

* The minimum number of samples.
* A time-based holdout.
* Champion and challenger: a new model replaces the champion only after it
  passes the release gates, and it runs in shadow mode first.
* The balance rules in ADR-0017: published weights stay inside each method's
  floor, ceiling and share cap. The module never switches a method off.

A failed guardrail publishes nothing and records why.

### Phasing

This is a proposal (open question 5). The steps below are the module's own
and are not the phases of ADR-0001. Each step maps to an ADR-0001 phase.
Steps A and B widen release 1 (ADR-0001 Phase 1), so adopting them needs an
amendment to ADR-0001.

* **Step A (ADR-0001 Phase 1, release 1):** ingestion and snapshots from
  Search Console, GA4, Bing, the status feed, and PageSpeed Insights and
  CrUX, plus the forum crawl snapshots (raw text and links, recorded without
  feature computation). It also covers the update timeline and the 16-month
  backfill. History starts recording on day one.
* **Step B (ADR-0001 Phase 1 or 2):** feature families computed over the
  stored snapshots, browser rendering for pages that need it, and the update
  outcome labels.
* **Step C (ADR-0001 Phase 2, after the add-on):** XenForo link events and
  the placed-link effect model, which need the add-on.
* **Step D (ADR-0001 Phase 3):** the ranking and update models, forecasts and
  the `signal-weights.updated` event.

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
  is not set here. Part 4 sets the heap and job limits, and this module must
  fit them. Training and rendering are scheduled jobs under
  the resource scheduler, so they never overlap past the 12 GB cap. Browser
  rendering runs only for pages that need it.
* **Rollout.** Models run in shadow mode before they publish. Every
  published weight set is versioned and can be rolled back in one click.

## Open questions

1. **Smile and licensing.** The owner chose to use Smile. Smile is published
   under GPLv3 (to be verified from its licence file), and the Meanders
   repository is public with no licence file. Publishing source that links
   Smile would need a GPL-compatible licence for the combined work.
   Recommendation: keep Smile behind an interface, keep the repository
   private, or choose a GPL-compatible licence on purpose. Do you want to keep
   the repository private, or license Meanders under the GPL?
2. **Competitor tracking.** Your notes ask to track competing top pages.
   Without a search results source this isn't possible. Recommendation: leave
   it out of release 1 and revisit if you add a source. Do you agree?
3. **Bing Webmaster API.** Confirm that you have an account and API key for
   {SITE_DOMAIN}. Recommendation: add it as a source in Phase 1 alongside
   Search Console. Do you approve?
4. **Feature store size.** 60,000 pages for 16 months is tens of millions of
   page-day rows before the hundreds of columns. Recommendation: store
   page-day features only for pages with impressions, and page-query-day
   features for each page's top queries, with both limits as settings. Do you
   approve?
5. **Phasing.** Recommendation: Steps A to D above, so history starts
   recording in release 1. Steps A and B widen ADR-0001 Phase 1, so approving
   them means amending ADR-0001. Do you approve?
6. **How automatic.** You asked for fully automatic. The guardrails and the
   release gates still apply, and large weight changes still go to you for
   approval (M1.6). Recommendation: keep both. Do you accept?
7. **Forecast method.** Recommendation: a seasonal naive baseline, with
   Bayesian structural or exponential smoothing models only if they beat it.
   Do you approve?
8. **Library check.** Recommendation: before first use, verify each
   library's licence, maintenance and Java version support (Smile, the
   LightGBM binding, Tablesaw, Hipparchus). Do you approve?
9. **Timing of the update analysis.** You asked for the analysis 14 days after
   each update ends. Search Console data lags 3 days, so that run sees only
   11 settled days after the update. Recommendation: run a preliminary
   analysis at 14 days, as you asked, and a final analysis once the full
   after-window has settled (31 days for a 28-day span), and use only the
   final run for training. Do you approve?
10. **Freeze at pre-announcement or at release.** Google announces some
    core updates days before they roll out. Recommendation: freeze at the
    rollout start, and record the pre-announcement as a watch state. A
    freeze at the pre-announcement would stop link placement for longer than
    needed. Do you approve?
