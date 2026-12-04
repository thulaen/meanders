# Family C6: cannibalization and duplication detection

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0096)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

Cannibalization happens when two pages on the same site compete for the same
search. Duplication happens when a new page repeats an old one. Meanders uses
this family to refuse a target search that the site already covers, to find
existing competition between pages, and to separate a supporting article from
the page it supports.

The family has nine methods that port rules from the owner's plugin:
[autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
(sections 2, 3, 4, 5, 6, 7, 9.2, 9.5, 10, 11, 12, 13 and 14) and
[v3-prompt.md](../../reference/plugin/skills/seo-cluster/references/v3-prompt.md)
(sections 1 to 4: the plan steps, the cannibalization test and the keyword
filter). A tenth method, C6.10, was proposed by an agent and approved in ADR-0029. It
is researched (source: Friedman 2001) and counts as an approved
method. The family has ten approved methods.

Following the approved order (Appendix A), the design records here are for the
ported members. C6.10 has a researched record, approved in ADR-0029.

## Related plugin rules owned by other families

These rules sit next to the checks in this family. Each has another owner, so
this family doesn't repeat them.

| Plugin rule | Owner |
|---|---|
| At most one article per topic group per run (section 9.3) | C19 |
| The conditions for support, gap and expansion articles, such as "no page on the site covers it" (section 9.5) | C13, which uses the checks in this family |
| Continuing a lost plan without a new plan, picking up planned rows under 48 hours old (section 14) | C19 |
| The anchor never matches or paraphrases the article's own target search, and never links to a competing page (section 11) | L9 and L15 |
| The pool filters for intent, brand names, grammar and coverage (`v3-prompt.md` section 4.2) | C10 and C13 |
| Choosing a page's best search, the page-state rules and the handling of deleted or merged pages (sections 9.1 and 14) | C13 and C14 for best search, L17 for deleted or merged pages |

## Fail-closed rule

If the ledger or the Search Console data is unavailable, the checks stop and
say so. They never proceed without them. The plugin has the same rule ("never
run without it, since that is what causes repeats"). The ledger's concurrency
rules (re-read before writing, skip a search another run took) belong to
family C19, which owns the ledger.

The checks also stop in these cases, which the plugin shares: the Search
Console quota or trial has run out, or only stale data from an earlier run is
available (the plugin says never to run on stale pulls). A stopped check never
counts as passed. There is one narrow exception, and it covers only C6.4. If
the outside-forum check can't be completed, the owner's explicit approval can
let a target go ahead (see C6.4 and C6.9). No approval path exists for the
other stops. A missing or unreadable ledger, missing Search Console data,
exhausted quota, stale data and an unavailable site index (C6.3) always stop
the checks.

One stop is stricter than the plugin. When the site index (C6.3) is
unavailable, the plugin degrades to a `site:` web search and says in the plan
that forum search was skipped. Meanders has no web search, so it stops
instead. The same applies in cluster-planning mode, where the plugin says the
site search was skipped when no browser is available.

"Stale" means data that was not read in the current run. Meanders reads the
stored Search Console history fresh for each run, and it stops if the last
successful ingest is older than `ingest.max_age_hours` (an ingestion setting
in part 5, a forward reference). A shorter limit is stricter. Part 5 must set a
default and a ceiling for it, and this family requires both.

The plugin's rules about never reading the sitemap and never filling in
figures while a data pull is pending don't apply to Meanders. It reads its own
stored data and has no sitemap step.

Meanders returns the results of the checks (which ran and what each found) as
data. The plan and the check-block lines that report them are written by
Claude and belong to part 9.

## How the methods fit together

The plugin runs the checks cheapest first and stops as soon as the answer is
clear. Meanders keeps that order for the gate decision. The soft competition
score below is separate. It is computed for page pairs from stored evidence
and doesn't need the gate checks to run to the end.

1. C6.1 checks the **ledger**.
2. C6.2 checks **Search Console** data.
3. C6.3 searches the **site index**.
4. C6.4 checks **coverage outside the forum**.

C6.5 is the shared **close-variant matcher** that the other checks use. C6.6
keeps an article away from the linked page's own searches. C6.7 finds
**existing competition** between pages. C6.8 checks **overlap** with the linked
page and with recent articles. C6.9 decides what happens after a failed check.

The plugin also has a linking guardrail: never link to a page that competes
with the article (section 11). Family L15 owns that rule, and the competition
score below never softens it.

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision. Here, "stricter" means that the same checks
mark at least as many targets as taken. A setting that only changes how much
effort is spent (such as the number of retries) can't let a taken search
through, because every try is a full re-check.

Where a number is a Meanders choice and not a plugin rule, the record says so.
Such a number may only make the check refuse more, never less.

## Adaptations for Meanders

* The plugin reads the ledger from a sheet. Meanders reads it from its own
  database. The plugin reads only the last 120 days of ledger rows for
  planning, and reads older rows in blocks for the duplicate check (section 14,
  "Ledger grows large"). Meanders reads the whole ledger for the duplicate
  check, which is stricter than the plugin's rule (the plugin reads older rows
  only in blocks for the topic group in question).
* The plugin pulls Search Console data through a connector. Meanders reads its
  stored Search Console history, which it keeps forever. Data ends 3 days back.
  The checks use a lookback of 90 days. The lookback is an ingestion setting
  defined in part 5 (a forward reference, as that part is not written yet),
  and this family requires a minimum of 90 days. The plugin
  falls back to 28 days only when the connector's plan limits history, and
  Meanders has no such limit, so the fallback applies only if a data provider
  genuinely limits history, never by configuration. A 28-day range is looser
  than 90 days, because fewer impressions accumulate. The plugin keeps the
  20-impression threshold unscaled and never scales 28-day figures up.
* The plugin searches the forum in a browser and searches the web with
  `site:`. Meanders searches its own index (C6.3) and has no live web search
  (Appendix A: live-results steps are adapted or dropped). C6.4 describes how
  the outside-forum check works instead.
* Every URL is normalized to its canonical form before any comparison
  (method C14 in the catalog).

## Composite competition score

The checks are hard gates: if any check says a search is taken, the target is
refused. In addition, two methods (C6.5 and C6.7), and C6.10 once
it exists, produce a soft ranking score for how
strongly two pages compete. Planning and link ranking read it. The score
never overrides a gate.

| Component | Method | Starting weight | Floor | Ceiling and share cap |
|---|---|---|---|---|
| Search Console overlap | C6.7 | 0.50 | 0.30 | 0.70 |
| Query-variant overlap | C6.5 | 0.35 | 0.15 | 0.50 |
| Learned competition score | C6.10 | 0.15 | 0.05 | 0.30 |

Weights are normalized to sum to 1 after each change. The normalization is a
projection that respects every floor and ceiling. Because the weights sum to
1, a ceiling and a share cap are the same number. The catalog-wide share cap
is set separately (ADR-0017, M1.1).

**What each component measures for a page pair.** Both components give one
number from 0 to 1 for a pair of pages A and B, over the lookback. Write
`imp_A(q)` for the impressions that page A gets for a search q, and take each
page's top `score.top_n` searches by impressions (default 50, limits 20 to
200; ties at the cutoff are broken by the search text), keeping only
searches with at least `score.min_query_impressions` (default 5, limits 1 to
20). Let `T_A` and `T_B` be the total impressions of
those searches, and `D` the smaller of the two.

