# Family C14: query and page matching

Status: Draft for owner review
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family normalizes forum and Search Console URLs to one canonical page
identity, aggregates Search Console metrics across URL variants, and matches
each page to its best search. Following the approved research order
(Appendix A step 1), this file writes design records for the three ported
owner-designed methods from the plugin:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 3 and 9.1).

The remaining seven method slots (C14.4 to C14.10, covering semantic query-to-
page matching and unmatched-query discovery across the index) are scheduled
for research in Appendix A step 6. No method here is proposed, and no
composite score or weight applies to these three rule methods.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C14 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Candidate pool filtering (thin-data skip, spike skip) and tier classification (`autopilot.md` sections 7, 9.1, 14) | C13 |
| Existing cannibalization where two pages get 20+ impressions for one query (`autopilot.md` section 9.2) | C6 |
| Hard exclusions for non-content forum URLs (`/forums/`, `/tags/`, `whats-new`, etc.) (`autopilot.md` section 9.2) | C17 |
| Handling deleted, merged, or redirected pages (`autopilot.md` section 14) | L17 |

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision.

## Adaptations for Meanders

* **Index-backed title and content lookup.** In `autopilot.md` section 9.1,
  the plugin checks whether a query matches a page by inspecting the page
  title in the browser or Search Console slug. Meanders checks the page's
  stored title and first post from its XenForo index.
* **Privacy (ADR-0019).** Examples use neutral thread slugs and `{FORUM_ROOT}`.

## Methods

### C14.1 Canonical URL normalization

* **Origin:** owner-designed (port of `autopilot.md` section 3).
* **What it does:** Normalizes every forum and Search Console URL before
  matching, counting, or storing it:
  1. Drops the query string and `#fragment`.
  2. Drops a trailing `latest`, `unread`, `post-<n>`, `page-<n>`, or `reply`
     path segment (for example `/threads/slug.76365/post-90940` becomes
     `/threads/slug.76365/`).
  3. Decodes percent-encoding for comparison (for example `%E2%80%99` as a
     curly apostrophe), while storing the URL as Search Console gave it
     after steps 1 and 2.
  4. Ensures a single trailing slash.
  5. Extracts the numeric ID at the end of a `threads/….<id>/` or
     `resources/….<id>/` slug as the canonical page identity so two URLs
     with the same type and numeric ID resolve to the same page even if the
     slug text changed.
* **Source:** `autopilot.md` section 3.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `canonical.strip_segments` (default: `latest`, `unread`,
  `post-<n>`, `page-<n>`, `reply`; can be extended for new XenForo route
  suffixes, never shortened).
* **Weight:** none (rule).
* **Tests:** `/threads/heat-pump.76365/post-90940?foo=1#bar` normalizes to
  `/threads/heat-pump.76365/` with identity `thread:76365`. Two URLs with
  different slugs but both ending in `.76365/` match as the same page.

### C14.2 Variant metric aggregation

* **Origin:** owner-designed (port of `autopilot.md` section 3).
* **What it does:** Combines Search Console metrics across all URL variants
  that C14.1 maps to the same canonical page identity. Sums impressions and
  clicks across all variants, and computes average position as the
  impression-weighted average across variants.
* **Source:** `autopilot.md` section 3.
* **Clean-room note:** Not applicable.
* **Settings:** none. The aggregation formulas are fixed by the plugin.
* **Weight:** none (rule).
* **Tests:** variant A (100 impressions, position 10.0) and variant B (300
  impressions, position 14.0) for the same thread ID aggregate to 400
  impressions and impression-weighted average position 13.0.

### C14.3 Page best-search selection

* **Origin:** owner-designed (port of `autopilot.md` section 9.1).
* **What it does:** Selects a page's **best search** from its aggregated
  Search Console queries: the query with the highest impressions that the
  page's content actually answers (checked against the page's title and
  opening post in the XenForo index). If the top-impression query is
  unrelated to the page's title (Google showing the page for something
  else), it moves to the next highest-impression query that matches. If no
  query matches the page's topic, the page is skipped.
* **Source:** `autopilot.md` section 9.1.
* **Clean-room note:** Not applicable.
* **Settings:** `matching.min_title_relevance_score` (default 0.35, limits
  0.35 to 0.75; a higher floor is stricter about rejecting unrelated top
  queries).
* **Weight:** none (rule).
* **Tests:** a page whose top query matches its title selects that query. A
  page whose top query is unrelated skips that query and selects the second
  query if it matches. A page with no matching queries is skipped.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c14.<number>` (for example
  `methods.c14.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of URL variants collapsed, and how many pages had
  their top query skipped as unrelated.

## Open questions

1. **Title-relevance threshold (C14.3).** The plugin checks whether the top
   query matches the page title by eye without a numeric threshold. The 0.35
   floor is a Meanders default. Do you approve 0.35 as the starting floor?
   Recommendation: approve 0.35 and calibrate against real forum pages.
2. **Method list.** Do you approve the three ported methods (C14.1 to C14.3),
   with C14.4 to C14.10 scheduled for research in Appendix A step 6?
   Recommendation: approve them.
