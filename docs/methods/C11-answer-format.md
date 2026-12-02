# Family C11: answer format and snippet fit

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family matches a draft's opening, section order, title, and publishing
metadata to the answer format a query needs, using first-party data only.
Following the approved research order (Appendix A step 1), this file writes
design records for the six ported owner-designed methods from the plugin:

* [ranking-craft.md](../../reference/plugin/skills/seo-cluster/references/ranking-craft.md)
  (sections 1, 2, 3, 5, 6, and 9);
* [v3-prompt.md](../../reference/plugin/skills/seo-cluster/references/v3-prompt.md)
  (section 6, items 6 and 7).

Where `ranking-craft.md` and `v3-prompt.md` conflict, `v3-prompt.md` wins.
The remaining four methods (C11.7 to C11.10) were researched in Appendix A
step 6. They are paper-inspired and implemented clean-room in Java. No method
here is proposed, and no weight applies to the six rule checks.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C11 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Entity extraction and topic breadth (`ranking-craft.md` section 2) | C3 |
| Query intent classification (`v3-prompt.md` section 4.2) | C5 |
| H1 length (60 chars), sentence case, no question mark, no FAQ blocks, and opening sentence length (15–30 words) (`v3-prompt.md` section 6) | C9 |
| Primary keyword early in H1 (`natural-keywords.md` section 3) | C10 |
| Title-pattern variety over 30 days (`ranking-craft.md` section 10) | C8 |
| Freshness and dating time-sensitive facts (`ranking-craft.md` sections 1, 7, 11) | C12 |

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision.

## Adaptations for Meanders

* **No live SERP or DataForSEO (ADR-0005).** The plugin inspects live top
  results and People Also Ask boxes to determine the rewarded format and
  related questions. Meanders has no DataForSEO and no live web search. It
  determines the expected answer format from first-party data (Search Console
  query shape, query intent from C5, and existing top-performing forum pages)
  plus any external page summaries Claude submits through MCP tools. Related
  questions come from Search Console query clusters or questions Claude
  submits; live People Also Ask scraping is dropped.
* **No article writing.** Meanders never writes drafts (non-goals). It
  checks submitted drafts, returns PASS or WARN results with reasons, and
  suggests the matching forum section and thread tags from its XenForo index.
* **Privacy (ADR-0019).** Examples use neutral topics. Real forum node names
  live in the XenForo index and settings, never in the repository.

## Weight balance (ADR-0017)

C11.1 to C11.6 are rules (`Weight: none (rule)`). The four researched methods C11.7 to C11.10 score how well an article answers a question. The researched methods have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C11.7 | Answer span extraction | Paper-inspired (Rajpurkar et al. 2016) | 0.25 | 0.08 | 0.35 | 0.40 |
| C11.8 | Retrieve-then-read answer check | Paper-inspired (Chen et al. 2017) | 0.25 | 0.08 | 0.35 | 0.40 |
| C11.9 | Title-term weighting | Paper-inspired (Salton & Buckley 1988) | 0.25 | 0.08 | 0.35 | 0.40 |
| C11.10 | Answer-format classification | Paper-inspired (Kim 2014) | 0.25 | 0.08 | 0.35 | 0.40 |

## Methods

### C11.1 Answer-format match

* **Origin:** owner-designed (port of `ranking-craft.md` section 1).
* **What it does:** Determines the expected answer format for the target
  query — definition, comparison, how-to, list of options, or troubleshooting
  — from first-party query signals (C5) and any submitted reference notes.
  Checks that the draft's opening and structure match that format while
  remaining in v3's paragraph-only form (C9.1). Mismatches return a WARN.
* **Source:** `ranking-craft.md` section 1.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. The five format categories are fixed by the plugin.
* **Weight:** none (rule).
* **Tests:** a "how to …" query paired with a draft that opens with a
  history lesson instead of an outcome and key step warns. A comparison query
  paired with a comparison opening passes.

### C11.2 First-paragraph snippet fit

* **Origin:** owner-designed (port of `ranking-craft.md` section 3).
* **What it does:** Checks that the first paragraph gives the full direct
  answer in 40 to 60 words (suitable for a featured snippet and forum
  preview, while C9.5 enforces 15–30 words on the opening sentence). It also
  checks format-specific opening cues: a definition includes "X is …" within
  the first two sentences; a comparison names the deciding difference and who
  should pick which; a how-to states the outcome and the common mistake. A
  first paragraph outside the word band or missing its format cue returns a
  WARN.