1. **Exact matches.** For each search that both pages have, add the smaller of
   its two impression counts. This sum, divided by `D`, is the **Search
   Console overlap** (the C6.7 component).
2. **Variant matches.** Among the searches left over, pair a search of A with a
   search of B when they are close variants (C6.5, using
   `variants.min_similarity`). Each search is used in at most one pair. Pairs
   are chosen greedily from the most similar down (similarity rounded to 4
   decimal places), and ties are broken by the pair's larger impression
   count, then by
   the search texts in canonical-URL page order, so the result is
   deterministic.
   Add the smaller impression count of each pair. This sum, divided by `D`, is
   the **query-variant overlap** (the C6.5 component).

Because each search is used at most once, the two sums together can't exceed
`D`, so each component is between 0 and 1 and the same impressions are never
counted twice. The similarity used for pairing must be symmetric, and the score
is computed once for each unordered pair of pages, with the pages ordered by
canonical URL.

If `D` is 0, or smaller than `score.min_total_impressions` (default 20, limits
10 to 200), both components are reported as "insufficient data", which is not
the same as "no overlap". This is the normal case for a new page. Nothing may
read "insufficient data" as 0.

**The composite is a ranking signal, not a 0-to-1 probability.** It is the
weighted sum of the two components, plus the C6.10 term once it exists. Because
the two weights sum to 1 and the components together can't exceed 1, two pages
with identical searches score about the larger of the two weights, not 1. The
range therefore depends on the weights, which the autotuner moves. No consumer
may set a fixed cut-off on the composite. Consumers rank page pairs, or use
percentiles of the current scores.

