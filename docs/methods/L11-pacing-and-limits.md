# Family L11: pacing and limits

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family controls how fast internal links arrive at any destination page,
replacing long blanket cooldowns with rolling velocity limits. The limits are
rules in the business rules stage of part 7, which runs after final ranking
(L13). They remove or delay a candidate and never change a score.

Following the approved research order (Appendix A step 1), this file writes
design records for the three ported owner-designed methods from the plugin:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 6 and 8, "Link velocity, for any linked page").

The remaining seven methods (L11.4 to L11.10) were researched in Appendix A
step 6. They pace placements inside the three limits (steady release, fair
shares, change alarms and backoff) and never raise a limit. They are
paper-inspired and implemented clean-room in Java. No method here is
proposed, and no weight applies to the three velocity rules.

## Related plugin rules owned by other families

These nearby rules belong to other families, so L11 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Support-tier 14-day spacing, Round 1/2 caps, and 8-week Holding state (`autopilot.md` section 8) | C19 (C19.3) |
| Expiring `Planned` rows after 48 hours and `Not found` rows after 42 days (`autopilot.md` section 6) | C19 (C19.6, C19.9) |
| Per-article internal link count (1 or 2) and `{FORUM_ROOT}` link scope (`autopilot.md` sections 2 and 11) | L10 |
| Close-anchor 30-day cap (`autopilot.md` section 11) | L9 (L9.3) |

## Rules the settings may not weaken

The plugin's velocity limits are the owner's. Every setting defaults to the
plugin's value, and its limits allow only the same rule or a stricter one
(fewer links or a longer window). A looser value needs a new owner decision.
All three limits apply to every linked page, whatever the tier (Support, Gap,
or Expansion).

## Adaptations for Meanders

* **Ledger-backed counting.** The plugin recounts `Pages` column H (links in
  last 30 days) from the Ledger sheet. Meanders computes all three velocity
  checks directly from its PostgreSQL ledger tables (part 9) using canonical
  URLs (C14.1).
* **Row-status counting rules.** Consistent with `autopilot.md` section 6,
  `Planned` (unexpired), `Written`, `Published`, and `Not found` (within 30
  days) rows count toward link velocity; `Expired plan` rows do not.

## Weight balance (ADR-0017)

L11.1 to L11.3 are rules (`Weight: none (rule)`). The seven researched methods L11.4 to L11.10 shape how links are paced inside those limits. The researched methods have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L11.4 | Leaky-bucket pacing | Paper-inspired (Turner 1986) | 0.16 | 0.05 | 0.26 | 0.30 |
| L11.5 | Time-aware link growth | Paper-inspired (Berberich et al. 2005) | 0.14 | 0.04 | 0.22 | 0.26 |
| L11.6 | Moving-average rate tracking | Paper-inspired (Roberts 1959) | 0.14 | 0.04 | 0.22 | 0.26 |
| L11.7 | Cumulative-sum change alarm | Paper-inspired (Page 1954) | 0.14 | 0.04 | 0.22 | 0.26 |
| L11.8 | Fair queueing across sources | Paper-inspired (Demers et al. 1989) | 0.14 | 0.04 | 0.22 | 0.26 |
| L11.9 | Additive-increase backoff | Paper-inspired (Chiu & Jain 1989) | 0.14 | 0.04 | 0.22 | 0.26 |
| L11.10 | Seasonal rate forecast | Paper-inspired (Winters 1960) | 0.14 | 0.04 | 0.22 | 0.26 |

## Methods

### L11.1 Per-run linked-page limit

