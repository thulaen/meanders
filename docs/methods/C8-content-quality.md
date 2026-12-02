# Family C8: content quality scoring

Status: Draft for owner review
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family scores page quality and prevents a site from developing a
recognizable template footprint across hundreds of articles. Following the
approved research order (Appendix A step 1), this file writes design records
for the five ported owner-designed methods from the plugin's variety rules:

* [ranking-craft.md](../../reference/plugin/skills/seo-cluster/references/ranking-craft.md)
  (section 10, "Variety: no template footprint").

The remaining five method slots (C8.6 to C8.10, covering structural quality,
completeness, depth, engagement, and score calibration) are scheduled for
research in Appendix A step 6. No method here is proposed, and no composite
score or weight applies to these five rule checks.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C8 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Word count range (740–850), H2 count (2–3), sentence rhythm, opening sentence length (15–30 words), and no summary ending (`v3-prompt.md` sections 6 and 7) | C9 |
| H1 length (60 chars), sentence case, declarative form, and distinctness from the linked page's title (`ranking-craft.md` section 5) | C9 and C11 |
| Entity coverage and breadth (`ranking-craft.md` section 2) | C3 |
| Ledger storage and topic-group history (`autopilot.md`) | C19 |

## Comparison window

Every method in C8.1 to C8.5 compares a submitted draft against a recent
baseline:

* **Daily mode (autopilot):** articles recorded in the ledger for the same
  topic group over the last 30 days.
* **Cluster-planning mode (pillar mode):** earlier articles in the same
  cluster.

When no recent articles exist in the window (for example the first article in
a new topic group or cluster), all five variety checks pass by default and
record the draft's measurements as the start of the window.

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision. Here, "stricter" means a longer comparison
window or a tighter limit on repeated patterns.

## Adaptations for Meanders

* **Database ledger instead of spreadsheet.** The plugin checks the ledger's
  titles in column I over the last 30 days. Meanders reads the same history
  from its own ledger tables (part 9), storing each article's word count, H2
  count, opening style tag, normalized title pattern, and closing structure.
* **No article writing.** Meanders never writes or rewrites drafts
  (non-goals). It evaluates a submitted draft against the comparison window
  and returns PASS or WARN results with the conflicting recent articles so
  Claude can adjust the draft.
* **Privacy (ADR-0019).** Examples use neutral topics.

## Methods

### C8.1 Length variety

* **Origin:** owner-designed (port of `ranking-craft.md` section 10,
  "Length").
* **What it does:** Compares the draft's word count (within v3's 740–850 word
  range, checked by C9.2) against recent articles in the comparison window.
  If the draft's word count falls within a narrow band of the previous
  consecutive articles (indicating a repetitive length habit rather than
  using the full 740–850 range), it returns a WARN with the recent word
  counts.
* **Source:** `ranking-craft.md` section 10.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `variety.window_days` (default 30, limits 30 to 90; a longer
  window is stricter), `variety.length_cluster_band_words` (default 15,
  limits 15 to 30; a wider band flags more clustering as repetitive),
  `variety.length_max_consecutive_same_band` (default 2, limits 1 to 2).
* **Weight:** none (rule).
* **Tests:** three consecutive drafts of 790, 795, and 792 words warn. A
  sequence of 755, 835, and 780 words passes. First article in a group
  passes.

### C8.2 Section-count variety

* **Origin:** owner-designed (port of `ranking-craft.md` section 10,
  "Sections").
* **What it does:** Checks the draft's H2 count (2 or 3, enforced by C9.1)
  against recent articles in the comparison window so articles alternate
  between 2 and 3 H2s instead of repeating the same count. If the draft
  repeats the same H2 count more than the allowed consecutive run, it returns
  a WARN.
* **Source:** `ranking-craft.md` section 10.
* **Clean-room note:** Not applicable.
* **Settings:** `variety.window_days` (shared, default 30, limits 30 to 90),
  `variety.h2_max_consecutive_same` (default 2, limits 1 to 2; 1 forces
  strict alternation).
* **Weight:** none (rule).
* **Tests:** three consecutive 3-H2 articles warn. Alternating 2, 3, 2
  passes. First article in a group passes.

### C8.3 Opening-style variety

* **Origin:** owner-designed (port of `ranking-craft.md` section 10,
  "Opening style").
* **What it does:** Tracks rotation across the five v3 opening styles: hard
  fact, precise figure, contrast, common mistake, and direct verdict (all
  still obeying C9.5: a concrete, verified fact in 15–30 words). Claude
  submits the draft's opening style tag (or Meanders classifies it from the
  opening sentence). If the draft repeats the immediately preceding article's
  opening style in the comparison window, it returns a WARN listing the
  recent styles used.
* **Source:** `ranking-craft.md` section 10.
* **Clean-room note:** Not applicable.
* **Settings:** `variety.window_days` (shared, default 30, limits 30 to 90),
  `variety.opening_style_min_gap` (default 1, limits 1 to 4; higher means
  more distinct styles before repeating).
* **Weight:** none (rule).
* **Tests:** two consecutive "common mistake" openings warn. Rotating hard
  fact, precise figure, contrast passes.

### C8.4 Title-pattern variety

* **Origin:** owner-designed (port of `ranking-craft.md` section 10,
  "Title pattern").
* **What it does:** Extracts the structural shape of the draft's H1 (for
  example "X vs Y …", "Why X …", "The one …", "How X …") and checks it
  against all titles recorded in the comparison window (the last 30 days in
  the same topic group, or earlier articles in the cluster). Reusing a title
  shape already used in the window returns a WARN with the matching recent
  title.
* **Source:** `ranking-craft.md` section 10.
* **Clean-room note:** Not applicable.
* **Settings:** `variety.window_days` (shared, default 30, limits 30 to 90).
* **Weight:** none (rule).
* **Tests:** a draft titled "Why copper pipes corrode faster" warns if
  another "Why X …" title appeared in the same topic group 10 days earlier.
  The same shape 35 days earlier passes under the default 30-day window.

### C8.5 Paragraph-rhythm and closing variety

* **Origin:** owner-designed (port of `ranking-craft.md` section 10,
  "Paragraph rhythm and ending").
* **What it does:** Checks that the draft varies where its strongest point
  sits and how its final section closes compared with recent articles in the
  comparison window (while still obeying C9.5's ban on summaries or calls to
  action). It compares the draft's section-length profile (which section is
  longest) and final-paragraph length (in sentences) against recent articles,
  returning a WARN if the same structural profile repeats consecutively.
* **Source:** `ranking-craft.md` section 10.
* **Clean-room note:** Not applicable.
* **Settings:** `variety.window_days` (shared, default 30, limits 30 to 90),
  `variety.profile_max_consecutive_same` (default 2, limits 1 to 2).
* **Weight:** none (rule).
* **Tests:** three consecutive drafts with identical section-length profiles
  and identical final-paragraph sentence counts warn. Varied profiles pass.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c8.<number>` (for example `methods.c8.4`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of PASS and WARN results, and which variety rule
  warned most often.

## Open questions

1. **WARN vs. FAIL for title-pattern reuse (C8.4).** `ranking-craft.md`
   section 10 says "don't reuse a title shape used in the last 30 days".
   Should C8.4 be a WARN (like the other variety checks) or a hard FAIL?
   Recommendation: WARN, because the plugin's `Ranking craft: PASS` checklist
   treats variety as a reviewable editorial check rather than a hard script
   failure.
2. **Method list.** Do you approve the five ported variety methods (C8.1 to
   C8.5), with C8.6 to C8.10 scheduled for research in Appendix A step 6?
   Recommendation: approve them.