When one component has insufficient data and another has data, the composite
is built from the components that have data, with their weights scaled to sum
to 1 inside their floors and ceilings. The two Search Console components (C6.5
and C6.7) always have data together, because both depend on the same `D`, and
the two-component case always has a solution: the floors sum to 0.45 and the
ceilings to 1.20. If neither has data and C6.10 is not built, the composite is
reported as "insufficient data".

Once C6.10 is built, a new page pair that has no Search Console data is scored
by the C6.10 value alone. That score is flagged "new pair, C6.10 only". It is
not scaled or mixed with the other components, so no band is broken. It is
ranked only among other C6.10-only pairs and is reported separately from the
full composites. If C6.10 also has insufficient data, the pair is reported as
"insufficient data".

The parameters above belong to the soft score only, and no gate reads them.
Page-text similarity from family C7 is not part of this composite. It feeds the
overlap guard (C6.8) and C6.10. Recalibrating
`variants.min_similarity` for the gate also shifts the soft score, and the
score is recomputed when that happens.

**The starting weights are proposals.** C6.10 is approved (ADR-0029) with a source (Friedman 2001) but is not
built. An unbuilt method contributes nothing, so until C6.10 is
built the composite uses the other two weights scaled to sum to 1 (0.59 and
0.41, rounded). When C6.10 is built, it enters at its starting weight and the
other two scale down to make room. If the owner rejects C6.10, its row is
removed and the scaled weights stay.

**What the weights apply to.** C6.5 and C6.7 are also gates. Their weights
belong only to the soft score. The gate thresholds are the plugin's, or the
recorded calibrated ones where this file says a number is a Meanders choice,
and the autotuner can't change them. The tuner adjusts the weights to agree
with later outcomes, such as pages that the score flagged as competing and
that later lost clicks to each other. The score ranks page pairs, including
pairs the gates already flagged, because those are the pairs that planning and
link ranking care about most. The link ranking reads it so that it never
suggests a link that makes two competing pages compete harder (family L15 owns
that rule). L15 must also use the gate evidence (C6.1 to C6.8), because the
score can only add pairs to what the gates found, never remove one.

Reasons for the starting values (all are proposals, because no outcome data
exists yet):

* **C6.7 leads.** Real impressions for the same search on two pages are direct
  evidence of competition, and the plugin already relies on it.
* **C6.5 follows.** It catches overlap between searches that are variants of
  each other, which exact matching misses, but it can be wrong about intent.
* **C6.10 starts smallest.** It is approved and has no training data.
* **Floors above zero.** No method is switched off or set to zero (ADR-0017).

## Methods

### C6.1 Ledger duplicate check

* **Origin:** owner-designed (port of `autopilot.md` section 10, step 0).
* **What it does:** Asks whether the target search, or a close variant (C6.5),
  is already in the ledger as the target search or title of an earlier
  article. If it is, and that article's status is anything other than "Not
  found", the search is taken. The plugin says a "Not found" article frees its
  target search again but still counts toward its linked page's link limits
  for 30 days. It also says an "Expired plan" row frees its target search and
  stops counting toward link limits (section 6). Step 0 names only "Not
  found". This record applies both statuses, because section 6 states that
  expired plans free their searches. A "Planned" row stays taken for its first
  48 hours, and a "Not indexed" row stays taken. Open question 1 asks the
  owner to confirm this reading.
* **Run-date rule:** C6.1 judges a "Planned" row by its run date, so a row older
  than 48 hours is treated as "Expired plan" even if its status has not been
  updated yet. Plugin section 14 says planned but unwritten articles are free
  for the next run after an interrupted run, while section 6 keeps them for 48
  hours. This record follows section 6, which is stricter (open question 6).
