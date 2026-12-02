# Family L11: pacing and limits

Status: Draft for owner review
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family controls how fast internal links arrive at any destination page,
replacing long blanket cooldowns with rolling velocity limits.

Following the approved research order (Appendix A step 1), this file writes
design records for the three ported owner-designed methods from the plugin:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 6 and 8, "Link velocity, for any linked page").

The remaining seven method slots (L11.4 to L11.10, covering XenForo add-on
suggestion pacing, site-wide daily caps, and per-post cooldowns) are
scheduled for research in Appendix A step 6. No method here is proposed, and
no composite score or weight applies to these three velocity rules.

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

## Open questions

1. **Method list.** Do you approve the three ported velocity methods (L11.1
   to L11.3), with L11.4 to L11.10 scheduled for research in Appendix A
   step 6? Recommendation: approve them.
