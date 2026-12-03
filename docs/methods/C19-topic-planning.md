# Family C19: topic planning and rotation

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0096)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family owns the autopilot ledger's planning, rotation, page-state, and
lifecycle decision methods. Part 9 specifies the ledger schema and workflow;
C19 holds the ten owner-designed methods ported from the plugin:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 6, 8, 9.3, and 14).

All ten methods in this family are owner-designed ports. No method is
patent- or paper-inspired, no method is proposed, and no composite score or
weight applies.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C19 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Candidate pool, tier ladder, and sweet-spot slot filling (`autopilot.md` sections 7, 9.1, 9.4) | C13 |
| Canonical URL normalization (`autopilot.md` section 3) | C14 |
| Duplicate and cannibalization checks on ledger history (`autopilot.md` section 10) | C6 |
| Short-lived flag on ledger rows (`ranking-craft.md` section 11) | C12 (C12.3) |
| Link velocity limits (1 per run, 1 per 7 days, 4 per 30 days) (`autopilot.md` section 8) | L11 |
| Retiring deleted, merged, or redirected pages (`autopilot.md` section 14) | L17 |
| Supplying Google core-update dates from the Search Status incidents feed (ADR-0018) | M1.4 |

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision.

## Adaptations for Meanders

* **PostgreSQL ledger instead of Claude Sheet.** The plugin maintains three
  sheets (`Ledger`, `Pages`, `Groups`) via the Claude Docs connector and
  limits per-run browser checks (8 publication checks, 10 ranking/index
  checks) to save chat tokens. Meanders stores the ledger in PostgreSQL
  (part 9) and reads its own XenForo and Search Console indexes directly, so
  the per-run batch caps become configurable throughput settings rather than
  hard token limits.
* **Core-update dates from M1.4 (ADR-0018, ADR-0020).** The plugin runs a web
  search for announced Google core updates. Meanders has no web search
  (ADR-0005); C19.5 reads core-update windows from M1.4 (Google Search Status
  incidents feed, with manual entry fallback). Per ADR-0020, core updates
  never freeze placement or tuning — C19.5 only postpones page-state
  decisions (graduate, advance, retire), matching the plugin.
* **Privacy (ADR-0019).** `{STARTING_TOPIC_GROUPS}` and real group names live
  in encrypted site settings, never in the repository.

## Methods

### C19.1 Topic-group assignment and rotation

* **Origin:** owner-designed (port of `autopilot.md` section 9.3).
* **What it does:** Assigns every candidate page to a fixed topic group from
  the Groups table using its exact name. Adds a new group only when no
  existing group fits, and never adds a variant of an existing name. Enforces
  at most one article per topic group per run. Orders groups for slot filling
  (C13.4) by priority (`Normal` before `Low`), then by longest time since
  the group's last article (never-served groups first). Under ADR-0096
  (Gap 119), C19.1 also consumes C20.5 mega-thread splitter radar signals
  (multi-page threads whose reply stream drifts across distinct C4 subtopics)
  to queue standalone subtopic guide candidates for owner review rather than
  letting traffic collapse into one sprawling mega-thread.
* **Source:** `autopilot.md` section 9.3; ADR-0096 (Gap 119).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `planning.max_articles_per_group_per_run` (default 1, fixed
  at 1), `planning.megathread_max_proposals_per_run` (default 2, limits 1 to
  5).
* **Weight:** none (rule).
* **Tests:** a `Normal` group served 10 days ago ranks ahead of a `Normal`
  group served 2 days ago and ahead of a `Low` group. A never-served `Normal`
  group ranks first. Two candidates from the same group cannot both be picked
  in one run. A mega-thread flagged by C20.5 splitter radar surfaces a
  standalone subtopic guide proposal capped at
  `planning.megathread_max_proposals_per_run`.

### C19.2 Group health and priority demotion

* **Origin:** owner-designed (port of `autopilot.md` section 6, step 6).
* **What it does:** Updates each topic group's statistics from the ledger
  (last article date, articles in last 6 weeks, published articles 6+ weeks
  old, and how many of those received any impressions). A group with 5 or
  more published articles 6+ weeks old of which under 20% received any
  impressions is set to `Low` priority (placed last in rotation). It returns
  to `Normal` when that share reaches 20%.