* **Own row:** C6.1 ignores the ledger row that was written for the article
  being checked. The plugin writes a "Planned" row at approval, so a re-check
  after approval, a late-approval re-check and a continued lost plan must
  compare only against other rows. The own row is identified by the article id
  assigned at approval, never by matching the target search.
* **Rows that free a search:** A row with the status "Expired plan" never
  produced an article. A row with the status "Not found" was written but never
  found published after 42 days, so section 6 frees its target search. Neither
  is taken. A "Written" row older than 42 days that is still not updated to
  "Not found" is judged by its run date in the same way, and family C19 owns
  the status update.
* **Source:** the plugin's `autopilot.md`, sections 6 and 10.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. The statuses that free a search are fixed.
* **Weight:** none (rule).
* **Tests:** a search in the ledger as "Written" is taken. A variant of it is
  taken. A search in the ledger as "Not found" or "Expired plan" is free. A
  "Planned" row younger than 48 hours is taken, and an older one has become
  "Expired plan" and is free. A "Not indexed" row is taken.

### C6.2 Search Console competition check

* **Origin:** owner-designed (port of section 10, step 1).
* **What it does:** Asks whether any page other than the linked page already
  gets enough impressions for the search, or a close variant, at a good
  enough position. The plugin's values are 20 or more impressions at a
  position better than 20. If one does, the search is taken. Pages are
  compared by canonical URL. A page can have several URL variants. Their
  impressions are added up, and the page's position is the
  impression-weighted average of those variants (section 3). The impressions
  for a search and its close variants are also summed for the page, as in C6.7.
  When history is limited and the range falls back to 28 days, the
  20-impression threshold stays unscaled (section 5: never scale 28-day
  figures up).
* **Source:** the plugin's `autopilot.md`, sections 3, 5 and 10.
* **Clean-room note:** Not applicable.
* **Settings:** `competition.min_impressions` (default 20, limits 5 to 20, so
  it can be stricter but never looser), `competition.max_position` (default
  20, limits 20 to 50, for the same reason).
* **Weight:** none (rule). Its evidence feeds C6.7.
* **Tests:** a page with 20 impressions at position 19 makes the search taken.
  A page with 19 impressions does not. Variants of one URL are added up first,
  and the weighted position decides the position test. The threshold is the
  same in the 28-day fallback range.

### C6.3 Site index search

* **Origin:** owner-designed (port of section 10, step 2).
* **What it does:** Searches the site for the core term and one or two close
  variants, and scans the titles. The plugin does this in a browser. Meanders
  runs a hybrid keyword and meaning search over its own index. It scans every
  hit above a relevance floor, with no cap on the number of titles, so a page
  that a plain forum search would rank poorly is still found. A page that
  answers the same question makes the search taken. When a title can't settle
  the question, only the first post of the page is read, as in the plugin.
  This also covers the part
  of the plugin's outside-forum step that catches "threads the forum search
  ranks poorly".
* **Source:** the plugin's `autopilot.md`, sections 4 and 10. The relevance
  floor is a Meanders choice and not a plugin rule.
