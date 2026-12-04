# Family L17: link health and decay

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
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

The remaining five methods (L17.6 to L17.10, covering link-decay scoring and
broken-link triage) were researched in Appendix A step 6. They are
paper-inspired and implemented clean-room in Java. No method here is
proposed, and no weight applies to the five health rules.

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

## Weight balance (ADR-0017)

L17.1 to L17.5 are rules (`Weight: none (rule)`). The five researched methods L17.6 to L17.10 have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L17.6 | Reference-rot risk | Paper-inspired (Klein et al. 2014) | 0.20 | 0.06 | 0.30 | 0.35 |
| L17.7 | Page evolution profile | Paper-inspired (Fetterly et al. 2003) | 0.20 | 0.06 | 0.30 | 0.35 |
| L17.8 | Soft-error page detection | Paper-inspired (Bar-Yossef et al. 2004) | 0.20 | 0.06 | 0.30 | 0.35 |
| L17.9 | Recheck scheduling | Paper-inspired (Cho & Garcia-Molina 2003) | 0.20 | 0.06 | 0.30 | 0.35 |
| L17.10 | URL-feature risk triage | Paper-inspired (Ma et al. 2009) | 0.20 | 0.06 | 0.30 | 0.35 |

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
  source post ID, original BBCode span, clean inserted `[URL="..."]anchor[/URL]`
  BBCode (zero query-parameter or inline GA4 tags in stored BBCode; render-time
  `data-meanders-*` attributes attach at HTML render per Part 10, Gaps 245 &
  255 / ADR-0097), `(normalized_plain_anchor_tokens, occurrence_index)`,
  suggestion ID, and timestamp. Allows exact
  one-click reversal if the link target later breaks, moves, or is retired by
  L17.4.
* **Source:** `handoff-brief.md` (XenForo add-on section).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. Reversibility of every placed link is fixed.
* **Weight:** none (rule).
* **Tests:** accepting a suggestion writes a reversible edit record; rolling
  it back restores the exact original post BBCode.

### L17.6 Reference-rot risk

* **Origin:** paper-inspired.
* **What it does:** Estimates the chance that a link target has already died or will soon, from its age, its host type and the share of dead links seen for similar targets. A link to a high-risk target is flagged before it is placed.
* **Sources:** Martin Klein, Herbert Van de Sompel, Robert Sanderson, Harihar Shankar, Lyudmila Balakireva, Ke Zhou and Richard Tobin, "Scholarly context not found: one in five articles suffers from reference rot", *PLOS ONE* 9(12), 2014, e115253 ([DOI](https://doi.org/10.1371/journal.pone.0115253)).
* **Clean-room note:** The published idea is that dead-link rates grow with age. Meanders uses its own age buckets and its own forum link history, and counts only links to targets inside `{FORUM_ROOT}`.
* **Settings:** `linkhealth.rot.min_samples` (default 100 links, limits 20 to 10,000), `linkhealth.rot.high_risk` (default 0.3, limits 0.1 to 0.8).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** older targets in a bucket with many dead links score higher; fewer samples than the minimum returns "not enough data".
* **Verified:** 2026-12-02.

### L17.7 Page evolution profile

* **Origin:** paper-inspired.
* **What it does:** Builds a profile of how much a target page changes between checks (small edits, large rewrites, or none), so a target that is rewritten often is checked for contradiction (L17.3) more often.
* **Sources:** Dennis Fetterly, Mark Manasse, Marc Najork and Janet Wiener, "A large-scale study of the evolution of web pages", *Proceedings of WWW 2003*, pages 669 to 678 ([DOI](https://doi.org/10.1145/775152.775246)).
* **Clean-room note:** The published idea is to measure the degree of change between page versions. Meanders uses its own text-difference measure on forum posts and its own bands.
* **Settings:** `linkhealth.evo.big_change` (default 0.4 of text changed, limits 0.1 to 0.9).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** a page rewritten by 50 percent is in the large-change band; an unchanged page is in the stable band.
* **Verified:** 2026-12-02.

### L17.8 Soft-error page detection

* **Origin:** paper-inspired.
* **What it does:** Detects pages that answer with a success code but show an error or empty page, by comparing the answer with the answer for a made-up address on the same host. Such a target is treated as dead.
* **Sources:** Ziv Bar-Yossef, Andrei Z. Broder, Ravi Kumar and Andrew Tomkins, "Sic transit gloria telae: towards an understanding of the web's decay", *Proceedings of WWW 2004*, pages 328 to 337 ([DOI](https://doi.org/10.1145/988672.988716)).
* **Clean-room note:** The published idea is to find soft errors by probing a random address and comparing. Meanders probes only through the XenForo API path allowed for the add-on, and uses its own similarity cut-off.
* **Settings:** `linkhealth.soft.similarity` (default 0.9, limits 0.6 to 0.99).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** a page equal to the probe result is flagged; a normal page is not.
* **Verified:** 2026-12-02.

### L17.9 Recheck scheduling

* **Origin:** paper-inspired.
* **What it does:** Chooses when to recheck each linked page: pages that change or die more often are checked sooner, within the polling limits of the XenForo API.
* **Sources:** Junghoo Cho and Hector Garcia-Molina, "Effective page refresh policies for Web crawlers", *ACM Transactions on Database Systems* 28(4), 2003, pages 390 to 426 ([DOI](https://doi.org/10.1145/958942.958945)).
* **Clean-room note:** The published idea is to set the revisit rate from the change rate under a fixed visit budget. Meanders uses its own budget (the fair-share limit of part 22) and its own rate estimate from C12.8.
* **Settings:** `linkhealth.recheck.min_days` (default 7, limits 1 to 90), `linkhealth.recheck.max_days` (default 90, limits 7 to 365).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** a high-change page is rechecked sooner than a stable one; the total checks per day never exceed the budget.
* **Verified:** 2026-12-02.

### L17.10 URL-feature risk triage

* **Origin:** paper-inspired.
* **What it does:** Sorts failed or doubtful links into likely-permanent, likely-temporary and moved, from features of the address (host, path shape, redirect chain), so the owner sees the worst first.
* **Sources:** Justin Ma, Lawrence K. Saul, Stefan Savage and Geoffrey M. Voelker, "Beyond blacklists: learning to detect malicious web sites from suspicious URLs", *Proceedings of KDD 2009*, pages 1245 to 1254.
* **Clean-room note:** The published idea is a classifier over lexical and host features of an address. Meanders uses its own features and its own classes (permanent, temporary, moved) and does not look for malicious sites.
* **Settings:** `linkhealth.triage.permanent_after` (default 3 failures in 14 days, limits 2 to 10).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** a target that fails three times in 14 days is likely-permanent; a one-off failure is likely-temporary.
* **Verified:** 2026-12-02.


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

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve the five ported health methods (L17.1 to
   L17.5), and the five researched methods (L17.6 to L17.10) with their starting
   weights? Recommendation: approve them.
