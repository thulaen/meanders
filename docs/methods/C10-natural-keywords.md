# Family C10: natural keyword handling

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

Search queries from Search Console are fragments, not sentences. People type
missing words, broken grammar, typos, odd word order, and stray location or
year tokens. This family ports the plugin's rules for cleaning raw queries,
checking how they fit into natural sentences, and checking where they appear
in a draft.

Nine methods in this family port rules from the owner's plugin:

* [natural-keywords.md](../../reference/plugin/skills/seo-cluster/references/natural-keywords.md)
  (sections 1 to 5);
* [v3-prompt.md](../../reference/plugin/skills/seo-cluster/references/v3-prompt.md)
  (sections 4.2, 5, and 8 part 4).

Where `natural-keywords.md` and `v3-prompt.md` differ, `v3-prompt.md` wins.
Following the approved research order (Appendix A step 1), this file writes
design records for the nine ported owner-designed methods. The tenth method
(C10.10) was researched in Appendix A step 6. It is paper-inspired and
implemented clean-room in Java. No method here is proposed, and no weight
applies to the nine rules.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C10 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Dropping candidates that the pillar or site already covers, or near-duplicates of a kept keyword (`v3-prompt.md` section 4.2) | C6 |
| Dropping candidates with a different search intent (`v3-prompt.md` section 4.2) | C5 and C13 |
| H1 length, sentence case, and declarative form (`v3-prompt.md` section 6 item 4) | C9 |
| Internal link anchor text never matching or paraphrasing the article's own target search | L9 |

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision. Here, "stricter" means rejecting at least
every raw query, placement, or stacking violation the plugin rejects.

## Adaptations for Meanders

* **No DataForSEO (ADR-0005).** The plugin pulls raw keyword strings from
  DataForSEO and Search Console. Meanders has no DataForSEO, so C10 works on
  Search Console queries and any candidate list that Claude submits through
  the MCP tools. Volume and keyword difficulty columns in the report are
  omitted or left blank when absent; Meanders never invents metrics.
* **No article writing.** Meanders never writes or rewrites articles
  (non-goals). For mechanical checks (junk filtering, token stripping,
  placement counts, stacking, exact-phrase repetition, and reporting),
  Meanders returns structured PASS, WARN, or FAIL results and cleaned
  candidate suggestions. For judgment checks (such as whether a sentence
  sounds like a search box when read aloud), Meanders flags mechanical
  signals and leaves the final edit to Claude.
* **Privacy (ADR-0019).** Examples use neutral topics. Any site-specific
  brand or competitor exclusion list lives in settings, never in the
  repository.

## Weight balance (ADR-0017)

C10.1 to C10.9 are rules (`Weight: none (rule)`). The one researched method C10.10 is the only scoring method in this family, so its starting weight is the whole share of 1.00. The researched methods have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C10.10 | Probabilistic naturalness score | Paper-inspired (Lau et al. 2017) | 1.00 | 0.30 | 1.00 | 1.00 |

## Methods

### C10.1 Raw query junk and brand filter

* **Origin:** owner-designed (port of `natural-keywords.md` section 1 and
  `v3-prompt.md` section 4.2).
* **What it does:** Filters raw candidate queries before planning or writing.
  It drops any query that is an identifier (for example a numeric or
  alphanumeric ID), a domain name, or junk; any query that names a brand or
  competitor on the exclusion list; any query that covers something the
  article will not address; and any query that cannot be turned into a
  grammatical phrase without losing its meaning. Dropped candidates are
  returned with a short reason code.
* **Source:** `natural-keywords.md` section 1; `v3-prompt.md` section 4.2.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `keywords.brand_exclusion_list` (default empty in repo,
  populated in encrypted site settings; can only be extended, never used to
  bypass junk rules).
* **Weight:** none (rule).
* **Tests:** a bare domain name is dropped as junk. A numeric ID is dropped
  as junk. A configured competitor brand is dropped. A normal topical query
  passes.

### C10.2 Grammar, article, plural and typo cleanup

* **Origin:** owner-designed (port of `natural-keywords.md` section 1).
* **What it does:** Normalizes a kept raw query into a clean base phrase
  before it is used as a writing target. It restores missing articles,
  prepositions, possessives, and plurals; corrects capitalization of known
  product or technical names; strips stray quotation marks or broken
  punctuation; and corrects spelling typos. A raw typo is never copied
  verbatim to "match" a search.
* **Source:** `natural-keywords.md` section 1.
* **Clean-room note:** Not applicable.
* **Settings:** `keywords.canonical_capitalization` (configurable dictionary
  of product and technical capitalizations, default empty in repo).
