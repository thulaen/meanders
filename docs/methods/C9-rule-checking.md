# Family C9: rule checking and readability

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

The plugin has a rule checker that measures the article rules of the "v3"
prompt on every draft. Meanders ports it, so Claude can submit a draft to an
MCP tool and get the same measurements back. Meanders never writes articles
(non-goals). It only measures drafts that Claude submits.

All 10 methods in this family port the checker. They come from:

* the checker script
  ([check_article.py](../../reference/plugin/skills/seo-cluster/scripts/check_article.py)),
  which is a reference file that is read and never run, and which Meanders
  never runs (no Python anywhere);
* the article spec and the voice rules in
  [v3-prompt.md](../../reference/plugin/skills/seo-cluster/references/v3-prompt.md)
  (sections 6 and 7);
* [SKILL.md](../../reference/plugin/skills/seo-cluster/SKILL.md), section 5,
  which says how the checker's results are used.

No method in this family is a patent- or paper-inspired method, and no method
is proposed. No composite score exists, so no weights apply.

## How the checker works

* **Input:** the article text only, from the first heading to the last
  sentence, and the mode. In **cluster-planning mode** (the plugin's "pillar
  mode") the caller also gives the pillar URL. In **daily mode** (the plugin's
  "autopilot mode") the caller gives the forum root.
* **Output:** one result for each check, with a status of PASS, WARN or FAIL,
  and a detail line. The totals are the number of FAIL and WARN results. The
  checker's exit status is a failure when any check fails.
* **Use:** every FAIL is fixed and the draft is checked again until there are
  no FAILs. The only allowed exception is the research link check (item 9),
  when the research link is skipped and the check block says so. Every WARN is
  read and fixed unless there is a good reason, which the check block states
  (SKILL.md section 5).
* **Limit:** the checker measures form, not substance. It can't judge
  accuracy, information gain, keyword placement or whether the voice reads
  human, so those need full attention elsewhere (families C1 and C10).

The check block in the plugin reports "Word count: N (script)" and "Rule
checker: 0 FAIL, n WARN (script)". Claude writes those lines. Meanders supplies
the numbers.

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision. Here, "stricter" means that the check fails
or warns on at least everything it did before. Lists of banned words or
phrases can be extended and can't be shortened.

## Adaptations for Meanders

* The checker is written in Java as part of the content methods engine. The
  Python script is a reference only.
* The reference script can't be run to produce expected results. Parity tests
  therefore use fixtures that are derived by hand from the script's code and
  from the rules, and each fixture states which rule it tests.
* The script reads one file. Meanders receives the article text through the
  MCP tool. The plugin's step of writing the article to a file in the working
  directory doesn't apply.
* The script's default forum root is a placeholder here, as everywhere in the
  catalog (ADR-0019). Meanders takes the forum root from settings.
* The script's check that no link points to the site's domain outside the
  forum root uses the site domain from settings.

## Methods

### C9.1 Structure (spec item 1)

* **Origin:** owner-designed (port of the checker, item 1, and `v3-prompt.md`
  section 6, item 1).
* **What it does:** Checks the shape of the article. There must be exactly one
  first-level heading and two or three second-level headings. No heading below
  the second level is allowed. No paragraph may contain a bullet or numbered
  list line, a quoted block (a line starting with `>`) or a table (a line
  starting with `|`). The words "FAQ" or "frequently asked" may not appear
  anywhere. Nothing may come before the first-level heading. Any problem is a
  FAIL.
* **Source:** the checker, item 1; `v3-prompt.md`, section 6, item 1.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. The counts are fixed by the plugin's rules.
* **Weight:** none (rule).
* **Tests:** one first-level heading and two second-level headings pass. Four
  second-level headings fail. A bullet line fails. A table line fails. The
  word "FAQ" in the body fails. Text before the first heading fails.

### C9.2 Length (spec item 2)

* **Origin:** owner-designed (port of item 2).
* **What it does:** Counts the words from the first heading to the end and
  requires 740 to 850. Before counting, link syntax is replaced by its anchor
  text, bold and italic markers are removed, and the heading markers at the
  start of lines are removed. A word is a run of letters and digits, with apostrophes
  and hyphens allowed inside it. A count outside the range is a FAIL, and the
  count is reported in every case. The plugin's check block carries the count.
