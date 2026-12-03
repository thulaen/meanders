# Family L9: anchor diversity

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0096)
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

The remaining six methods (L9.5 to L9.10, covering site-wide anchor diversity
scoring and entropy checks across the link graph) were researched in Appendix
A step 6. They are paper-inspired and implemented clean-room in Java. No
method here is proposed, and no weight applies to the four rule checks.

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

## Weight balance (ADR-0017)

L9.1 to L9.4 are rules (`Weight: none (rule)`). The six researched methods L9.5 to L9.10 score anchor variety across the whole link graph. The researched methods have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L9.5 | Anchor-text profile | Paper-inspired (Eiron & McCurley 2003) | 0.17 | 0.05 | 0.27 | 0.31 |
| L9.6 | Anchor entropy | Paper-inspired (Shannon 1948) | 0.17 | 0.05 | 0.27 | 0.31 |
| L9.7 | Anchor-destination fit | Paper-inspired (Craswell et al. 2001) | 0.17 | 0.05 | 0.27 | 0.31 |
| L9.8 | Over-optimization taxonomy check | Paper-inspired (Gyöngyi & Garcia-Molina 2005) | 0.17 | 0.05 | 0.27 | 0.31 |
| L9.9 | Concentration index | Paper-inspired (Simpson 1949) | 0.16 | 0.05 | 0.26 | 0.30 |
| L9.10 | Anchor novelty and rank | Paper-inspired (Vargas & Castells 2011) | 0.16 | 0.05 | 0.26 | 0.30 |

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

### L9.5 Anchor-text profile

