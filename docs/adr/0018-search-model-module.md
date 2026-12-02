# ADR-0018: Add the search-model module and new data sources

Status: Accepted for the module and the new sources. Part 21 is a draft. The Smile decision is conditional on resolving the licence question.
Date: 2026-12-01
Decided by: Owner (thulaen). Details in part 21 were drafted by an agent.

## Context

The owner asked for a module that learns how Google ranks
{FORUM_ROOT} only, using hundreds of variables, fully automatically.
It feeds the autotuner, the link ranking, the content methods and the MCP
toolkit, and it forecasts trends monthly. The owner also named new data
sources and libraries. Some of them go beyond the brief.

## Decision

1. Add a module named `search-model` (part 21 of the specification). This
   amends ADR-0005's list of sources (Search Console, GA4, the XenForo API and
   its own data) by adding the sources below.
2. Add these data sources: the Bing Webmaster API, PageSpeed Insights and
   CrUX, the Google Search Status incidents feed, and a crawl of the forum.
   Search Console, GA4 and XenForo link events remain. DataForSEO stays
   excluded (ADR-0005).
3. Use the Google Search Status incidents feed
   (`https://status.search.google.com/incidents.json`) to learn the dates of
   core and spam updates. An agent checked on 2026-12-01 that the feed is a
   JSON array of incidents with `begin`, `end` (absent or null while open),
   `external_desc` and `updates`. Its `begin` is not always the rollout start
   (part 21). Part 21 governs the update states (pre-announced, rolling out and
   complete) and how release is detected.
4. Libraries named by the owner: XGBoost4J, a LightGBM binding (challenger),
   Tribuo, Hipparchus, Tablesaw, JGraphT, ONNX Runtime Java and Smile.
5. Smile is allowed. The brief rejected Smile 3 and later because of its
   licence. The owner reversed that, so a licence risk applies
   (see Consequences).

## Alternatives considered

* Keeping Meanders to Search Console, GA4 and XenForo only (the brief). The
  owner wants prediction and reverse engineering of ranking behavior.
* Apache Commons Math with Tribuo and XGBoost4J instead of Smile (permissive
  licence). The owner chose to use Smile too.

## Consequences

* **Smile licence.** Smile is published under GPLv3 (agent's reading, to be
  verified from the project's licence file before first use). The Meanders
  repository is public and has no licence file. Publishing source that links
  Smile would require a GPL-compatible licence for the combined work. This is
  an open question in part 21: choose a licence, keep the repository private,
  or keep Smile out of the shipped build.
* **New sources.** Bing Webmaster, PageSpeed Insights, CrUX and the status
  feed need quotas, credentials and retention rules (part 5 and part 21).
* **Competitor tracking.** The owner's notes mention tracking competing top
  pages. Without a search results source (ADR-0005) Meanders has none, so
  part 21 leaves it out until the owner names a source.
* **Reverse engineering.** The module learns empirical patterns from the
  site's own data. It makes no claim about how Google works, and it never
  states that a patent is used (brief, methods section).
* **Memory.** Browser rendering for the crawl must stay inside the 12 GB
  cap, so it runs only on scheduled jobs.