* **Source:** `autopilot.md` section 6, step 6.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.group.demote_min`, `ledger.group.demote_age_weeks`,
  and `ledger.group.demote_ratio` (owned by part 9 and indexed in part 27;
  ADR-0090). A higher impression-share floor is stricter.
* **Weight:** none (rule).
* **Tests:** a group with 5 published 6-week-old articles and 0 with
  impressions becomes `Low`. Once 1 of 5 (20%) gets impressions, it returns
  to `Normal`.

### C19.3 Support rounds, spacing, and holding

* **Origin:** owner-designed (port of `autopilot.md` section 8).
* **What it does:** Enforces Support-tier pacing and round limits for every
  linked page:
  * **Spacing:** at least 14 days between two Support articles for the same
    page.
  * **Round 1:** up to 3 Support articles; after the third, the page's state
    becomes `Holding`.
  * **Holding:** no more Support articles until 8 weeks after the page's
    first Support article in the round. Gap and Expansion articles may still
    link to a `Holding` page within L11 velocity limits.
* **Source:** `autopilot.md` section 8.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.support.spacing_days`, `ledger.support.round1_max`,
  and `ledger.support.hold_weeks` (owned by part 9 and indexed in part 27;
  ADR-0090). Longer spacing is stricter.
* **Weight:** none (rule).
* **Tests:** a Support article 10 days after the previous one is blocked.
  After the 3rd Round 1 Support article, state becomes `Holding` for 8 weeks
  from the first support date.

### C19.4 Page-state transitions (graduate, advance, retire)

* **Origin:** owner-designed (port of `autopilot.md` sections 8 and 14).
* **What it does:** When a `Holding` page completes its 8-week hold (and
  C19.5 is not postponing transitions), compares `Position now` with
  `Position at first support`:
  * top 7 → `Graduated` (no more Support articles; eligible for Tier 4
    Expansion);
  * improved by 3 or more places but not top 7 → `Active`, Round 2 (up to 2
    more Support articles, then `Retired`);
  * improved by fewer than 3 places → `Retired` from Support (Gap and
    Expansion may still link to it).
  A `Retired` or `Graduated` page never becomes a Support target again unless
  the owner explicitly names it.
* **Source:** `autopilot.md` sections 8 and 14.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.support.graduate_position`,
  `ledger.support.improve_places`, and `ledger.support.round2_max` (owned by
  part 9 and indexed in part 27; ADR-0090). Requiring more gain is stricter.
* **Weight:** none (rule).
* **Tests:** a page moving from position 12 to 6 graduates. Moving from 18 to
  14 advances to Round 2. Moving from 18 to 17 retires.

### C19.5 Core-update postponement of page-state transitions

* **Origin:** owner-designed (port of `autopilot.md` section 14, "Google core
  updates").
* **What it does:** Before C19.4 graduates, advances, or retires any page,
  queries M1.4 (Google Search Status incidents feed, with manual fallback)
  for any Google core update announced in the last 21 days. If one is rolling
  out or finished fewer than 14 days ago, postpones all Graduate, Advance,
  and Retire transitions to a later run and records the postponement reason.
  Choosing and writing articles continues normally.
* **Source:** `autopilot.md` section 14; Appendix A (M1.4).
* **Clean-room note:** Not applicable.
* **Settings:** `planning.core_update_lookback_days` (default 21, limits 21
  to 35), `planning.core_update_settle_days` (default 14, limits 14 to 28).
* **Weight:** none (rule).
* **Tests:** an active core update postpones a pending graduation while
  allowing daily planning to proceed. Fifteen days after the update finishes,
  transitions resume.

### C19.6 Publication check and Not-found expiry

* **Origin:** owner-designed (port of `autopilot.md` sections 6 step 2 and
  14).
* **What it does:** Checks `Written` ledger rows against newly ingested
  XenForo threads and resources (replacing the browser `whats-new` and forum
  search steps). Matches first by title, then by target search for rows older
  than 3 days (in case the owner retitled the article, recording `"matched by
  search, title changed"`). Matched rows become `Published` with their
  canonical URL (C14.1). Rows `Written` more than 42 days ago and still
  unmatched become `Not found` with note `"not found after 6 weeks"`; their
  target search is freed, while they still count toward link velocity (L11)
  for 30 days.
