# Family L9: anchor diversity

Status: Draft for owner review
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family keeps internal link anchors varied and natural across the forum
so no destination page develops an over-optimized anchor profile and no
article gives away its own target search through its outgoing anchor.

Following the approved research order (Appendix A step 1), this file writes
design records for the four ported owner-designed methods from the plugin:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (section 11, "Anchor variety" and "Guardrails");
* [v3-prompt.md](../../reference/plugin/skills/seo-cluster/references/v3-prompt.md)
  (section 6, item 8).

The remaining six method slots (L9.5 to L9.10, covering site-wide anchor
diversity scoring and entropy checks across the link graph) are scheduled for
research in Appendix A step 6. No method here is proposed, and no composite
score or weight applies to these four rule checks.

## Related plugin rules owned by other families

These nearby rules belong to other families, so L9 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Anchor minimum length (3+ words), non-generic anchor list, bolding, and no document framing (`v3-prompt.md` section 6 item 8) | C9 (C9.6) |
| Shared close-variant matcher used to detect paraphrases | C6 (C6.5) |
| Choosing anchor text from words already in a source post's sentence (XenForo add-on) | L8 |
| Never linking to a page that competes with the article (`autopilot.md` section 11) | L15 |

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision.

## Adaptations for Meanders

* **Database ledger instead of spreadsheet.** The plugin reads past anchors
  from Ledger column J (and the STATE footer in cluster-planning mode).
  Meanders reads past anchors for each canonical destination URL from its
  ledger and link-graph tables (part 9).
* **Privacy (ADR-0019).** Examples use neutral topics.

## Methods

### L9.1 Per-destination anchor uniqueness

* **Origin:** owner-designed (port of `autopilot.md` section 11 and
  `v3-prompt.md` section 6 item 8).
* **What it does:** Reads every anchor previously used for the destination
  page's canonical URL (C14.1) in the ledger (and in the cluster's history
  for cluster-planning mode). Rejects any proposed anchor that repeats a
  previously used anchor for that destination, ignoring case and surrounding
  whitespace. A repeat is a FAIL.
* **Source:** `autopilot.md` section 11; `v3-prompt.md` section 6 item 8.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. Never repeating an anchor for the same page is fixed.
* **Weight:** none (rule).
* **Tests:** proposing `"how a heat pump is sized"` when that exact phrase
  (or `"How a Heat Pump Is Sized"`) is already recorded for the same
  destination fails. A new phrase passes.

### L9.2 Three-style anchor rotation

* **Origin:** owner-designed (port of `autopilot.md` section 11, "Anchor
  variety").
* **What it does:** Classifies each proposed anchor into one of the plugin's
  three styles relative to the destination page's best search (C14.3):
  * **close:** a natural phrasing of the page's best search;
  * **partial:** part of the best search inside a longer phrase;
  * **descriptive:** what the page gives the reader, in other words.
  Checks that consecutive links to the same destination rotate across styles
  rather than repeating the same style back-to-back. Repeating the same style
  consecutively returns a WARN (and a FAIL if it violates L9.3).
* **Source:** `autopilot.md` section 11.
* **Clean-room note:** Not applicable.
* **Settings:** `anchors.max_consecutive_same_style` (default 1, fixed at 1).
* **Weight:** none (rule).
* **Tests:** a sequence of `close`, `partial`, `descriptive` passes. Two
  consecutive `partial` anchors for the same destination warn.

### L9.3 Close-anchor 30-day cap

* **Origin:** owner-designed (port of `autopilot.md` section 11, "Anchor
  variety").
* **What it does:** Counts `close`-style anchors placed for the destination
  page within the rolling 30-day window. At most one `close`-style anchor is
  allowed per destination page in any 30 days. A second `close`-style anchor
  within the window is a FAIL.
* **Source:** `autopilot.md` section 11.
* **Clean-room note:** Not applicable.
* **Settings:** `anchors.close_style_window_days` (default 30, limits 30 to
  90; a longer window is stricter), `anchors.close_style_max_per_window`
  (default 1, fixed at 1).
* **Weight:** none (rule).
* **Tests:** a second `close`-style anchor 20 days after the first fails. A
  `close`-style anchor 31 days after the first passes.

### L9.4 Anchor separation from article target search

* **Origin:** owner-designed (port of `autopilot.md` section 11,
  "Guardrails").
* **What it does:** Compares the proposed internal-link anchor against the
  source article's own target search using C6.5's close-variant matcher. If
  the anchor matches or closely paraphrases the article's own target search,
  the check returns a FAIL so the article does not point its own primary
  query signal to another page.
* **Source:** `autopilot.md` section 11.
* **Clean-room note:** Not applicable.
* **Settings:** none beyond C6.5's close-variant matcher.
* **Weight:** none (rule).
* **Tests:** an article targeting `"heat pump sizing"` with an outgoing
  anchor `"how to size a heat pump"` fails. An outgoing anchor naming a
  distinct topic passes.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l9.<number>` (for example
  `methods.l9.3`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the distribution of anchor styles (`close`, `partial`,
  `descriptive`), and rejection counts by rule.

## Open questions

1. **Method list.** Do you approve the four ported methods (L9.1 to L9.4),
   with L9.5 to L9.10 scheduled for research in Appendix A step 6?
   Recommendation: approve them.
