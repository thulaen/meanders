# Family C12: freshness and decay

Status: Draft for owner review
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family detects time-sensitive claims and short-lived topics, ensures
date-sensitive facts carry their date or version, and keeps short-lived
articles from being chosen later as Expansion targets. Following the approved
research order (Appendix A step 1), this file writes design records for the
three ported owner-designed methods from the plugin:

* [ranking-craft.md](../../reference/plugin/skills/seo-cluster/references/ranking-craft.md)
  (sections 1, 7, and 11 "Short-lived topics").

The remaining seven method slots (C12.4 to C12.10, covering outdated page
detection and decay scoring across the forum) are scheduled for research in
Appendix A step 6. No method here is proposed, and no composite score or
weight applies to these three rule checks.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C12 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Stripping stray year tokens from raw queries unless the topic is about that year (`natural-keywords.md` section 1) | C10 |
| Selecting Expansion linked pages from the ledger (`autopilot.md` section 9.5) | C13 (consumes the short-lived flag from C12.3) |
| Ledger storage and schema (`autopilot.md`) | C19 |
| Linked-page health check (detecting outdated linked pages before linking) | L17 |

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision.

## Adaptations for Meanders

* **No live SERP (ADR-0005).** In `ranking-craft.md` section 1, the plugin
  checks whether live top results are recent or mention versions, years, or
  prices. Meanders has no live web search; it inspects the draft's own
  claims, Search Console query tokens, and any reference pages Claude submits
  through MCP tools.
* **Database ledger instead of spreadsheet.** The plugin writes `"short-lived"`
  into column O of the ledger sheet. Meanders stores a structured boolean
  flag on the ledger record (part 9).
* **No article writing.** Meanders never writes or rewrites drafts
  (non-goals). It flags undated time-sensitive claims and short-lived topics
  so Claude can date them or choose an evergreen angle.
* **Privacy (ADR-0019).** Examples use neutral topics.

## Methods

### C12.1 Date-sensitive fact dating and versioning

* **Origin:** owner-designed (port of `ranking-craft.md` sections 1 and 7).
* **What it does:** Scans a submitted draft for time-sensitive or
  version-sensitive statements (prices, software or firmware versions,
  current-year figures, or release specifications) and checks that each one
  states its date or version in plain words (for example "as of the 2026
  firmware") and what it applies to. Undated time-sensitive claims return a
  WARN with the offending sentences.
* **Source:** `ranking-craft.md` sections 1 and 7.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `freshness.extra_time_sensitive_patterns` (optional list of
  extra regex or phrase triggers; can be extended and never shortened).
* **Weight:** none (rule).
* **Tests:** a price or firmware spec with "as of 2026" passes. A bare
  current price or version claim with no date or version qualifier warns.

### C12.2 Short-lived topic detection and evergreen preference

* **Origin:** owner-designed (port of `ranking-craft.md` section 11,
  "Short-lived topics").
* **What it does:** Evaluates a candidate topic or draft for short-lived
  signals: product generations, rumors, prices, one-off events, or "this
  year's" lists. When detected, it returns a WARN recommending an evergreen
  angle (for example how a specification affects use rather than a rumor or
  leak itself). If the topic proceeds as time-bound, every time-sensitive
  fact in the draft must pass C12.1 without warnings; otherwise the check
  returns a FAIL.
* **Source:** `ranking-craft.md` section 11.
* **Clean-room note:** Not applicable.
* **Settings:** `freshness.short_lived_categories` (default: product
  generations, rumors, prices, events, current-year lists; can be extended
  and never shortened).
* **Weight:** none (rule).
* **Tests:** a rumor or "best of 2026" topic triggers a short-lived WARN. A
  time-bound draft with undated facts fails. A time-bound draft where every
  time-sensitive fact is dated passes with the short-lived marker.

### C12.3 Short-lived ledger tagging for expansion exclusion

* **Origin:** owner-designed (port of `ranking-craft.md` section 11,
  "Short-lived topics").
* **What it does:** When a written article is marked short-lived by C12.2 (or
  by Claude), sets the `short_lived` flag on its ledger record (replacing the
  plugin's column O note). Family C13 reads this flag and excludes any
  `short_lived` article from being chosen as an Expansion linked page later.
  Clearing the flag requires an explicit owner override.
* **Source:** `ranking-craft.md` section 11.
* **Clean-room note:** Not applicable.
* **Settings:** none. The exclusion rule is fixed by the plugin.
* **Weight:** none (rule).
* **Tests:** a short-lived article is stored with `short_lived = true` and is
  excluded by C13's Expansion candidate query. An evergreen article has
  `short_lived = false` and remains eligible.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c12.<number>` (for example
  `methods.c12.2`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of PASS, WARN, and FAIL results, and how many articles
  were tagged `short_lived`.

## Open questions

1. **Method list.** Do you approve the three ported methods (C12.1 to C12.3),
   with C12.4 to C12.10 scheduled for research in Appendix A step 6?
   Recommendation: approve them.