* **Source:** `autopilot.md` sections 6 step 2 and 14.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.publish.not_found_days` and
  `ledger.publish.min_age_days` (owned by part 9 and indexed in part 27;
  ADR-0090), `planning.not_found_velocity_hold_days` (default 30, limits 30 to
  60).
* **Weight:** none (rule).
* **Tests:** a `Written` row matching a new thread title becomes `Published`.
  A retitled thread matches by target search with the retitled note. A
  43-day-old unmatched row becomes `Not found`.

### C19.7 Ranking check

* **Origin:** owner-designed (port of `autopilot.md` section 6, step 3).
* **What it does:** For `Pages` rows whose `Last checked` date is empty or
  more than 14 days old (oldest first), reads the page's current position for
  its best search from stored Search Console data, updates `Position now` and
  `Last checked`, and recounts `Links in last 30 days` from the ledger.
* **Source:** `autopilot.md` section 6, step 3.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.check.rank_age_days` (owned by part 9 and indexed in
  part 27; ADR-0090). More frequent rechecks are stricter.
* **Weight:** none (rule).
* **Tests:** a page last checked 15 days ago is refreshed and its 30-day link
  count is recomputed. A page checked 5 days ago is skipped.

### C19.8 Index check and indexing throttle

* **Origin:** owner-designed (port of `autopilot.md` section 6, step 5).
* **What it does:** For `Published` rows whose publish date is 28 or more
  days ago and whose 4-week impressions field is empty, reads the article
  URL's impressions for the 28 days after publishing from stored Search
  Console data. Zero impressions sets the row status to `Not indexed`. If
  more than 30% of articles checked over the last 60 days are `Not indexed`,
  sets the run to **throttled** (at most 2 articles instead of 4, consumed by
  C13.4) and reports the figures.
* **Source:** `autopilot.md` section 6, step 5.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.check.index_days`, `ledger.throttle.window_days`, and
  `ledger.throttle.ratio` (owned by part 9 and indexed in part 27; ADR-0090).
  A lower threshold throttles earlier.
* **Weight:** none (rule).
* **Tests:** a published article with 0 impressions after 28 days becomes
  `Not indexed`. When 4 of 10 checked articles in 60 days are `Not indexed`
  (40%), the run is throttled to 2 articles.

### C19.9 Plan expiry and lost-plan continuation

* **Origin:** owner-designed (port of `autopilot.md` sections 6 step 4 and
  14 "Plan approved late", "Plan lost mid-run").
* **What it does:** Marks `Planned` rows whose run date is more than 48 hours
  old as `Expired plan`, freeing their target searches and link limits. If a
  plan is approved more than 24 hours after creation, re-reads the ledger and
  re-checks link limits (L11) and duplicates (C6) for every article, dropping
  any that no longer pass. When a session resumes mid-run ("continue
  autopilot"), returns active `Planned` rows under 48 hours old in order
  without creating a new plan.
* **Source:** `autopilot.md` sections 6 step 4 and 14.
* **Clean-room note:** Not applicable.
* **Settings:** `ledger.plan.expiry_hours` and
  `ledger.plan.late_approval_hours` (owned by part 9 and indexed in part 27;
  ADR-0090).
* **Weight:** none (rule).
* **Tests:** a 49-hour-old `Planned` row becomes `Expired plan`. A 25-hour
  late approval triggers a full re-check. A 10-hour-old `Planned` row is
  returned on resume.

### C19.10 Ledger concurrency and immutability guard

* **Origin:** owner-designed (port of `autopilot.md` sections 6 and 14 "Two
  runs on the same day or at once", "Your own edits to the ledger").
* **What it does:** Protects ledger integrity across concurrent agent runs:
  requires optimistic version checks (re-reading before each write) and
  topic/page reservations (gap 12) so two runs never claim the same page or
  target search; forbids deleting ledger rows; forbids modifying immutable
  planning columns (run date through anchor) after a row is `Written`; and
  treats any manual owner edit to ledger values as authoritative.
* **Source:** `autopilot.md` sections 6 and 14.
* **Clean-room note:** Not applicable.
* **Settings:** none. Integrity rules are fixed.
* **Weight:** none (rule).
* **Tests:** two concurrent runs targeting the same page cause the second
  write to conflict and skip the page. Attempting to delete a ledger row or
  overwrite an anchor on a `Written` row fails.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c19.<number>` (for example
  `methods.c19.8`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), state transitions by type, throttle activations, and concurrency
  conflicts.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve the ten ported methods (C19.1 to C19.10)?
   Recommendation: approve them.
