# Context, goals and non-goals

Status: Approved by the owner on 2026-12-06 (ADR-0001, ADR-0005, ADR-0006, ADR-0018, ADR-0020, ADR-0091, ADR-0096, ADR-0102, ADR-0103, ADR-0104)
Part: 1 of the Meanders specification
Related: [ADR-0001](../adr/0001-first-release-scope.md),
[ADR-0005](../adr/0005-no-dataforseo-in-meanders.md),
[ADR-0006](../adr/0006-meanders-never-publishes.md),
[ADR-0018](../adr/0018-search-model-module.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
[ADR-0102](../adr/0102-gcloud-cli-and-ephemeral-spot-vm-benchmark.md),
[ADR-0103](../adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[handoff brief](../handoff-brief.md)

## Context

You run a large forum on XenForo 2.3.14 under `{FORUM_ROOT}`. It holds more
than 60,000 threads and resources. Search traffic is the main source of new
readers. Today you use the seo-cluster-writer plugin in Claude to choose and
write articles. The plugin works, but chat tools limit it: browser forum
search, a spreadsheet ledger, no embeddings, no knowledge graph, no learning
from outcomes, and no way to place internal links on the forum.

Meanders is the engine that removes those limits. It runs on the Dell at
home, reads first-party data (Search Console, GA4, the XenForo API and its own
data, plus the sources added by ADR-0018), and offers its results to you and
to your agents.

The brief fixes the product goals, hard constraints and decisions. Accepted
ADRs override the brief where they differ. This part restates the scope that
the specification covers, defines what success means, and says what Meanders
does not do.

## Goals and non-goals

### Goals

1. Find, plan and support content opportunities from first-party data, with
   models that improve from real outcomes.
2. Suggest highly relevant internal links across the forum, deliver them to a
   XenForo add-on, and use every accept, reject and edit decision as training
   data.
3. Prevent duplication and cannibalization across 60,000 or more threads.
4. Give Claude and other agents a tool kit (MCP) to inspect and tune
   everything while Meanders runs, with hard limits.
5. Be usable by a beginner through point and click, while every setting is
   also available to agents.
6. Meet enterprise standards for quality, security, reliability and
   observability on one machine under the memory cap (`resources.cap_gb`, [part 34](34-operating-profile-and-resource-budget.md)).

### Non-goals

* Meanders does not write articles and never calls a paid model API. Writing
  stays in Claude on your subscription plans.
* Meanders never publishes (ADR-0006). You paste articles into XenForo.
  Meanders finds new threads through its normal sync. The add-on changes forum
  posts only by placing accepted links.
* Meanders does not use DataForSEO (ADR-0005). It never reads search volume or
  keyword difficulty, and no design may depend on them.
* Meanders is not a public web service. It serves one owner on the home
  network, with one site for now. The data model carries a site identifier so
  that more sites can be added later.
* Meanders runs nothing on your Windows PC beyond a browser window and,
  optionally, the small MCP bridge (ADR-0008).
* Meanders makes no claim about how Google works. It learns patterns from the
  forum's own data and never states that a search engine uses a patent
  (ADR-0018).
* The second project on another host is out of scope (ADR-0007).
* No C# / .NET runtime (ADR-0091): the stack remains strictly Java SE 25 LTS,
  TypeScript/Angular (`ADR-0103`), and PHP 8 (XenForo add-on).

## Design

### Scope by build stage and Release 1 consolidation (ADR-0001, amended by ADR-0089 and ADR-0091)

Under ADR-0091, Release 1 consolidates the previously split Phases 1–3 into a
single full Release 1 built strictly in stage order `B0 -> B0.5 -> B1 -> B2 ->
B3 -> B4 -> B5` (part 33, ADR-0089). Every one of the **700 methods**
(`200 C + 300 L + 200 M` across 70 families), the XenForo add-on, internal
linking, learning-to-rank, autopilot tuning, Stanford CoreNLP (`ADR-0092`),
24/7 Grafana LGTM observability (`ADR-0093`), and all 261 gaps (`ADR-0096`, `ADR-0097`)
ship active in Release 1 (unfinished items stay behind OpenFeature flags only
during development before Release 1 launch).

| Historical phase | Consolidated Release 1 capability | Build stages (part 33) |
|---|---|---|
| 1 (Foundation & insight) | Settings/profiles, storage, XenForo/Google/Bing/CrUX/crawl ingestion, two-speed chunking + CoreNLP, hybrid search, ledger, MCP toolkit, dashboard, LGTM observability, quality gates | `B0.5`–`B5` (`ledger` in `B3`, quality gates `B0.5`–`B5`) |
| 2 (Internal links) | Clean `data-meanders-*` XenForo add-on, UTF-8 byte offsets, decision feedback, `L1`–`L30` internal linking (including 100 cross-pollination biology/physics/law/game-theory methods) | `B3`–`B4` |
| 3 (Ranking & tuning) | Full 700-method engines (`200 C + 300 L + 200 M`), learned ranker, bounded-weight autopilot (`M2`–`M4`, `M6`–`M20`) under `M1`/`M5` hard vetoes, search-model forecasting (`searchmodel` in `B2`), shadow mode, and ADR-0003 ranking gates | `B2`–`B5` |

### What release 1 delivers

Release 1 replaces every chat-limited workflow in the plugin and delivers the
full 700-method autonomous linking, ranking, and observability platform:

| Capability | What it replaces | Where specified |
|---|---|---|
| Ledger and duplicate checks through MCP | The Claude Sheet and browser forum search | Parts 9 and 11 |
| Candidate lists from Search Console + URL Inspection data | Windsor.ai connector | Parts 5 and 9 |
| Semantic search + Stanford CoreNLP + knowledge graph | Browser forum search | Part 6 |
| All 700 methods (`200 C + 300 L + 200 M`), XenForo add-on, ranker & autopilot | Manual linking and prompt-only heuristics | Parts 7, 8, 10, 21 |
| Dashboard (WCAG 2.2 AA), Async Approval Inbox, Vacation Mode, Writer Brief & Draft Check | None | Part 12 |
| Full 24/7 Grafana LGTM observability & Agent Diagnostic MCP Toolkit | None | Parts 11, 14, 30, 34 |
| Settings with limits, tooltips, versions, What-If preview, and rollback | Plugin prompt edits | Parts 3, 11, 12 |
| Recording of all outcome data from day one | Nothing | Parts 5 and 21 |

Post-Release-1 evolution (`v2`, `v3`, `v4`: multi-site onboarding, remote GPU
workers, expanded-host optional `pyroscope`) follows part 32 without breaking
Release 1 schemas or contracts. Both the ranking gates of ADR-0003 and the
performance and security gates of ADR-0002 apply to Release 1 because the
learned ranker and all 700 methods ship active in Release 1 (ADR-0091).

### Success measure (gap 2)

The product succeeds when Search Console clicks and impressions rise for pages
that Meanders supported, compared with similar pages that it did not touch.

* **Primary measure.** The lift in clicks and impressions of treated pages
  against matched control pages, estimated with the methods of C18 and M2
  after the measurement window. The window is a setting with a default of six
  weeks, inside the 4 to 8 weeks that the brief allows (ADR-0029). The estimate
  says "provisional" while any data sits inside the reporting lag (M1.9).
  Release 1 records the data and shows this measure on the dashboard with the
  status "waiting for the window" until treated pages exist and their window
  has passed. The lift is not a release 1 acceptance condition.
* **Supporting measures.** GA4 engagement rate and clicks on placed links,
  accept rate of suggestions, and rejections by reason.
* **Release 1 acceptance.** Release 1 is accepted when the plugin runs on
  Meanders' ledger and duplicate checks without the Claude Sheet, all 700
  methods, the learned ranker, the XenForo add-on, Stanford CoreNLP, and 24/7
  Grafana LGTM observability are active and verified across stages `B1`–`B5`,
  the dashboard shows all 14 pages with data lineage, and all Tier 4, ADR-0002,
  and ADR-0003 gates pass (ADR-0091, ADR-0092, ADR-0093).
* **Holdout.** M4.10 keeps a fixed share of pages untouched, so lift always
  has a control. The share is the setting `holdout.share_pct`, with a default of 5 percent of pages.
  Those pages get no new placements from tuned options (ADR-0029).

### Constraints that shape every part

* Java SE 25 (ADR-0022) with Spring Boot and Spring Modulith, Angular `22.3.2`
  with TypeScript (`ADR-0103`), PHP only in the add-on.
* No Python anywhere in repository code, containers, pipelines, or runtime
  services (narrow host-only operator exception for Google's official `gcloud`
  CLI and its self-contained `bundled-python3-unix` under
  `/srv/data/meanders/tools/google-cloud-sdk` per `ADR-0102`). WSL only as the
  backend of Docker Desktop on a Windows host that you choose (ADR-0023).
* Everything runs under the Dell memory cap (`resources.cap_gb`, [part 34](34-operating-profile-and-resource-budget.md)). Build caches, runtime data
  and temp files live on the second SSD, never on the OS drive (ADR-0013).
* Nothing is hardcoded. Every value that could change is a setting with a
  default, limits and a tooltip.
* Real site names, domains, hosts, audience countries and languages and the
  forum's topic list never enter the repository (ADR-0019). The repository
  holds placeholders such as `{SITE_DOMAIN}` and `{FORUM_ROOT}`.
* Trunk-based development with all mandatory core reviews (ten core adding
  `maintainability` in `GATE_VERSION` `0.7.0`–`0.9.0` per ADR-0095; eleven core
  adding `jit-tests` in `GATE_VERSION` `0.10.0` per ADR-0104) plus path-required
  domain reviews on every commit (part 17, ADR-0095, ADR-0104).

### Roles

| Role | Who | What they may do |
|---|---|---|
| Owner | You | Decide, approve, switch off for safety, accept or reject links |
| Build agents | Claude Code, Antigravity | Build Meanders from the specification. They never run the SEO autopilot, connect your SEO connectors or edit the live ledger |
| Runtime agent | Your Claude account | Uses the MCP toolkit to plan and write, within permission tiers (part 11) |
| Meanders | The system | Runs jobs, tunes itself inside the limits, and informs you after the fact (ADR-0020) |

## Alternatives considered

* **Release 1 as link suggestions first.** Faster to show value, but the
  foundations would be built under time pressure (ADR-0001).
* **Release 1 as ledger and plugin switch-over only.** Safe, but no new
  capability for a long time (ADR-0001).
* **Success measured by accept rate alone.** Easy to measure, but accepted
  links might not help readers or rankings. Accept rate stays a supporting
  measure.
* **Success measured by rank changes.** Rank is noisy and changes with
  updates. Clicks and impressions of treated pages against controls are more
  stable.

## Cross-cutting concerns

* **Security and privacy.** One owner, a home network, no inbound port from
  the internet (ADR-0004). Part 13 holds the threat models.
* **Testing.** Every capability above has acceptance tests in the tier that
  fits (part 15).
* **Observability.** Each success measure has a dashboard number with data
  lineage (gap 59, part 12).
* **Rollout.** Unfinished features stay hidden behind OpenFeature flags
  (default off) during `B1`–`B4` development and graduate before Release 1
  launch (part 17, part 32, ADR-0091).

## Open questions

Open questions: none. Resolved by ADR-0029.