* **Weight:** none (rule).
* **Tests:** a query with a typo is corrected and never returned verbatim. A
  fragment missing an article ("what is millisecond") is flagged for article
  restoration. Stray surrounding quotation marks are stripped.

### C10.3 Location and year token stripping

* **Origin:** owner-designed (port of `natural-keywords.md` section 1).
* **What it does:** Detects trailing or stray location tokens (such as a
  country code) and year tokens in a raw query. Unless the article's topic
  metadata marks the piece as specifically about that place or year, the
  method strips the stray token from the target phrase and flags any draft
  that copies the raw token unnaturally.
* **Source:** `natural-keywords.md` section 1.
* **Clean-room note:** Not applicable.
* **Settings:** `keywords.strip_stray_location_tokens` (default true, cannot
  be set false), `keywords.strip_stray_year_tokens` (default true, cannot be
  set false).
* **Weight:** none (rule).
* **Tests:** "heat pump cost per month us" strips the trailing location token
  when the topic is not US-specific, and keeps it when marked US-specific. A
  stray year token is stripped when the topic is evergreen.

### C10.4 Natural fitting transforms

* **Origin:** owner-designed (port of `natural-keywords.md` section 2 and
  `v3-prompt.md` section 5).
* **What it does:** Recognizes valid natural realizations of a target keyword
  in a draft so that placement checks (C10.6 and C10.7) do not force verbatim
  matching. A placement matches when the draft inflects the keyword, reorders
  its words, adds articles or prepositions, splits it across a clause, swaps
  one modifier for a natural synonym while keeping the head noun, or directly
  answers a question query without repeating the question words verbatim.
* **Source:** `natural-keywords.md` section 2; `v3-prompt.md` section 5.
* **Clean-room note:** Not applicable.
* **Settings:** `keywords.max_clause_split_tokens` (default 12, limits 4 to
  12; a shorter window is stricter for counting a split match).
* **Weight:** none (rule).
* **Tests:** an inflected form counts as a valid placement. A reordered
  phrase ("sizing chart for a heat pump" for "heat pump sizing chart") counts
  as a valid placement. A swapped modifier with the same head noun counts.

### C10.5 Prohibited raw-query and stacking patterns

* **Origin:** owner-designed (port of `natural-keywords.md` section 2 and
  `v3-prompt.md` section 5).
* **What it does:** Checks a draft for four prohibited keyword patterns. Any
  violation is a FAIL:
  * placing a raw search-query string verbatim in quotation marks just to
    "use" it;
  * placing a raw ungrammatical query string verbatim in body prose;
  * stacking two target keywords (primary or secondary) in the same sentence
    or in neighboring (back-to-back) sentences;
  * using the exact same phrasing of a target keyword more than once in the
    article.
* **Source:** `natural-keywords.md` section 2; `v3-prompt.md` section 5.
* **Clean-room note:** Not applicable.
* **Settings:** `keywords.min_sentence_gap` (default 2, meaning at least one
  non-keyword sentence between placements; limits 2 to 4, so a larger gap is
  stricter).
* **Weight:** none (rule).
* **Tests:** two target keywords in one sentence fail. Two target keywords in
  adjacent sentences fail. Two target keywords separated by one sentence pass.
  A raw query wrapped in quotation marks fails. The exact same phrasing used
  twice fails.

### C10.6 Primary keyword placement

* **Origin:** owner-designed (port of `natural-keywords.md` section 3 and
  `v3-prompt.md` section 5).
* **What it does:** Checks placement of the article's single primary keyword
  (using C10.4 natural matching). A natural variant must appear in the H1
  (ideally in the first half; appearing only in the second half is a WARN),
  once in the first 100 words as part of the direct answer, and once more in
  the body. At most one H2 may hold a target keyword, and only when it reads
  naturally. Missing a required placement or placing target keywords in two
  or more H2s is a FAIL.
* **Source:** `natural-keywords.md` section 3; `v3-prompt.md` section 5.
* **Clean-room note:** Not applicable.
* **Settings:** `keywords.intro_window_words` (default 100, limits 50 to 100;
  a smaller window is stricter), `keywords.max_h2_with_keywords` (default 1,
  limits 0 to 1).
* **Weight:** none (rule).
* **Tests:** primary keyword in the first half of H1, at word 45, and once in
  the body passes. Missing from the first 100 words fails. Target keywords in
  two H2s fail. Primary keyword only in the second half of H1 gives a WARN.

### C10.7 Secondary keyword placement and spread

* **Origin:** owner-designed (port of `natural-keywords.md` section 3 and
  `v3-prompt.md` sections 4.2 and 5).