* **Clean-room note:** Not applicable.
* **Settings:** `siteindex.variant_count` (default 2, limits 2 to 5, so the
  search covers at least the plugin's two variants),
  `siteindex.min_relevance` (provisional default 0.45, limits 0.20 to 0.45;
  calibrated on fixtures before launch, never raised above its calibrated
  ceiling so a lower floor scans more and is stricter, while the 0.20 floor
  keeps scans affordable; Gap 245 / ADR-0097).
* **Weight:** none (rule).
* **Tests:** a page whose title answers the question is found for a reworded
  query. A page that ranks low for the plain query but still clears the floor
  is found. The plugin's forum search limits and waiting rules don't apply,
  because Meanders searches its own index.

### C6.4 Coverage outside the forum

* **Origin:** owner-designed (port of section 10, step 3).
* **What it does:** Catches existing pages outside the forum root. The plugin
  uses a `site:` web search. Meanders has no live web search, so it checks the
  index of the owner's other hosts ({OTHER_OWNED_HOSTS}) and of the site's own
  pages outside the forum root, if those pages are
  ingested, and it accepts search results that Claude runs and submits through
  the MCP tools. A submission must record the search that was run. A
  submission with no hits counts as completed only when it records that query.
  Pages outside the forum root count as existing coverage for
  this check, but are never link targets (link scope rule in the plugin's
  section 2).
  The step runs whenever the earlier checks haven't already found the search
  taken, as in the plugin's cheapest-first order. If there is no outside index
  and Claude submits no results, the check can't be completed. The plan then
  carries the warning "coverage outside the forum not verified", and the
  check counts as not passed. Nothing proceeds automatically. Only the owner's
  approval lets the target go ahead, and without it C6.9 drops the target. In
  release 1 the other hosts are proposed not to be ingested (open question 2),
  so this check depends on Claude's submitted results. It is weaker than the
  plugin's live search until the other hosts are ingested.
* **Source:** the plugin's `autopilot.md`, sections 2 and 10 (step 3).
* **Clean-room note:** Not applicable.
* **Settings:** none. The step can't be turned off or skipped silently.
* **Weight:** none (rule).
* **Tests:** a page on another owned host makes a search taken. When no
  outside index exists and Claude submits no results, the plan carries the
  warning and the check does not pass.

### C6.5 Close-variant matcher

* **Origin:** owner-designed (port of the rule in sections 9.5 and 10, and of
  the near-duplicate keyword filter in `v3-prompt.md` section 4.2).
* **What it does:** Decides whether two searches are variants of one search.
  The plugin lists the kinds of variants: plural, word order, a synonym, the
  same question reworded, and with or without a model number or year. The
  keyword filter adds the stopword variant (a variant that differs only by
  small connecting words). The matcher compares the wording after cleaning
  (the natural keyword rules) and the meaning (embedding similarity), and
  returns a similarity from 0 to 1. Two searches are close variants when the
  similarity reaches a threshold.
  The matcher also owns the plugin's near-duplicate filter on a keyword pool.
  When a candidate is a near-duplicate of a kept keyword, it is dropped, and
  the version with more Search Console impressions is kept. The plugin keeps
  the version with the higher search volume, but Meanders has no volume source
  (ADR-0005), so impressions replace it. A keyword that adds a distinct
  sub-topic beats a higher-impression near-duplicate. The other pool filters
  of that plugin section (different intent, brand names, grammar, coverage)
  belong to the keyword families (C10 and C13).
* **Source:** the plugin's `autopilot.md`, sections 9.5 and 10,
  `v3-prompt.md`, section 4.2, and `natural-keywords.md` for the cleaning
  rules.
* **Clean-room note:** Not applicable. The threshold is a calibrated value,
  not a rule from the plugin.
* **Settings:** `variants.min_similarity` (provisional default 0.78, limits
  0.50 to 0.78; calibrated once on fixtures of the plugin's listed variant
  kinds and recorded in `contracts/methods/settings.yaml`, Gap 245 / ADR-0097;
  a later recalibration may only lower it and never below 0.50 so the matcher
  can't refuse almost everything). If calibration lands below 0.50, the
  calibration is rejected and redone. A lower value matches more variants and
  is stricter. It also makes the keyword-pool near-duplicate filter drop more
  keywords, which the sub-topic rule limits.
* **Boundary with family C7:** C7 measures similarity between texts. C6.5 uses
  that similarity for meaning, adds the plugin's wording cleaning, and sets the
  variant threshold for searches.
* **Weight:** starting 0.35, floor 0.15, ceiling and share cap 0.50 in the
  composite score, where it supplies the query-variant overlap between two
  pages (see the composite section).
* **Tests:** a fixture set holds one pair for each listed variant kind,
  including the stopword variant, and every pair matches. Pairs with
  different intents don't match. A value above the recorded default is
  rejected. A keyword that adds a distinct sub-topic is kept over a
  higher-impression near-duplicate. Among two near-duplicate keywords, the one
  with more impressions
  is kept.

### C6.6 Target separation

* **Origin:** owner-designed (port of section 9.5 and the check-block line).
* **What it does:** Keeps an article's target search away from the linked
  page's own searches. The linked page's best search and every close variant
  (C6.5) belong to the linked page, and an article never targets them. For
  intent separation, C6.6 calls C5.9 to verify that the target search has a
  single intent that differs from the linked page's intent (a beginner
  overview of the same subject competes with the linked page). The plugin also keeps the linked page's own searches out
  of the keyword pool (section 13). Meanders returns the linked page's own
  searches through an MCP tool, so Claude can exclude them when it plans
  keywords. In cluster-planning mode, no query that the pillar page already
  ranks for may be a node's primary or secondary target keyword. Such a query
  may still appear incidentally in the text. The plugin takes the list from a
  paid keyword service, which Meanders does not use (ADR-0005). Meanders takes
  it from the pillar's Search Console queries. That list is weaker, because
  Search Console shows only queries that earned impressions and anonymizes
  some of them. "Ranks for" means any query with at least 1 impression in the
  lookback (the threshold is fixed at 1, so a floor can't quietly shrink the
  list). The "single intent" of a target search is judged from the query wording
  and the page content, because Meanders has no results page to read. The
  plan labels it "judged" and never presents it as measured.
* **Source:** the plugin's `autopilot.md`, sections 9.5 and 13, and
  `v3-prompt.md`, section 3 (step 2) and section 4.2.
* **Clean-room note:** Not applicable.
* **Settings:** none. The rule is fixed.
* **Weight:** none (rule).
* **Tests:** a target that is a plural of the linked page's best search is
  refused. A target with a different single intent is accepted. In
  cluster-planning mode, a query the pillar already ranks for is refused as a
  node's primary or secondary target keyword, and is allowed to appear
  incidentally in the text.

### C6.7 Existing cannibalization detector

* **Origin:** owner-designed (port of section 9.2, last bullet).
* **What it does:** Finds searches where two or more site pages each get 20 or
  more impressions, for example several threads splitting one name or event.
  Neither page is a target for that search. The count of pages and their
  impressions also feed the composite competition score. A search counts as
  the same search when it is identical or a close variant (C6.5), which is
  stricter than the plugin's wording and is flagged as such. Only pages inside
  the forum root are counted, as in the plugin's Search Console pull. The
  20-impression threshold applies to a page's impressions summed over the
  search and all searches within `variants.min_similarity` of it, with each
  search counted once per page. Each search is tried in turn as the anchor, and
  the pair is flagged when, for some anchor, at least `existing.min_pages` pages
  each reach the threshold, which is the stricter reading. Under ADR-0096
  (Gap 127), C6.7 distinguishes healthy multi-thread SERP packs (where two
  complementary threads co-rank stably over the lookback without rank-flipping
  or CTR erosion) from true flip-flop cannibalization (where two threads trade
  positions inversely week-over-week while aggregate clicks stagnate), tagging
  stable co-ranking packs as `CO_RANKING_PACK` so L15 and planning do not
  mistakenly suppress healthy double-listing forum results while still refusing
  flip-flop competition.
* **Source:** the plugin's `autopilot.md`, section 9.2.
* **Clean-room note:** Not applicable.
* **Settings:** `existing.min_impressions` (default 20, limits 5 to 20),
  `existing.min_pages` (fixed at 2), `existing.flipflop.window_weeks`
  (default 8, limits 4 to 16), `existing.flipflop.min_rank_swaps` (default 2,
  limits 2 to 6), `existing.flipflop.max_ctr_drop` (default 0.15, limits 0.05
  to 0.35).
* **Weight:** starting 0.50, floor 0.30, ceiling and share cap 0.70.
* **Tests:** two flip-flopping pages with 20 impressions each and at least
  `existing.flipflop.min_rank_swaps` inverse rank swaps across
  `existing.flipflop.window_weeks` exclude both; two complementary threads
  co-ranking stably with zero inverse rank swaps and stable aggregate CTR are
  tagged `CO_RANKING_PACK` without false suppression; one page with 20 and one
  with 19 impressions does not trigger exclusion.

### C6.8 Overlap guard

* **Origin:** owner-designed (port of section 10, closing paragraph, and the
  cannibalization test in `v3-prompt.md`).
* **What it does:** Confirms that an article doesn't overlap its linked page,
  another article planned in the same run, or any article from the last 7
  days in the same topic group. In cluster-planning mode it also rejects a
  node if more than roughly a third of the article would restate the pillar's
  facts or arguments, or if the pillar's title and opening already answer
  the node's core question. A close synonym does not create a new intent. A
  failing node is flagged and a replacement is proposed. In cluster-planning
  mode the guard also covers these plugin rules:
  * The caller supplies a list of existing URLs that the cluster must not
    overlap (the plugin's `EXISTING_ARTICLE_URLS`, or "none"). Every node is
    compared with each of them.
  * Every node is compared with the site's existing coverage of the pillar's
    topic, using the site index (C6.3), so the plan doesn't rely only on what a
    search engine has indexed.
  * Nodes are compared with each other, so a node never cannibalizes a sibling
    node ("no cannibalization of the pillar or sibling articles").
  * The plan proposes fewer nodes when extra nodes would overlap the pillar or
    duplicate existing site coverage, and it lists the rejected ideas with a
    one-line reason each.
* **Source:** the plugin's `autopilot.md`, section 10, and `v3-prompt.md`,
  sections 1, 2 and 3 (the plan steps and the cannibalization test).
* **Clean-room note:** Not applicable.
* **How overlap is measured:** the similarity from family C7 between the
  planned article (its title, target search and planned claims) and each page
  or article it is compared with. The plugin gives no number. The threshold is
  a Meanders choice. The share of a node that restates the pillar is the share
  of its planned claims whose meaning matches a claim of the pillar page (the
  claim matching of family C2 and C1.2). The check "the pillar's title and
  opening already answer the node's core question" is a judgement that Claude
  makes and records. It is labelled "judged" and not presented as measured.
* **Settings:** `overlap.recent_days` (default 7, limits 7 to 30),
  `overlap.pillar_restate_max` (default 0.33, limits 0.10 to 0.33),
  `overlap.min_similarity` (provisional default 0.75, limits 0.50 to 0.75;
  calibrated once on fixtures and recorded in `contracts/methods/settings.yaml`,
  Gap 245 / ADR-0097; the lowest allowed value is 0.50; a lower value counts
  more pairs as overlapping and is stricter). If calibration lands below 0.50,
  it is rejected and redone.
* **Weight:** none (rule).
* **Date basis:** the "last 7 days" count from the ledger run date, and they
  include "Planned", "Written", "Published" and "Not indexed" rows, because an
  article can wait up to 42 days for publication. The guard uses the same
  effective status as C6.1, so a "Planned" row older than 48 hours counts as
  "Expired plan" and is not counted. A row with the status
  "Expired plan" never produced an article. A row with the status "Not found"
  was written but never found published, so it frees its target search
  (section 6), and it is older than the window anyway. Neither is counted. The
  guard ignores the ledger row written for the article being checked (see
  C6.1), so re-checks and continued plans don't collide with it.
* **Tests:** a planned article that overlaps a same-group article run 6
  days ago is refused, whether or not it is published. The same overlap with
  an article run 8 days ago
  isn't checked by the recent-article rule at the default (it is still checked
  against the linked page and the other articles in the run). An article that
  does not overlap anything is never refused by this rule, whatever the dates.
  A node that restates 40% of the pillar is refused. A node that overlaps a
  sibling node or a listed existing URL is refused or replaced.

### C6.9 Retry, drop and late-approval rules

* **Origin:** owner-designed (port of sections 10 and 14).
* **What it does:** When a check finds a page that answers the same question,
  the target is dropped and the next target for that linked page is tried.
  After three failed tries the page is dropped, and the next candidate page is
  chosen. A slot is never filled by relaxing a cannibalization rule. If more
  than 24 hours pass between the plan and its approval, the checks C6.1 to
  C6.4, and the overlap checks of C6.8 (the recent articles and the articles
  in the run), run again for every article before writing (the plugin's "plan
  approved late" rule), and any article that no longer passes is dropped. The
  link-limit part of that re-check belongs to family L11. Any target that is
  swapped in during plan editing, by the owner or by Claude ("swap 2 for
  another page or search"), goes through C6.1 to C6.8 and these retry limits
  before it is accepted (the plugin's section 12). If a check could not be
  completed, only the outside-forum check (C6.4) has an approval path. For that
  check alone, the target is dropped unless the owner gives an explicit
  approval for the warning. Any other check that can't be completed stops the
  run with no approval path (see the fail-closed rule).
  The C6.4 approval path exists because the plan carries the warning. That
  approval accepts a warned, unverified check. It does not relax the rule, so
  "a slot is never filled by relaxing a cannibalization rule" still holds. The
  plugin's `autopilot.md` ranks avoiding duplication directly under factual
  accuracy in its introduction, which sets the order for the daily mode, so
  skipping a slot always beats writing a thin or overlapping article.
* **Source:** the plugin's `autopilot.md`, sections 7, 10, 12 and 14.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.dup.max_tries` and `ledger.plan.late_approval_hours`
  (owned by part 9 and indexed in part 27; ADR-0090). Both keep plugin-tested
  limits so retry counts never exceed the plugin rule and late-approval
  re-checks never start later than the plugin window.
* **Weight:** none (rule).
* **Tests:** at the default, the fourth target for one page is never tried.
  A lower limit only reduces tries. No setting
  lets a taken search through. A plan approved after 25 hours is re-checked
  before writing, and an article whose search was taken in between is dropped.
  A swapped-in target whose search is taken is refused and is not accepted into
  the plan.

### C6.10 Learned competition score

* **Origin:** proposed by an agent and approved in ADR-0029, with a published idea behind its
  learning step (researched in Appendix A step 6). The use for competition
  scoring is the agent's design and needs the owner's approval. If approved, it
  becomes paper-inspired.
* **What it does (in plain words):** Predicts from 0 to 1 how strongly two
  pages compete for the same readers, even before either has earned
  impressions. Inputs would include the similarity of the
  pages' meaning, shared entities and shared Search Console queries. It
  would complement the Search Console evidence in C6.7 and the similarity in
  C6.5.
* **Sources:** Jerome H. Friedman, "Greedy function approximation: a gradient
  boosting machine", *The Annals of Statistics* 29(5), 2001, pages 1189 to 1232
  ([DOI](https://doi.org/10.1214/aos/1013203451)).
* **Clean-room note:** The published idea is to fit a model in stages, each
  stage correcting the errors of the last. Meanders uses its own features
  (meaning similarity, shared entities, shared queries), its own labels (the
  owner's decisions and C6.7 cases) and the XGBoost4J library (ADR-0018), and
  copies no code.
* **Settings:** `canni.learned.trees` (default 200, limits 50 to 1,000),
  `canni.learned.min_labels` (default 300 labeled page pairs, limits 100 to
  10,000).
* **Weight:** starting 0.15, floor 0.05, ceiling and share cap 0.30.
* **Tests:** with fewer labeled pairs than the minimum the method returns "not
  trained" and has no effect; on the held-out pairs it scores competing pairs
  above non-competing pairs; a pair that C6.1 to C6.8 flag as taken stays
  refused whatever its score.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c6.<number>` (for example `methods.c6.5`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and nothing can switch the method
  off (ADR-0017).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the distribution of its outputs, its current weight at each
  tuning cycle, and how many targets it refused.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Expired plans.** The plugin's step 0 says a ledger search with any status
   other than "Not found" is taken, but section 6 says an "Expired plan" row
   frees its target search. This record applies both. Do you approve this
   reading? Recommendation: yes, because an expired plan never produced an
   article.
2. **Outside-forum coverage.** Meanders has no live web search. Should it
   ingest the owner's other hosts and the site's own pages outside the forum so
   C6.4 can check them without Claude's help?
   Recommendation: no, not in release 1. Claude can submit search results,
   and the plan carries a warning when it doesn't. The owner-approval path for
   an unverified check is a Meanders adaptation, looser than the plugin, whose
   `site:` search always ran. Do you approve that path? Recommendation: yes,
   because the approval is explicit and the warning stays in the plan.
3. **Method list.** Do you approve the nine ported methods, and the
   researched C6.10 as a proposal? Recommendation: approve the nine, and
   approve C6.10 once you have read its record.
4. **Weights.** Do you approve the composite weights above as proposals?
   Recommendation: approve them, and revisit after the first forward-in-time
   tests.
5. **The 7-day rule.** The plugin says an article may not overlap "any article
   from the last 7 days in the same topic group". C6.8 reads this as an
   overlap check. The other reading is a flat limit of one article per topic
   group per week. Do you approve the overlap reading? Recommendation: yes.
   The plugin's section 8 says the link limits replace any fixed cooldown, and
   a flat weekly limit would throttle daily runs.
6. **Interrupted runs.** The plugin's section 14 says planned but unwritten
   articles are free for the next run after an interrupted run. Its section 6
   keeps a planned row taken for 48 hours. C6.1 follows section 6, the stricter
   reading. Do you approve? Recommendation: yes, because freeing a planned
   search early could produce two articles for one search.