* **Source:** the checker, item 2; `v3-prompt.md`, section 6, item 2.
* **Clean-room note:** Not applicable.
* **Settings:** `article.min_words` (default 740, limits 740 to 795),
  `article.max_words` (default 850, limits 795 to 850). A narrower range is
  stricter.
* **Weight:** none (rule).
* **Tests:** 739 and 851 words fail. 740 and 850 pass. A link counts as its
  anchor words only. A hyphenated word counts as one word.

### C9.3 Paragraphs (spec item 3)

* **Origin:** owner-designed (port of item 3).
* **What it does:** Splits the text into sentences and counts them in each
  paragraph. No paragraph may have more than four sentences. Two or three
  paragraphs must come before the first second-level heading. At least 60% of
  the paragraphs must have two or three sentences ("mostly two or three
  sentences"). A sentence ends at a full stop, question mark or exclamation
  mark that is followed by a capital letter, a digit, a quote or a bracket.
  Abbreviations (`e.g`, `i.e`, `etc`, `vs`, `Mr`, `Mrs`, `Dr`, `St`, `No`,
  `approx`, `U.S`, `U.K`) and decimal numbers don't end a sentence. A problem
  is a FAIL.
* **Source:** the checker, item 3 and the sentence splitter;
  `v3-prompt.md`, section 6, item 3.
* **Clean-room note:** Not applicable.
* **Settings:** `article.max_sentences_per_paragraph` (default 4, limits 2 to
  4), `article.mostly_share` (default 0.60, limits 0.60 to 1.00). The count of
  introduction paragraphs is fixed at two or three.
* **Weight:** none (rule).
* **Tests:** a five-sentence paragraph fails. One introduction paragraph fails.
  Four introduction paragraphs fail. An abbreviation in the middle of a
  sentence doesn't split it. A decimal number doesn't split it.

### C9.4 Headings (spec item 4)

* **Origin:** owner-designed (port of item 4).
* **What it does:** Checks every heading. The first-level heading may have at
  most 60 characters. No heading may end with a question mark or contain a
  colon. Every heading must be in sentence case. The check uses a rule of
  thumb: the first word starts with a capital letter, and the number of later
  words that start with a capital letter (leaving out words that are all
  capitals, and the word "I") is at most the larger of one and half the number
  of later words, rounded down. A problem is a FAIL. The plugin also asks that
  headings be declarative, specific and never clickbait. The checker can't
  measure that, so it is judged elsewhere.
* **Source:** the checker, item 4; `v3-prompt.md`, section 6, item 4.
* **Clean-room note:** Not applicable.
* **Settings:** `article.h1_max_chars` (default 60, limits 30 to 60).
* **Weight:** none (rule).
* **Tests:** a 61-character first-level heading fails. A heading with a
  question mark fails. A heading with a colon fails. A heading in title case
  fails. A heading that starts with a lowercase letter fails.

### C9.5 Opening sentence and ending (spec items 5 and 13)

* **Origin:** owner-designed (port of items 5 and 13).
* **What it does:** Checks the first sentence of the first paragraph. It must
  have 15 to 30 words. It also checks the last paragraph. That paragraph may
  not contain any summary or call-to-action phrase: "in short", "to sum up",
  "in summary", "to wrap up", "the takeaway", "key takeaway", "so if you",
  "start today", "get started" and "give it a try". A problem is a FAIL. That
  the first sentence states a verified, concrete fact is judged elsewhere.
* **Source:** the checker, items 5 and 13; `v3-prompt.md`, section 6, items 5
  and 13.
* **Clean-room note:** Not applicable.
* **Settings:** `article.opening_min_words` (default 15, limits 15 to 22),
  `article.opening_max_words` (default 30, limits 22 to 30), and an extra
  list of ending phrases. The default list can be extended and never
  shortened.
* **Weight:** none (rule).
* **Tests:** a first sentence of 14 words fails, and one of 15 passes. One of
  30 passes, and one of 31 fails. A last paragraph with "in short" fails.

### C9.6 Links and anchors (spec items 8, 9 and 11)

* **Origin:** owner-designed (port of items 8, 9 and 11).
* **What it does:** Checks links, anchors and citations.
  * **Internal links.** In cluster-planning mode, exactly one link must point
    to the pillar URL. A URL matches when it equals the pillar URL after the
    fragment, the query string and the trailing slash are removed. In daily
    mode, one or two links must start with the forum root, and no link may
    point to the site's domain outside the forum root.
  * **Research link.** Exactly one link must point somewhere else. If the
    article has no outside link and nothing else is wrong with item 9, the
    result is a WARN and not a FAIL, because the plan allows the research link
    to be skipped with a stated reason.
  * **Anchors.** Every internal and external anchor must have at least three
    words and must not be a generic anchor ("click here", "this guide", "read
    more", "this article", "here", "this post", "learn more"). Internal
    anchors must differ from each other, ignoring case.
  * **Bold.** Every link must be bold.
  * **Framing.** A line that holds an internal link may not frame the page as
    a document ("explains", "covers", "breaks down", "walks through",
    "outlines", "details").
  * **Citations.** The text may not use citation framing: "research shows",
    "a study found", "studies show", "according to", "researchers at", "a
    recent study", "experts say" and "many homeowners find". It may not name a
    study with a year ("2021 study").
  * **No other links.** After link syntax is removed, no web address may
    remain, and no footnote marker, source list or reference list may appear.
  A problem is a FAIL, except for the WARN noted above.
* **Source:** the checker, items 8, 9 and 11; `v3-prompt.md`, section 6, items
  8, 9 and 11.
* **Clean-room note:** Not applicable.
* **Settings:** `article.min_anchor_words` (default 3, limits 3 to 8), and
  extra lists of generic anchors, framing words and citation phrases that can
  be extended and never shortened.
* **Weight:** none (rule).
* **Tests:** two internal links in cluster-planning mode fail. Three internal
  links in daily mode fail. A two-word anchor fails. A link that isn't bold
  fails. "According to" in the text fails. A bare web address fails. An article
  with no research link and no other problem gets a WARN.

### C9.7 Bold and punctuation (spec items 10 and 12)

* **Origin:** owner-designed (port of items 10 and 12).
* **What it does:** Counts bold phrases. In cluster-planning mode there must be
  exactly three: the two link anchors and one more. In daily mode the count
  must be the number of links plus one. It also checks punctuation, after link
  syntax is replaced by anchor text and web addresses are removed. No long
  dash (em dash) may appear. No hyphen or short dash with a space on each
  side may be used as a dash. No colon may appear, except a colon that is
  followed by a digit (a time such as 2:30). A problem is a FAIL.
* **Source:** the checker, items 10 and 12; `v3-prompt.md`, section 6, items
  10 and 12; `autopilot.md`, section 13 (the daily mode's bold rule).
* **Clean-room note:** Not applicable.
* **Settings:** none. The rules are fixed.
* **Weight:** none (rule).
* **Tests:** two bold phrases in cluster-planning mode fail. Four bold phrases
  fail. A colon fails, and a time with a colon passes. An em dash fails. A
  spaced hyphen between words fails.

### C9.8 Voice: banned words, phrases and patterns

* **Origin:** owner-designed (port of the voice check and `v3-prompt.md`
  section 7).
* **What it does:** Checks the voice rules that can be counted. Any one of the
  following is a FAIL:
  * a banned word: delve, tapestry, landscape, realm, journey, robust,
    seamless, leverage, unlock, unleash, elevate, empower, game-changer, game
    changer, crucial, pivotal, vital, paramount, myriad, plethora, testament,
    boasts, moreover, furthermore, additionally, ultimately, overall (whole
    words, in the forms listed);
  * a banned phrase: "in today's", "when it comes to", "it's worth noting",
    "it's important to note", "at the end of the day", "the bottom line",
    "the truth is", "here's the thing", "here's why", "let's dive in", "let's
    break it down", "the good news is" and "in conclusion", with straight and
    curly apostrophes;
  * "whether you're X or Y", and "navigate" used figuratively (followed by
    the, this, these, your, a or an and then something other than road,
    street, city, site, menu, page or app);
  * the contrasts "it's not X, it's Y", "not just X, but Y" and "not only X,
    but Y";
  * a stacked hedge ("may potentially", "could potentially", "might
    potentially", "can often help to", "may help to", "can potentially");
  * a bridge sentence ("this highlights", "this is where", "this gives
    readers", "this underscores", "this shows why", "this means that");
  * Reddit cosplay ("TL;DR", "Edit:", "OP", "IMO", "IMHO", "upvote") or an
    emoji;
  * a sentence that starts with "That";
  * any sentence that ends with a question mark;
  * "honestly" or "kind of" more than once each;
  * first person ("I", "I'd", "I'm", "I've") more than twice;
  * more than three parenthetical asides;
  * the words "SEO", "keyword", "search intent", "pillar page" or "topic
    cluster".
  Some voice rules are judged elsewhere because they can't be counted: lists
  of three, ending every paragraph on a one-liner, vague authority, and every
  section having the same shape. The plugin's final human pass covers them.
* **Source:** the checker, the voice check; `v3-prompt.md`, section 7.
* **Clean-room note:** Not applicable.
* **Settings:** `voice.honestly_max` (default 1, limits 0 to 1),
  `voice.kind_of_max` (default 1, limits 0 to 1), `voice.first_person_max`
  (default 2, limits 0 to 2), `voice.parentheses_max` (default 3, limits 0 to
  3), and extra word, phrase and pattern lists that can be extended and never
  shortened. The script matches the banned words in the exact forms listed.
  Matching inflected forms is stricter and is allowed as a Meanders choice, if
  the owner approves it (open question 1).
* **Weight:** none (rule).
* **Tests:** each banned item fails in a fixture. A "That" at the start of a
  sentence fails, and "that" in the middle doesn't. Any sentence that ends
  with a question mark fails. First person three times fails.

### C9.9 Rhythm

* **Origin:** owner-designed (port of the rhythm check).
* **What it does:** Checks sentence rhythm. It reports a problem when any
  three sentences in a row are within two words of each other in length, when
  any sentence has more than 30 words, or when the number of one-sentence
  paragraphs is more than the larger of three and a third of the paragraphs.
  The result is a FAIL if any sentence has more than 30 words, and a WARN for
  the other problems.
* **Source:** the checker, the rhythm check; `v3-prompt.md`, section 7 ("vary
  rhythm", "sentences run from about four to 25 words", and the final human
  pass).
* **Clean-room note:** Not applicable.
* **Settings:** `rhythm.max_sentence_words` (default 30, limits 25 to 30),
  `rhythm.run_gap_words` (default 2, limits 2 to 4, so a wider gap catches
  more runs).
* **Weight:** none (rule).
* **Tests:** three sentences of 10, 11 and 12 words give a WARN. A 31-word
  sentence fails. Four one-sentence paragraphs among ten give a WARN, and
  three among ten do not.

### C9.10 Reading level

* **Origin:** owner-designed (port of the reading-level check).
* **What it does:** Estimates the reading grade with the Flesch-Kincaid grade
  formula, using the checker's syllable estimate (a word of three letters or
  fewer has one syllable; otherwise the estimate drops a final "es", "ed" or
  "e" and counts groups of vowels, with at least one). It also counts
  contractions. The result is a WARN, never a FAIL, when the grade is below 7
  or above 11, or when there are fewer than three contractions. The plugin's
  target is grade 8 to 10 with contractions.
* **Source:** the checker, the reading-level check; `v3-prompt.md`, section 7.
* **Clean-room note:** Not applicable. The Flesch-Kincaid formula is public
  and used as the plugin uses it.
* **Settings:** `readability.grade_min` (default 7, limits 7 to 8),
  `readability.grade_max` (default 11, limits 9 to 11),
  `readability.min_contractions` (default 3, limits 3 to 10).
* **Weight:** none (rule).
* **Tests:** a text at grade 6.9 and one at 11.1 both warn. A text with two
  contractions warns. The syllable estimate matches the checker's rules on a
  fixed list of words.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c9.<number>` (for example `methods.c9.8`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and nothing can switch the method
  off (ADR-0017).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of PASS, WARN and FAIL results, and which rule failed
  most often.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Inflected banned words.** The script matches banned words in the listed
   forms only, so "leveraging" passes. Do you approve matching inflected forms
   too? Recommendation: yes. It is stricter, and the plugin's voice rules clearly
   intend to ban the words, not only one spelling.
2. **WARN or FAIL for reading level.** The plugin makes the reading level a
   WARN. Do you want it to stay a WARN? Recommendation: yes, because the
   plugin's own text says to fix it unless there is a good reason.
3. **Method list.** Do you approve the 10 ported methods? Recommendation:
   approve them.