* **Source:** `ranking-craft.md` section 3.
* **Clean-room note:** Not applicable.
* **Settings:** `snippet.first_para_min_words` (default 40, limits 40 to
  48), `snippet.first_para_max_words` (default 60, limits 52 to 60; a
  narrower range is stricter).
* **Weight:** none (rule).
* **Tests:** a 50-word definition paragraph with "X is …" in sentence one
  passes. A 35-word or 68-word first paragraph warns.

### C11.3 Answer above the fold and context ordering

* **Origin:** owner-designed (port of `v3-prompt.md` section 6 items 6–7 and
  `ranking-craft.md` section 6).
* **What it does:** Checks section ordering and background proportion. The
  intro and first H2 must carry the direct answer and information-gain
  points, while background/consensus context sits in a later H2 and takes at
  most 20% ("about a fifth") of the article's word count. Placing background
  before the answer or letting the background section exceed the share cap
  returns a WARN.
* **Source:** `v3-prompt.md` section 6, items 6 and 7; `ranking-craft.md`
  section 6.
* **Clean-room note:** Not applicable.
* **Settings:** `snippet.max_context_section_share` (default 0.20, limits
  0.10 to 0.20; a lower share is stricter).
* **Weight:** none (rule).
* **Tests:** a draft whose final background H2 is 18% of total words passes.
  A draft whose background H2 is 30% of total words warns.

### C11.4 Related-question coverage in body prose

* **Origin:** owner-designed (port of `ranking-craft.md` section 2, adapted
  per ADR-0005).
* **What it does:** Checks that the draft addresses two or three closely
  related questions (sourced from Search Console related queries or
  submitted by Claude) as plain declarative statements of one to three
  sentences each inside body paragraphs. Question headings and FAQ blocks
  remain banned by C9.1 and C9.4. Fewer than two related questions answered
  returns a WARN.
* **Source:** `ranking-craft.md` section 2.
* **Clean-room note:** Not applicable.
* **Settings:** `snippet.min_related_questions` (default 2, limits 2 to 3;
  requiring more is stricter), `snippet.max_answer_sentences` (default 3,
  limits 1 to 3).
* **Weight:** none (rule).
* **Tests:** a draft answering two related questions in two-sentence body
  statements passes. A draft answering zero related questions warns.

### C11.5 Title (H1) fit and distinctness

* **Origin:** owner-designed (port of `ranking-craft.md` section 5).
* **What it does:** Checks that the draft's H1 is clearly distinct from the
  linked page's title (in both cluster-planning and daily modes) so readers
  and search engines can tell the two pages apart. (H1 length, sentence case,
  and non-question form are checked by C9.4; primary keyword position is
  checked by C10.6; 30-day title-pattern variety is checked by C8.4.) High
  lexical or semantic overlap with the linked page's title returns a FAIL.
* **Source:** `ranking-craft.md` section 5.
* **Clean-room note:** Not applicable.
* **Settings:** `snippet.max_title_similarity_to_linked` (default 0.60,
  limits 0.30 to 0.60; a lower ceiling is stricter).
* **Weight:** none (rule).
* **Tests:** an H1 that reuses most of the linked page's title fails. A
  distinct H1 addressing a specific angle passes.

### C11.6 Publishing notes (forum section, tags, thread title)

* **Origin:** owner-designed (port of `ranking-craft.md` section 9).
* **What it does:** Produces and validates the publishing notes for the
  owner: the XenForo forum section (node) whose topic best matches the draft
  (so related threads cluster together), three to five thread tags drawn from
  the article's main entities (C3), and the thread title (the H1, unchanged).
  Missing section, tag count outside 3–5, or a thread title that differs from
  the H1 returns a FAIL.
* **Source:** `ranking-craft.md` section 9.
* **Clean-room note:** Not applicable.
* **Settings:** `publishing.min_tags` (default 3, limits 3 to 4),
  `publishing.max_tags` (default 5, limits 4 to 5).
* **Weight:** none (rule).
* **Tests:** a matching forum node, four entity tags, and exact H1 pass.
  Two tags or a modified thread title fails.

### C11.7 Answer span extraction

