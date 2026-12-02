# Family C8: content quality scoring

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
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

The remaining five methods (C8.6 to C8.10, covering template footprint and
variety across articles) were researched in Appendix A step 6. They are
paper-inspired and implemented clean-room in Java. No method here is
proposed, and no weight applies to the five rule checks.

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

## Weight balance (ADR-0017)

C8.1 to C8.5 are rules (`Weight: none (rule)`). The five researched methods C8.6 to C8.10 measure template footprint and variety across articles. The researched methods have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C8.6 | Shingle resemblance | Paper-inspired (Broder 1997) | 0.20 | 0.06 | 0.30 | 0.35 |
| C8.7 | Fingerprint near-duplicates | Paper-inspired (Manku et al. 2007) | 0.20 | 0.06 | 0.30 | 0.35 |
| C8.8 | Readability spread | Paper-inspired (Flesch 1948) | 0.20 | 0.06 | 0.30 | 0.35 |
| C8.9 | Lexical diversity | Paper-inspired (McCarthy & Jarvis 2010) | 0.20 | 0.06 | 0.30 | 0.35 |
| C8.10 | Style distance | Paper-inspired (Burrows 2002) | 0.20 | 0.06 | 0.30 | 0.35 |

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

### C8.6 Shingle resemblance

* **Origin:** paper-inspired.
* **What it does:** Compares articles by the sets of short word sequences they share, so articles built from one template resemble each other.
* **Sources:** Andrei Z. Broder, "On the resemblance and containment of documents", *Proceedings of Compression and Complexity of SEQUENCES 1997*, pages 21 to 29.
* **Clean-room note:** The published idea is resemblance from overlapping word sequences (shingles). Meanders uses its own shingle length and compares only articles written under the plan.
* **Settings:** `variety.shingle.size` (default 5 words, limits 3 to 10), `variety.shingle.max_resemblance` (default 0.3, limits 0.05 to 0.7).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** two articles from one template have a high resemblance; unrelated articles have a low one.
* **Verified:** 2026-12-02.

### C8.7 Fingerprint near-duplicates

* **Origin:** paper-inspired.
* **What it does:** Compresses each article into a short fingerprint and finds articles whose fingerprints differ in only a few bits, which is a cheap check across many articles.
* **Sources:** Gurmeet Singh Manku, Arvind Jain and Anish Das Sarma, "Detecting near-duplicates for web crawling", *Proceedings of WWW 2007*, pages 141 to 150 ([DOI](https://doi.org/10.1145/1242572.1242592)).
* **Clean-room note:** The published idea is a similarity-preserving fingerprint with a bit-distance test. Meanders writes its own fingerprint in Java and uses it only as a fast filter before C8.6 (C7 owns general near-duplicate detection).
* **Settings:** `variety.fp.bits` (default 64, limits 32 to 128), `variety.fp.max_distance` (default 3, limits 1 to 10).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** a copy with a small edit is within the distance; a different article is not.
* **Verified:** 2026-12-02.

### C8.8 Readability spread

* **Origin:** paper-inspired.
* **What it does:** Measures how reading difficulty varies across articles, so every article does not sit at the same level.
* **Sources:** Rudolf Flesch, "A new readability yardstick", *Journal of Applied Psychology* 32(3), 1948, pages 221 to 233 ([DOI](https://doi.org/10.1037/h0057532)).
* **Clean-room note:** The published idea is a score from sentence length and word length. Meanders uses its own syllable counting and only for English; other languages use their own settings from C16.
* **Settings:** `variety.read.min_spread` (default 5 points, limits 1 to 30).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** ten articles all at one level have a spread near zero; mixed levels have a larger spread.
* **Verified:** 2026-12-02.

### C8.9 Lexical diversity

* **Origin:** paper-inspired.
* **What it does:** Measures how varied an article's vocabulary is, in a way that does not depend on its length, so very repetitive writing is noticed.
* **Sources:** Philip M. McCarthy and Scott Jarvis, "MTLD, vocd-D, and HD-D: a validation study of sophisticated approaches to lexical diversity assessment", *Behavior Research Methods* 42(2), 2010, pages 381 to 392 ([DOI](https://doi.org/10.3758/BRM.42.2.381)).
* **Clean-room note:** The published idea is a length-independent diversity measure. Meanders writes its own version of the sequential measure and its own threshold.
* **Settings:** `variety.lex.min` (default 60, limits 20 to 120).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** a text that repeats one sentence scores low; a varied text scores high; scores of long and short texts of similar style agree.
* **Verified:** 2026-12-02.

### C8.10 Style distance

* **Origin:** paper-inspired.
* **What it does:** Measures how far an article's style is from the average style of the other articles, from the frequencies of its most common words, so a house style that is too uniform is visible.
* **Sources:** John Burrows, "'Delta': a measure of stylistic difference and a guide to likely authorship", *Literary and Linguistic Computing* 17(3), 2002, pages 267 to 287 ([DOI](https://doi.org/10.1093/llc/17.3.267)).
* **Clean-room note:** The published idea is a distance on standardized frequencies of common words. Meanders uses its own word list per language and uses the distance only for variety, not to identify authors.
* **Settings:** `variety.style.words` (default 150, limits 50 to 500).
* **Weight:** start 0.20, floor 0.06, ceiling 0.30, share cap 0.35.
* **Tests:** two articles by the same template have a small distance; mixed articles have a larger one.
* **Verified:** 2026-12-02.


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

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **WARN vs. FAIL for title-pattern reuse (C8.4).** `ranking-craft.md`
   section 10 says "don't reuse a title shape used in the last 30 days".
   Should C8.4 be a WARN (like the other variety checks) or a hard FAIL?
   Recommendation: WARN, because the plugin's `Ranking craft: PASS` checklist
   treats variety as a reviewable editorial check rather than a hard script
   failure.
2. **Method list.** Do you approve the five ported variety methods (C8.1 to
   C8.5) and the five researched methods (C8.6 to C8.10) with their starting
   weights? Recommendation: approve them.
