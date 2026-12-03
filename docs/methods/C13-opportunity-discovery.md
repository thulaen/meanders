# Family C13: opportunity discovery

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family finds what to write or support from first-party Search Console
data: building the candidate pool, skipping thin or spiking pages, assigning
pages to the four-tier ladder, filling daily slots by sweet spot, selecting
target searches for Support, Gap, and Expansion articles, and applying the
mixed-country locale rule.

Following the approved research order (Appendix A step 1), this file writes
design records for the eight ported owner-designed methods from the plugin:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 5, 7, 9.1, 9.4, 9.5, 14, and 15).

The remaining two methods (C13.9 and C13.10, covering expected-gain and
difficulty scoring) were researched in Appendix A step 6. They are
paper-inspired and implemented clean-room in Java. No method here is
proposed, and no weight applies to the eight rule methods.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C13 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Canonical URL normalization and choosing a page's best search (`autopilot.md` sections 3 and 9.1) | C14 |
| Cannibalization, duplication, and target-separation checks (`autopilot.md` sections 9.5 and 10) | C6 |
| Hard exclusions (forum index/tags, logins, YMYL, adult, crime, etc.) (`autopilot.md` section 9.2) | C17 |
| Short-lived article tagging that excludes pages from Expansion (`ranking-craft.md` section 11) | C12 (C12.3) |
| Topic-group rotation, page states (Active/Holding/Graduated/Retired), and indexing throttle (`autopilot.md` sections 6, 8, 9.3) | C19 |
| Link velocity limits (`autopilot.md` section 8) | L11 |
| Linked-page health check (`autopilot.md` section 11) | L17 |

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision. Here, "stricter" means requiring more
impressions, skipping more spikes, or filling fewer slots.

## Adaptations for Meanders

* **No DataForSEO or live web search (ADR-0005).** In `autopilot.md` section
  9.5, the plugin optionally uses DataForSEO `keyword_overview` to pick among
  3–5 candidates and uses live People Also Ask or related searches for Support
  fallbacks and Expansion targets. Meanders has no DataForSEO and no live web
  search. It uses its stored Search Console history (up to 16 months, with a
  90-day default window ending 3 days ago), its own site index, and any
  questions Claude submits through MCP tools. It never invents search volume
  or keyword difficulty.
* **Direct Search Console storage.** The plugin pulls via Windsor.ai (falling
  back to 28 days on trial limits). Meanders ingests Search Console directly
  via OAuth (part 5) and stores history locally from day one, so the 90-day
  window is always available once 90 days of history are stored (and labels
  shorter windows accurately during initial ramp-up, never scaling figures
  up).
* **Privacy (ADR-0019).** Examples use neutral topics. Audience countries and
  `{FORUM_ROOT}` live in settings, never in the repository.

## Weight balance (ADR-0017)

C13.1 to C13.8 are rules (`Weight: none (rule)`). The two researched methods C13.9 and C13.10 score how much a candidate is worth. The researched methods have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C13.9 | Expected clicks from click models | Paper-inspired (Chuklin et al. 2015) | 0.50 | 0.15 | 0.65 | 0.70 |
| C13.10 | Query difficulty prediction | Paper-inspired (Cronen-Townsend et al. 2002) | 0.50 | 0.15 | 0.65 | 0.70 |

## Methods

### C13.1 Candidate pool and thin-data skip

* **Origin:** owner-designed (port of `autopilot.md` sections 5, 9.1, and
  14 "Thin data").
* **What it does:** Queries stored Search Console data for pages under
  `{FORUM_ROOT}` over the configured date range (default 90 days ending 3
  days ago to respect Search Console data lag). Canonicalizes URLs via C14
  and skips any page whose total impressions in the range are below 20,
  because positions on thin data are too noisy to trust.
* **Source:** `autopilot.md` sections 5, 9.1, and 14.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `ledger.pull.days`, `guard.fresh.gsc_lag_days`, and
  `ledger.candidate.min_impressions` (owned by part 9 and indexed in part 27;
  ADR-0090). Longer lags and higher impression floors are stricter.
* **Weight:** none (rule).
* **Tests:** a page with 19 impressions is skipped. A page with 20
  impressions enters the pool. Data from the last 2 days is excluded by the
  3-day lag.

### C13.2 Spike skip