* **Origin:** paper-inspired.
* **What it does:** Finds the span of text in an article that best answers a question and scores how short and direct that span is, so the opening of the article can be checked against it.
* **Sources:** Pranav Rajpurkar, Jian Zhang, Konstantin Lopyrev and Percy Liang, "SQuAD: 100,000+ questions for machine comprehension of text", *Proceedings of EMNLP 2016*, pages 2383 to 2392 ([DOI](https://doi.org/10.18653/v1/D16-1264)).
* **Clean-room note:** The published idea is to find an answer as a start and end position in a passage. Meanders uses its own reader model (part 21) and its own scoring of span length.
* **Settings:** `answer.span.max_words` (default 60, limits 15 to 200).
* **Weight:** start 0.25, floor 0.08, ceiling 0.35, share cap 0.40.
* **Tests:** a question answered in the first paragraph gets a short span near the top; a question not answered returns no span.
* **Verified:** 2026-12-02.

### C11.8 Retrieve-then-read answer check

* **Origin:** paper-inspired.
* **What it does:** Checks that the answer can be found inside the article by first finding the best passages and then reading them, the way a reader or a search feature would.
* **Sources:** Danqi Chen, Adam Fisch, Jason Weston and Antoine Bordes, "Reading Wikipedia to answer open-domain questions", *Proceedings of ACL 2017*, pages 1870 to 1879 ([DOI](https://doi.org/10.18653/v1/P17-1171)).
* **Clean-room note:** The published idea is a retriever followed by a reader. Meanders runs the pair on one article at a time, with its own models, and never calls a live search.
* **Settings:** `answer.read.passages` (default 3, limits 1 to 10).
* **Weight:** start 0.25, floor 0.08, ceiling 0.35, share cap 0.40.
* **Tests:** an article with a clear answer passes; an article that only mentions the topic fails.
* **Verified:** 2026-12-02.

### C11.9 Title-term weighting

* **Origin:** paper-inspired.
* **What it does:** Weighs the words in a title by how well they tell this page from others, so a title can be checked for distinctness against the other titles in the topic group.
* **Sources:** Gerard Salton and Christopher Buckley, "Term-weighting approaches in automatic text retrieval", *Information Processing & Management* 24(5), 1988, pages 513 to 523 ([DOI](https://doi.org/10.1016/0306-4573(88)90021-0)).
* **Clean-room note:** The published idea is term frequency with an inverse document frequency weight. Meanders computes it over its own titles and applies it to C11.5.
* **Settings:** `answer.title.min_distinct` (default 0.5, limits 0.1 to 0.9).
* **Weight:** start 0.25, floor 0.08, ceiling 0.35, share cap 0.40.
* **Tests:** two titles with the same key words have a low distinctness; a title with a unique key word has a high one.
* **Verified:** 2026-12-02.

### C11.10 Answer-format classification

* **Origin:** paper-inspired.
* **What it does:** Classifies the best format for an answer (short paragraph, list, steps, table, comparison) from the question text, so C11.1 can check the match.
* **Sources:** Yoon Kim, "Convolutional neural networks for sentence classification", *Proceedings of EMNLP 2014*, pages 1746 to 1751 ([DOI](https://doi.org/10.3115/v1/D14-1181)).
* **Clean-room note:** The published idea is a convolutional classifier over word vectors. Meanders trains its own small classifier on its own labels (C15, C5) and may use a simpler model if it scores as well.
* **Settings:** `answer.format.min_confidence` (default 0.6, limits 0.3 to 0.95).
* **Weight:** start 0.25, floor 0.08, ceiling 0.35, share cap 0.40.
* **Tests:** a how-to question maps to steps; a comparison question maps to a table or list; low confidence returns "no format".
* **Verified:** 2026-12-02.


## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c11.<number>` (for example
  `methods.c11.2`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of PASS, WARN, and FAIL results, and which rule failed
  or warned most often.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Title distinctness threshold (C11.5).** The plugin requires the H1 to be
   "distinct from the linked page's title" without naming a numeric
   threshold. The 0.60 similarity ceiling is a Meanders default. Do you
   approve 0.60 as the starting ceiling? Recommendation: approve 0.60 and
   tune from real drafts if needed.
2. **Method list.** Do you approve the six ported methods (C11.1 to C11.6)
   and the four researched methods (C11.7 to C11.10) with their starting
   weights? Recommendation: approve them.
