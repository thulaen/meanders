# Context, goals and non-goals

Status: Approved by the owner on 2026-12-02
Part: 1 of the Meanders specification
Related: [ADR-0001](../adr/0001-first-release-scope.md),
[ADR-0005](../adr/0005-no-dataforseo-in-meanders.md),
[ADR-0006](../adr/0006-meanders-never-publishes.md),
[ADR-0018](../adr/0018-search-model-module.md),
[ADR-0020](../adr/0020-search-model-decisions.md),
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

## Design

### Scope by phase (ADR-0001)

Release 1 is Phase 1 only. Later phases follow in order.

| Phase | Name | What it holds | Release |
|---|---|---|---|
| 1 | Foundation and insight | Settings and profiles, storage, XenForo and Google ingestion, embeddings and search, the ledger, the MCP toolkit, dashboard basics, the quality gates and the GA4 tagging convention | Release 1 |
| 2 | Internal links | Link suggestions, the XenForo add-on, decision feedback and the link methods that do not depend on a learned ranker, as the owner orders them | Release 2 |
| 3 | Ranking and tuning | The ranker, the autotuner, the methods engines for all 450 methods, the search model's forecasting, shadow mode and the ranking gates | Release 3 |

The GA4 custom event and the link tagging convention are defined in Phase 1,
so the Phase 2 add-on tags every link it places from its first release and
GA4 history starts with the first placed link (ADR-0001).

The step A to D phasing of the search model in part 21 (ADR-0020) fits inside
these phases. Recording of Search Console, GA4 and crawl history starts in
Phase 1, because the models can only learn from recorded history.

### What release 1 delivers

Release 1 replaces the parts of the plugin that depend on chat tools.

| Capability | What it replaces | Where specified |
|---|---|---|
| Ledger and duplicate checks through MCP | The Claude Sheet and browser forum search | Parts 9 and 11 |
| Candidate lists from Search Console data | Windsor.ai connector | Parts 5 and 9 |
| Semantic search over the whole forum | Browser forum search | Part 6 |
| Dashboard with overview, pages, topic groups, opportunities, runs, health and settings | None | Part 12 |
| Settings with limits, tooltips, versions and rollback | Plugin prompt edits | Parts 3 and 11 |
| Recording of all outcome data from day one | Nothing | Parts 5 and 21 |

Link suggestions, the add-on and the ranker wait for later phases. The
ranking gates of ADR-0003 do not apply to release 1, because no ranking model
exists yet. The performance and security gates of ADR-0002 apply to every
release.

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
* **Release 1 acceptance.** Release 1 does not yet move rankings. It is
  accepted when the plugin runs on Meanders' ledger and duplicate checks
  without the Claude Sheet, the dashboard shows data with lineage, and all
  tier 4 gates that apply to release 1 pass.
* **Holdout.** M4.10 keeps a fixed share of pages untouched, so lift always
  has a control. The share is the setting `holdout.share_pct`, with a default of 5 percent of pages.
  Those pages get no new placements from tuned options (ADR-0029).

### Constraints that shape every part

* Java SE 25 (ADR-0022) with Spring Boot and Spring Modulith, React with
  TypeScript, PHP only in the add-on.
* No Python anywhere. WSL only as the backend of Docker Desktop on a Windows
  host that you choose (ADR-0023).
* Everything runs under the Dell memory cap (`resources.cap_gb`, [part 34](34-operating-profile-and-resource-budget.md)). Build caches, runtime data
  and temp files live on the second SSD, never on the OS drive (ADR-0013).
* Nothing is hardcoded. Every value that could change is a setting with a
  default, limits and a tooltip.
* Real site names, domains, hosts, audience countries and languages and the
  forum's topic list never enter the repository (ADR-0019). The repository
  holds placeholders such as `{SITE_DOMAIN}` and `{FORUM_ROOT}`.
* Trunk-based development with nine reviews on every commit (part 17).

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
* **Rollout.** Phases ship behind feature flags (OpenFeature). Unfinished
  features stay hidden (part 17).

## Open questions

Open questions: none. Resolved by ADR-0029.