* **Origin:** owner-designed (port of `autopilot.md` section 14, "Seasonal or
  news spikes").
* **What it does:** Checks whether a candidate page's impressions in the
  window come mostly (more than 50%) from the last 7 days of the range. If
  so, flags the page as a spike and skips it as a Support target (tiers 1 and
  2), so short-lived news or seasonal bursts do not trigger evergreen support
  articles.
* **Source:** `autopilot.md` section 14.
* **Clean-room note:** Not applicable.
* **Settings:** `opportunity.spike_recent_days` (default 7, limits 7 to 14),
  `opportunity.spike_max_share` (default 0.50, limits 0.30 to 0.50; a lower
  ceiling skips more spikes).
* **Weight:** none (rule).
* **Tests:** a page with 60% of its 90-day impressions in the last 7 days is
  skipped as a Support target. A page with 20% in the last 7 days passes.

### C13.3 Four-tier ladder classification

* **Origin:** owner-designed (port of `autopilot.md` sections 7 and 14
  "Rankings move between runs").
* **What it does:** Classifies each eligible candidate page fresh on every
  run (after C17 exclusions, C19 page-state checks, L11 velocity checks, and
  L17 health checks) into the four-tier ladder using its best search (C14):
  * **Tier 1 (Support):** best search average position in 8 to 30.
  * **Tier 2 (Support, weaker):** best search average position in 31 to 50
    (labeled `"tier 2: weaker signal"`).
  * **Tier 3 (Gap):** a Search Console query with impressions where the shown
    page is a poor match and no site page answers it, paired with the
    best-ranking `{FORUM_ROOT}` page (top 20) for the parent term.
  * **Tier 4 (Expansion):** best search average position in 1 to 7, excluding
    any page tagged `short_lived` by C12.3.
* **Source:** `autopilot.md` sections 7 and 14.
* **Clean-room note:** Not applicable.
* **Settings:** `opportunity.tier1_min_pos` (default 8, limits 8 to 10),
  `opportunity.tier1_max_pos` (default 30, limits 20 to 30),
  `opportunity.tier2_max_pos` (default 50, limits 35 to 50),
  `opportunity.tier3_parent_max_pos` (default 20, limits 10 to 20),
  `opportunity.tier4_max_pos` (default 7, limits 1 to 7).
* **Weight:** none (rule).
* **Tests:** a page at position 12 is Tier 1. A page at position 35 is Tier
  2 with the weaker-signal label. A top-5 page tagged `short_lived` is
  excluded from Tier 4.

### C13.4 Sweet-spot slot filling

* **Origin:** owner-designed (port of `autopilot.md` sections 7, 9.4, 14
  "Pool runs dry", and 15).
* **What it does:** Fills up to 4 slots per run (or at most 2 when C19 sets
  the run to throttled) in strict tier order: a lower tier is used only when
  higher tiers cannot fill remaining slots. Within a tier, it selects the
  eligible page from the next topic group in C19's rotation that is closest
  to the tier's sweet spot:
  * Tier 1: position nearest 8;
  * Tier 2: position nearest 31;
  * Tier 3: most impressions at poor match;
  * Tier 4: position nearest 1.
  It never ranks by impressions or clicks alone, and never relaxes
  cannibalization, link, or topic-group rules to fill a slot. When fewer than
  the target slots can be filled, it reports the empty tiers and the earliest
  date a page comes off spacing or hold.
* **Source:** `autopilot.md` sections 7, 9.4, 14, and 15.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.tier.t1_pos`, `ledger.tier.t2_pos`,
  `ledger.tier.t4_pos`, `ledger.run.max_articles`, and
  `ledger.throttle.max_articles` (owned by part 9 and indexed in part 27;
  ADR-0090). Fewer articles per run is stricter.
* **Weight:** none (rule).
* **Tests:** when 4 Tier 1 pages exist across 4 topic groups, all 4 slots are
  Tier 1 and no Tier 2 page is used. Within Tier 1, a page at position 9
  beats a page at position 25 even if the position-25 page has more
  impressions. When only 2 eligible pages exist, 2 slots are returned with
  empty-tier reasons.

### C13.5 Support target-search selection (tiers 1–2)

* **Origin:** owner-designed (port of `autopilot.md` section 9.5, "Support",
  adapted per ADR-0005).
* **What it does:** For a chosen Tier 1 or Tier 2 linked page, pulls its
  page-level Search Console queries and selects a candidate that is narrower
  than the page's main topic, ranks worse than position 20, and is only
  mentioned rather than answered by the linked page. The candidate must have
  a single intent distinct from the linked page's intent (never a beginner
  overview of the same subject) and must pass C6 (not the linked page's own
  searches or close variants, and not covered elsewhere). When no page-level
  query qualifies, it accepts narrower related Search Console queries or
  questions submitted by Claude.
* **Source:** `autopilot.md` section 9.5.
* **Clean-room note:** Not applicable.
* **Settings:** `opportunity.support_query_min_pos` (default 20, limits 20 to
  40).
* **Weight:** none (rule).
* **Tests:** a narrow sub-question at position 28 that passes C6 is selected.
  A close variant of the linked page's best search is rejected.

### C13.6 Gap target-search and parent-page selection (tier 3)

* **Origin:** owner-designed (port of `autopilot.md` sections 7 and 9.5,
  "Gap").
* **What it does:** Identifies Search Console queries where the site receives
  impressions but the shown page is a poor match and no page on the site
  answers the query (verified via C6). Sets that query as the article's
  target search and selects the best-ranking `{FORUM_ROOT}` page (top 20) for
  the gap topic's parent term as the linked page.
* **Source:** `autopilot.md` sections 7 and 9.5.
* **Clean-room note:** Not applicable.
* **Settings:** uses `opportunity.tier3_parent_max_pos` (default 20, limits
  10 to 20).
* **Weight:** none (rule).
* **Tests:** a poorly matched query with no site coverage and a top-15 parent
  page produces a valid Tier 3 candidate. If no parent page ranks in the top
  20, the gap candidate is skipped.

### C13.7 Expansion target-search selection (tier 4)

* **Origin:** owner-designed (port of `autopilot.md` sections 7 and 9.5,
  "Expansion", adapted per ADR-0005).
* **What it does:** For a Tier 4 winner (ranking in top 7 and not tagged
  `short_lived` by C12.3), selects an adjacent question one step away in
  intent that no page on the site covers (verified via C6). Because Meanders
  has no live People Also Ask scraping, adjacent candidates come from Search
  Console related-query clusters, forum unanswered questions (C15), or
  questions submitted by Claude.
* **Source:** `autopilot.md` sections 7 and 9.5.
* **Clean-room note:** Not applicable.
* **Settings:** none beyond C13.3 and C6.
* **Weight:** none (rule).
* **Tests:** an adjacent uncovered question for a top-5 evergreen page passes
  C6 and becomes a Tier 4 candidate. A covered question is rejected.

### C13.8 Mixed-country locale rule

* **Origin:** owner-designed (port of `autopilot.md` section 14, "Mixed
  countries").
* **What it does:** Inspects the Search Console country breakdown for the
  chosen target search. If more than 50% of its impressions come from one
  country, sets the article's locale hint to that country's spelling,
  currency, and examples (for example UK spelling for audience countries that
  use it) unless the owner overrides it. Otherwise, uses the default locale
  from settings.
* **Source:** `autopilot.md` section 14.
* **Clean-room note:** Not applicable.
* **Settings:** `opportunity.mixed_country_threshold` (default 0.50, limits
  0.50 to 0.80).
* **Weight:** none (rule).
* **Tests:** a target search with 65% of impressions from one country sets
  that country's locale hint. A 40%/35%/25% split falls back to the default
  locale.

### C13.9 Expected clicks from click models

* **Origin:** paper-inspired.
* **What it does:** Estimates how many clicks a page would get at a better position, using a model of how searchers look at and click results. A candidate where the model expects a large gain is worth more.
* **Sources:** Aleksandr Chuklin, Ilya Markov and Maarten de Rijke, *Click Models for Web Search*, Morgan & Claypool, Synthesis Lectures on Information Concepts, Retrieval, and Services, 2015 ([DOI](https://doi.org/10.2200/S00654ED1V01Y201507ICR043)).
* **Clean-room note:** The published idea is a family of models of user browsing and clicking. Meanders uses its own position curve fitted to Search Console data (shared with C18.7) and does not use the book's code.
* **Settings:** `opp.clicks.min_impressions` (default 100 over 28 days, limits 20 to 5,000).
* **Weight:** start 0.50, floor 0.15, ceiling 0.65, share cap 0.70.
* **Tests:** a query at position 8 with high impressions gets a larger expected gain than one at position 2; fewer impressions than the minimum returns "not enough data".
* **Verified:** 2026-12-02.

### C13.10 Query difficulty prediction

* **Origin:** paper-inspired.
* **What it does:** Predicts how hard a target search is to win before writing, from how focused the results language is, so very hard searches are tried later.
* **Sources:** Steve Cronen-Townsend, Yun Zhou and W. Bruce Croft, "Predicting query performance", *Proceedings of SIGIR 2002*, pages 299 to 306 ([DOI](https://doi.org/10.1145/564376.564429)).
* **Clean-room note:** The published idea is a clarity score from how far the results language differs from the collection language. Meanders computes it over its own index and Search Console data, with no live results (ADR-0005).
* **Settings:** `opp.difficulty.hard_above` (default 0.7, limits 0.4 to 0.95).
* **Weight:** start 0.50, floor 0.15, ceiling 0.65, share cap 0.70.
* **Tests:** a vague query scores harder than a focused one; a query with no data is marked unknown.
* **Verified:** 2026-12-02.


## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c13.<number>` (for example
  `methods.c13.4`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of candidates evaluated, skipped (by reason), and
  selected per tier.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve the eight ported methods (C13.1 to C13.8)
   and the two researched methods (C13.9 and C13.10) with their starting
   weights? Recommendation: approve them.
