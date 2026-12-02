# Family L17: link health and decay

Status: Draft for owner review
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family verifies that every link target is live, visible to logged-out
visitors, and not outdated or contradicting the new article; retires pages
that moderators delete or merge; and maintains reversible edit records for
links placed by the XenForo add-on.

Following the approved research order (Appendix A step 1), this file writes
design records for the five ported owner-designed methods from the plugin and
handoff brief:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 11 "Linked page health check" and 14 "Pages deleted or merged by
  moderators");
* [handoff-brief.md](../handoff-brief.md) (XenForo add-on section).

The remaining five method slots (L17.6 to L17.10, covering link-decay
scoring and automated broken-link triage) are scheduled for research in
Appendix A step 6. No method here is proposed, and no composite score or
weight applies to these five health rules.

## Related plugin rules owned by other families

These nearby rules belong to other families, so L17 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Detecting short-lived topics and dating time-sensitive facts (`ranking-craft.md` sections 7 and 11) | C12 |
| Canonical URL normalization (`autopilot.md` section 3) | C14 (C14.1) |
| Ledger `Pages` state table and normal state transitions (`autopilot.md` section 8) | C19 (C19.4) |
| BBCode safe-zone placement and `{FORUM_ROOT}` link scope (`autopilot.md` section 2, `handoff-brief.md`) | L10 |

## Rules the settings may not weaken

The plugin's health checks and the XenForo add-on's reversibility rule are
the owner's. Every setting defaults to the owner's rule and may never be
loosened to allow broken, private, or deleted link targets.

## Adaptations for Meanders

* **XenForo API plus guest-visibility check.** In `autopilot.md` section 11,
  the plugin opens the linked page in the browser and double-checks logged-out
  visibility with web fetch or a `site:` search. Meanders has no live web
  search (ADR-0005); it checks thread status (deleted, moved, locked, spam)
  and guest-view permissions through its XenForo API sync (ADR-0004) and a
  direct unauthenticated HTTP check against `{FORUM_ROOT}`.
* **Privacy (ADR-0019).** Examples use neutral thread paths and
  `{FORUM_ROOT}`.

## Methods

### L17.1 Linked-page availability and redirect check

* **Origin:** owner-designed (port of `autopilot.md` section 11, "Linked
  page health check").
* **What it does:** Checks every candidate linked page before a plan lists it
  or a suggestion is delivered. Confirms that the page loads with HTTP 200
  and is not deleted, moved to an unrelated forum section, locked as spam, or
  redirected to another URL. Any failure rejects the candidate (FAIL) so
  another page is chosen for that slot.
* **Source:** `autopilot.md` section 11.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `health.request_timeout_seconds` (default 10, limits 3 to
  15).
* **Weight:** none (rule).
* **Tests:** a live HTTP 200 thread in its expected section passes. A 404,
  301 redirect, or spam-locked thread fails.

### L17.2 Logged-out visibility check

* **Origin:** owner-designed (port of `autopilot.md` section 11, "Linked
  page health check").
* **What it does:** Confirms that the candidate linked page is visible to
  logged-out visitors (using XenForo guest-permission metadata and an
  unauthenticated request). A page visible only to logged-in members or staff
  is rejected (FAIL), because search engines and guests cannot read it.
* **Source:** `autopilot.md` section 11.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. Public guest visibility is fixed.
* **Weight:** none (rule).
* **Tests:** a thread in a guest-readable node passes. A thread in a
  members-only node fails.

### L17.3 Outdated-target contradiction check

* **Origin:** owner-designed (port of `autopilot.md` section 11, "Linked
  page health check").
* **What it does:** Compares key specs, prices, or version claims on the
  candidate linked page against the new article's verified facts (C12.1). If
  the linked page contradicts what the new article will say due to outdated
  information, rejects it as the linked page (FAIL) and records a note for
  the publishing notes so the owner can decide whether to update the old page.
* **Source:** `autopilot.md` section 11.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. Never linking to a contradicting outdated page is
  fixed.
* **Weight:** none (rule).
* **Tests:** a linked page stating an old spec that contradicts the new
  article fails and emits a publishing-note flag. A consistent linked page
  passes.

### L17.4 Deleted or merged page retirement

* **Origin:** owner-designed (port of `autopilot.md` section 14, "Pages
  deleted or merged by moderators").
* **What it does:** When a previously linked page or published article
  returns an HTTP error (404/410) or redirects elsewhere (detected by
  XenForo catch-up sync or L17.1), records the event in the ledger note, sets
  the page's `Pages` row state to `Retired`, and blocks all future link
  suggestions to that canonical URL (C14.1).
* **Source:** `autopilot.md` section 14.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. Automatic retirement of deleted/merged pages is fixed.
* **Weight:** none (rule).
* **Tests:** a previously active linked page returning 410 is marked
  `Retired` with a ledger note and excluded from future candidate pools.

### L17.5 Reversible edit record for placed links

* **Origin:** owner-designed (port of `handoff-brief.md`, XenForo add-on
  section).
* **What it does:** Whenever the owner accepts a link suggestion in the
  XenForo add-on, stores an immutable reversible edit record containing the
  source post ID, original BBCode span, inserted link BBCode (including the
  GA4 tracking tag), suggestion ID, and timestamp. Allows exact one-click
  reversal if the link target later breaks, moves, or is retired by L17.4.
* **Source:** `handoff-brief.md` (XenForo add-on section).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. Reversibility of every placed link is fixed.
* **Weight:** none (rule).
* **Tests:** accepting a suggestion writes a reversible edit record; rolling
  it back restores the exact original post BBCode.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l17.<number>` (for example
  `methods.l17.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), health-check failures by reason (deleted, redirected, private,
  outdated), and rollback counts.

## Open questions

1. **Method list.** Do you approve the five ported health methods (L17.1 to
   L17.5), with L17.6 to L17.10 scheduled for research in Appendix A step 6?
   Recommendation: approve them.