* **Origin:** owner-designed (port of `autopilot.md` section 8, "Link
  velocity").
* **What it does:** Enforces that at most one new autopilot article links to
  any single canonical linked page (C14.1) within the same run, regardless of
  tier. A second candidate targeting the same linked page in the same run is
  rejected (FAIL).
* **Source:** `autopilot.md` section 8.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `pacing.max_links_per_page_per_run` (default 1, fixed at 1).
* **Weight:** none (rule).
* **Tests:** a run with two distinct linked pages passes. A run proposing two
  articles for the same linked page rejects the second.

### L11.2 Seven-day link velocity limit

* **Origin:** owner-designed (port of `autopilot.md` section 8, "Link
  velocity").
* **What it does:** Checks the ledger for the linked page's most recent
  autopilot link (across `Planned`, `Written`, `Published`, and active
  `Not found` rows). Enforces at most one new autopilot link to that page
  every 7 days. If the page received a link fewer than 7 days ago, the check
  rejects it (FAIL) and reports the earliest unlock date for the plan's
  empty-tier summary (C13.4).
* **Source:** `autopilot.md` section 8.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `pacing.min_days_between_links` (default 7, limits 7 to 14;
  a longer interval is stricter).
* **Weight:** none (rule).
* **Tests:** a page linked 6 days ago fails and reports tomorrow as its
  unlock date. A page linked 7 days ago passes.

### L11.3 Thirty-day rolling link cap

* **Origin:** owner-designed (port of `autopilot.md` section 8, "Link
  velocity", and section 6, "Not found rows").
* **What it does:** Counts all autopilot links to the canonical linked page
  within the rolling 30-day window (including `Not found` rows for 30 days,
  excluding `Expired plan` rows). Enforces at most 4 links in any 30 days. If
  the count is already 4 or more, the check rejects the page (FAIL) and
  reports the date the oldest counted link ages out of the 30-day window.
* **Source:** `autopilot.md` sections 6 and 8.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `pacing.rolling_window_days` (default 30, limits 30 to 60; a
  longer window is stricter), `pacing.max_links_per_rolling_window` (default
  4, limits 1 to 4; fewer links is stricter).
* **Weight:** none (rule).
* **Tests:** a page with 4 counted links in the last 30 days fails. A page
  with 3 counted links plus 1 `Expired plan` row passes. A `Not found` row
  from 15 days ago still counts toward the cap.

### L11.4 Leaky-bucket pacing

* **Origin:** paper-inspired.
* **What it does:** Releases link placements at a steady rate with a small burst allowance, so placements spread through the day and week and stay inside the L11.1 to L11.3 limits.
* **Sources:** Jonathan S. Turner, "New directions in communications (or which way to the information age?)", *IEEE Communications Magazine* 24(10), 1986, pages 8 to 15.
* **Clean-room note:** The published idea is a bucket that drains at a fixed rate. Meanders uses its own rate (from the L11 limits) and its own burst size, and never exceeds any L11 limit.
* **Settings:** `pace.bucket.burst` (default 2 placements, limits 1 to 10).
* **Weight:** start 0.16, floor 0.05, ceiling 0.26, share cap 0.30.
* **Tests:** after a burst the next placement waits until the bucket refills; the totals never exceed L11.1 to L11.3.
* **Verified:** 2026-12-02.

### L11.5 Time-aware link growth

* **Origin:** paper-inspired.
* **What it does:** Compares the growth of links to a page with a growth curve that fits its age, so links added to a young page grow faster than links added to an old one without looking unnatural.
* **Sources:** Klaus Berberich, Michalis Vazirgiannis and Gerhard Weikum, "Time-aware authority ranking", *Internet Mathematics* 2(3), 2005, pages 301 to 332 ([DOI](https://doi.org/10.1080/15427951.2005.10129110)).
* **Clean-room note:** The published idea is to weigh links by their freshness. Meanders uses its own age curve for the number of placements per page, not for authority scores.
* **Settings:** `pace.growth.young_days` (default 30, limits 7 to 180).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a page younger than the limit may receive a larger share of the weekly budget than an old one; total limits still hold.
* **Verified:** 2026-12-02.

### L11.6 Moving-average rate tracking

* **Origin:** paper-inspired.
* **What it does:** Tracks the recent rate of placements with an exponentially weighted average and signals when the rate drifts above the planned rate.
* **Sources:** S. W. Roberts, "Control chart tests based on geometric moving averages", *Technometrics* 1(3), 1959, pages 239 to 250 ([DOI](https://doi.org/10.2307/1266443)).
* **Clean-room note:** The published idea is a control chart on a weighted average. Meanders uses its own smoothing weight and its own alert margin.
* **Settings:** `pace.ewma.lambda` (default 0.2, limits 0.05 to 0.5), `pace.ewma.margin` (default 0.25, limits 0.05 to 1.0).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a steady rate gives no alert; a sustained rise above the margin gives an alert.
* **Verified:** 2026-12-02.

### L11.7 Cumulative-sum change alarm

* **Origin:** paper-inspired.
* **What it does:** Detects a small but lasting rise in the rate of placements or removals by adding up the differences from the plan, and raises an alarm when the sum passes a limit.
* **Sources:** E. S. Page, "Continuous inspection schemes", *Biometrika* 41(1-2), 1954, pages 100 to 115 ([DOI](https://doi.org/10.1093/biomet/41.1-2.100)).
* **Clean-room note:** The published idea is a running sum of deviations with a reset. Meanders uses its own reference value and its own decision limit.
* **Settings:** `pace.cusum.slack` (default 0.5 standard deviations, limits 0.1 to 2.0), `pace.cusum.limit` (default 5, limits 2 to 20).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a small lasting rise triggers the alarm; random noise does not.
* **Verified:** 2026-12-02.

### L11.8 Fair queueing across sources

* **Origin:** paper-inspired.
* **What it does:** Shares the placement budget fairly among source posts and topic groups, so one busy group cannot use all of it. Every group keeps a positive share.
* **Sources:** Alan Demers, Srinivasan Keshav and Scott Shenker, "Analysis and simulation of a fair queueing algorithm", *Proceedings of SIGCOMM 1989*, pages 1 to 12 ([DOI](https://doi.org/10.1145/75247.75248)).
* **Clean-room note:** The published idea is to serve queues by their virtual finish time. Meanders uses its own units (placements) and its own minimum share, in line with the fair scheduling of part 22.
* **Settings:** `pace.fair.min_share` (default 0.05 per group, limits 0.01 to 0.2).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** with one very busy group every other group still gets its minimum share; the total never exceeds the budget.
* **Verified:** 2026-12-02.

### L11.9 Additive-increase backoff

* **Origin:** paper-inspired.
* **What it does:** Raises the planned rate slowly while no problem appears and cuts it sharply when the owner rejects many links or L17 finds many dead targets.
* **Sources:** Dah-Ming Chiu and Raj Jain, "Analysis of the increase and decrease algorithms for congestion avoidance in computer networks", *Computer Networks and ISDN Systems* 17(1), 1989, pages 1 to 14.
* **Clean-room note:** The published idea is additive increase with multiplicative decrease. Meanders uses its own step sizes and its own trigger signals, and the rate never rises above the L11 limits.
* **Settings:** `pace.aimd.increase` (default 1 placement per week, limits 1 to 5), `pace.aimd.decrease` (default 0.5, limits 0.1 to 0.9).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a week with no problems raises the rate by one step; a trigger halves it; the rate stays above the floor of 1 per week.
* **Verified:** 2026-12-02.

### L11.10 Seasonal rate forecast

* **Origin:** paper-inspired.
* **What it does:** Forecasts the weekly and yearly pattern of readers' activity so placements go where readers are active, without raising the totals.
* **Sources:** Peter R. Winters, "Forecasting sales by exponentially weighted moving averages", *Management Science* 6(3), 1960, pages 324 to 342 ([DOI](https://doi.org/10.1287/mnsc.6.3.324)).
* **Clean-room note:** The published idea is level, trend and seasonal terms updated by smoothing. Meanders starts from the seasonal naive baseline (ADR-0020) and uses this model only when it beats the baseline on forward tests.
* **Settings:** `pace.season.min_cycles` (default 2, limits 2 to 5).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** on a weekly pattern the forecast beats the naive baseline or is not used; totals are unchanged.
* **Verified:** 2026-12-02.


## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l11.<number>` (for example
  `methods.l11.3`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), and the number of pages passed or held back by each velocity
  limit.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve the three ported velocity methods (L11.1
   to L11.3) and the seven researched methods (L11.4 to L11.10) with their
   starting weights? Recommendation: approve them.