* **What it does:** Checks the secondary keyword set and its distribution.
  The target set has one primary and five to eight secondaries. Each
  secondary appears once, or twice at most, in different sections. Close
  variants and synonyms used for flow are not counted against the cap. No
  keyword density target is enforced; fewer, better placements beat more.
  Using a secondary more than twice, or placing both occurrences of a
  secondary in the same section, is a FAIL.
* **Source:** `natural-keywords.md` section 3; `v3-prompt.md` sections 4.2
  and 5.
* **Clean-room note:** Not applicable.
* **Settings:** `keywords.secondary_min_count` (default 5, limits 5 to 6),
  `keywords.secondary_max_count` (default 8, limits 6 to 8),
  `keywords.secondary_max_uses` (default 2, limits 1 to 2).
* **Weight:** none (rule).
* **Tests:** five secondaries each used once in different sections pass. A
  secondary used three times fails. A secondary used twice in the same
  section fails. Nine secondaries in the target set fail.

### C10.8 Read-aloud naturalness gate

* **Origin:** owner-designed (port of `natural-keywords.md` section 4 and
  `v3-prompt.md` section 5).
* **What it does:** Checks whether any sentence carrying a target keyword
  reads like a search box or filler inserted only to hold a keyword. Because
  naturalness is a human judgment, Meanders flags mechanical warning signs
  (such as verbatim multi-word query fragments with missing function words,
  or short standalone sentences whose only content words are the keyword) as
  WARN and requires Claude to apply the read-aloud test: if the sentence
  sounds like a search box, rewrite it; if removing the keyword improves the
  sentence, delete the sentence and drop the keyword.
* **Source:** `natural-keywords.md` section 4; `v3-prompt.md` section 5.
* **Clean-room note:** Not applicable.
* **Settings:** none. The rule is a fixed editorial gate.
* **Weight:** none (rule).
* **Tests:** a sentence containing an unedited broken-grammar query fragment
  warns. A normal natural sentence passes.

### C10.9 Keyword usage reporting

* **Origin:** owner-designed (port of `natural-keywords.md` section 5 and
  `v3-prompt.md` section 8 part 4).
* **What it does:** Produces the structured keyword summary data for Claude's
  delivery block. For every kept keyword, it records the exact raw query
  string, its role (primary or secondary), the exact phrasing as written in
  the article, and where it appears (H1, intro, H2 number, or body section).
  For dropped candidates (up to 10), it records the raw query and a short
  reason (intent mismatch, duplicate, pillar overlap, unnatural, off-topic,
  brand, or junk).
* **Source:** `natural-keywords.md` section 5; `v3-prompt.md` section 8
  part 4.
* **Clean-room note:** Not applicable.
* **Settings:** `keywords.max_unused_reported` (default 10, limits 1 to 10).
* **Weight:** none (rule).
* **Tests:** every kept keyword appears in the report with its raw string,
  role, as-written phrasing, and location. Dropped candidates include a
  reason code and are capped at 10.

### C10.10 Probabilistic naturalness score

* **Origin:** paper-inspired.
* **What it does:** Scores how natural a keyword phrase sounds in a sentence from a language model's probability of the phrase, adjusted for its length and word rarity, so awkward stuffed phrases score low. It is a score, and the C10.8 gate stays a rule.
* **Sources:** Jey Han Lau, Alexander Clark and Shalom Lappin, "Grammaticality, acceptability, and probability: a probabilistic view of linguistic knowledge", *Cognitive Science* 41(5), 2017, pages 1202 to 1241 ([DOI](https://doi.org/10.1111/cogs.12414)).
* **Clean-room note:** The published idea is to turn language-model probability into an acceptability score with length and frequency corrections. Meanders uses its own model from part 21 and its own correction and cut-off.
* **Settings:** `keywords.natural.min_score` (default 0.5, limits 0.2 to 0.9).
* **Weight:** start 1.00 (the only scoring method), floor 0.30, ceiling 1.00, share cap 1.00.
* **Tests:** a fluent phrase scores above an awkward one in the same sentence; the same phrase scores the same in two runs.
* **Verified:** 2026-12-02.


## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c10.<number>` (for example
  `methods.c10.5`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of PASS, WARN, and FAIL results, and which rule failed
  most often.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Tenth method (C10.10).** Nine methods port the plugin's natural keyword
   rules. The tenth method (C10.10) is a researched, paper-inspired naturalness score.
   Do you approve it with its starting weight? Recommendation: approve it.
2. **Method list.** Do you approve the nine ported methods (C10.1 to C10.9)?
   Recommendation: approve them.