* **Origin:** paper-inspired.
* **What it does:** Builds a profile of the anchors that already point at a destination (how short, how often the same words, how many are the page title), so a new anchor can be judged against the existing profile.
* **Sources:** Nadav Eiron and Kevin S. McCurley, "Analysis of anchor text for web search", *Proceedings of SIGIR 2003*, pages 459 to 460 ([DOI](https://doi.org/10.1145/860435.860550)).
* **Clean-room note:** The published idea is that anchor text resembles titles and queries and is short. Meanders builds its own profile from its own link records and compares only inside `{FORUM_ROOT}`.
* **Settings:** `anchor.profile.min_links` (default 3, limits 1 to 50).
* **Weight:** start 0.17, floor 0.05, ceiling 0.27, share cap 0.31.
* **Tests:** a destination with three near-identical anchors has a narrow profile; a destination with fewer links than the minimum has a neutral profile.
* **Verified:** 2026-12-02.

### L9.6 Anchor entropy

* **Origin:** paper-inspired.
* **What it does:** Measures how spread out the anchor wording for a destination is, as a single number. Low entropy means the same words repeat.
* **Sources:** Claude E. Shannon, "A mathematical theory of communication", *The Bell System Technical Journal* 27(3), 1948, pages 379 to 423 ([DOI](https://doi.org/10.1002/j.1538-7305.1948.tb01338.x)).
* **Clean-room note:** The published idea is information entropy. Meanders applies it to normalized anchor strings with its own smoothing and its own target level.
* **Settings:** `anchor.entropy.min_bits` (default 1.5, limits 0.5 to 4.0).
* **Weight:** start 0.17, floor 0.05, ceiling 0.27, share cap 0.31.
* **Tests:** identical anchors give entropy 0; four distinct anchors give 2 bits; below the minimum the new anchor is penalized.
* **Verified:** 2026-12-02.

### L9.7 Anchor-destination fit

* **Origin:** paper-inspired.
* **What it does:** Checks that an anchor describes its destination as people describe it, by comparing the anchor with the destination's title and with the anchors already used for it, and guards against anchors that only match a site-finding pattern.
* **Sources:** Nick Craswell, David Hawking and Stephen Robertson, "Effective site finding using link anchor information", *Proceedings of SIGIR 2001*, pages 250 to 257 ([DOI](https://doi.org/10.1145/383952.383999)).
* **Clean-room note:** The published idea is to use anchors as a description of the target. Meanders uses its own similarity measure (C7) and its own fit levels.
* **Settings:** `anchor.fit.min` (default 0.4, limits 0.1 to 0.9).
* **Weight:** start 0.17, floor 0.05, ceiling 0.27, share cap 0.31.
* **Tests:** an anchor unrelated to its destination scores below the minimum; an anchor close to the title scores high.
* **Verified:** 2026-12-02.

### L9.8 Over-optimization taxonomy check

* **Origin:** paper-inspired.
* **What it does:** Flags anchor patterns that look like keyword stuffing or
  repeated exact-match phrases, using the published classes of boosting
  techniques as a checklist, and enforces both a per-destination exact-match
  anchor cap across the whole forum (matching Part 7, ADR-0096 Gap 144) and a
  global site-wide exact-phrase cap across all destinations so one commercial
  phrase never repeats mechanically across dozens of threads.
* **Sources:** Zoltán Gyöngyi and Hector Garcia-Molina, "Web spam taxonomy", *Proceedings of the First International Workshop on Adversarial Information Retrieval on the Web (AIRWeb 2005)*, pages 39 to 47 ([paper](https://airweb.cse.lehigh.edu/2005/gyongyi.pdf)).
* **Clean-room note:** The published idea is a list of term-spamming techniques. Meanders writes its own checks for repetition and stuffing, and uses them as a score input, not as a spam verdict.
* **Settings:** `anchor.overopt.repeat_max` (default 3 exact repeats per destination across the whole forum, limits 1 to 10), `anchor.overopt.site_phrase_cap` (default 10 exact repeats of one phrase across all destinations, limits 3 to 30).
* **Weight:** start 0.17, floor 0.05, ceiling 0.27, share cap 0.31.
* **Tests:** a fourth exact repeat pointing to one destination across the forum is flagged; exceeding `anchor.overopt.site_phrase_cap` across multiple destinations is flagged; varied descriptive anchors are not.
* **Verified:** 2026-12-03.

### L9.9 Concentration index

* **Origin:** paper-inspired.
* **What it does:** Measures how concentrated anchors are on a few phrases across the whole link graph, with a diversity index that a person can read.
* **Sources:** E. H. Simpson, "Measurement of diversity", *Nature* 163, 1949, page 688 ([DOI](https://doi.org/10.1038/163688a0)).
* **Clean-room note:** The published idea is the chance that two random items are the same kind. Meanders applies it to anchor phrases per topic group with its own grouping.
* **Settings:** `anchor.simpson.max` (default 0.35, limits 0.1 to 0.8).
* **Weight:** start 0.16, floor 0.05, ceiling 0.26, share cap 0.30.
* **Tests:** ten identical anchors give an index of 1; ten distinct give 0.1; above the maximum the group is flagged.
* **Verified:** 2026-12-02.

### L9.10 Anchor novelty and rank

* **Origin:** paper-inspired.
* **What it does:** Scores how new an anchor is compared with those already shown, with a discount for position, so a new anchor in a prominent place counts more.
* **Sources:** Saúl Vargas and Pablo Castells, "Rank and relevance in novelty and diversity metrics for recommender systems", *Proceedings of RecSys 2011*, pages 109 to 116 ([paper](https://castells.github.io/papers/recsys2011.pdf)).
* **Clean-room note:** The published idea is a novelty measure with a rank discount. Meanders uses its own discount curve and its own definition of a shown anchor.
* **Settings:** `anchor.novelty.discount` (default 0.85 per rank, limits 0.5 to 0.99).
* **Weight:** start 0.16, floor 0.05, ceiling 0.26, share cap 0.30.
* **Tests:** a repeated anchor has novelty 0; the first new anchor scores higher than the third.
* **Verified:** 2026-12-02.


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

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve the four ported methods (L9.1 to L9.4)
   and the six researched methods (L9.5 to L9.10) with their starting weights?
   Recommendation: approve them.
