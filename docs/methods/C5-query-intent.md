# Family C5: query intent classification

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family classifies Search Console queries by search intent, detects
ambiguous or multi-intent queries, matches query intent to XenForo page
types, and verifies that a supporting article's target intent is distinct
from its linked page's intent. It is the primary home of NLP technique 17
(query intent classification) and works exclusively on first-party data
(Search Console, GA4, and the XenForo index, per ADR-0005).

Nine methods in this family are researched from primary peer-reviewed papers
(Appendix A step 3), and one (C5.9) ports the intent-separation rule from
`autopilot.md` section 9.5 and `v3-prompt.md` section 4.2. Every researched
method is implemented clean-room in Java from the published idea only.

## Weight balance (ADR-0017)

C5.9 is a hard intent-separation rule (`Weight: none (rule)`). The nine
scoring methods (C5.1–C5.8, C5.10) each have a proposed starting weight,
floor, ceiling, and share cap. Starting weights sum to 1.00 across the nine
scoring methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10).
Starting weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C5.1 | Broder taxonomy base intent classifier | Paper-inspired (Broder 2002) | 0.14 | 0.04 | 0.24 | 0.28 |
| C5.2 | Fine-grained informational sub-intent classifier | Paper-inspired (Rose & Levinson 2004) | 0.14 | 0.04 | 0.24 | 0.28 |
| C5.3 | Lexical modifier and question-word pattern scorer | Paper-inspired (Jansen et al. 2008) | 0.12 | 0.04 | 0.22 | 0.26 |
| C5.4 | Embedding prototype intent classification | Paper-inspired (Reimers & Gurevych 2019) | 0.14 | 0.04 | 0.24 | 0.28 |
| C5.5 | Click-through and position-adjusted intent signal | Paper-inspired (Lee et al. 2005) | 0.10 | 0.03 | 0.18 | 0.22 |
| C5.6 | Mixed-intent and ambiguity detection | Paper-inspired (Song et al. 2007) | 0.09 | 0.03 | 0.18 | 0.22 |
| C5.7 | Commercial and transactional modifier detection | Paper-inspired (Dai et al. 2006) | 0.09 | 0.03 | 0.18 | 0.22 |
| C5.8 | Query-to-page-type compatibility match | Paper-inspired (Kang & Kim 2003) | 0.10 | 0.03 | 0.18 | 0.22 |
| C5.9 | Intent separation between article and linked page | Owner-designed (`autopilot.md` section 9.5) | none (rule) | — | — | — |
| C5.10 | Engagement-backed intent validation (GA4) | Paper-inspired (Fox et al. 2005) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### C5.1 Broder taxonomy base intent classifier

* **Origin:** paper-inspired (Broder 2002; brief NLP technique 17).
* **What it does:** Classifies every Search Console query into one of three
  top-level intent classes — informational, navigational, or transactional —
  using a Tribuo classifier over token, length, and punctuation features.
* **Sources:** Andrei Broder, *A taxonomy of web search*, ACM SIGIR Forum
  2002 (https://doi.org/10.1145/792550.792552).
* **Clean-room note:** Standard three-class intent taxonomy implemented
  independently in Java with Tribuo.
* **Settings:** `intent.min_confidence` (default 0.55, limits 0.40 to 0.85).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Core
  top-level intent signal feeding C13 and C17.
* **Tests:** classifies "how to bleed a radiator" as informational and
  "acme portal login" as navigational.
* **Verified:** 2026-12-02.

### C5.2 Fine-grained informational sub-intent classifier

* **Origin:** paper-inspired (Rose & Levinson 2004; brief NLP technique 17).
* **What it does:** Refines informational queries into the five answer
  formats used by C11.1 — definition, comparison, how-to, list of options,
  or troubleshooting — so drafts match the expected answer structure using
  first-party data alone (ADR-0005).
* **Sources:** Daniel E. Rose and Danny Levinson, *Understanding user goals
  in web search*, WWW 2004 (https://doi.org/10.1145/988672.988675).
* **Clean-room note:** Implements a five-class informational sub-goal
  classifier in Java using Tribuo over query structure and embeddings.
* **Settings:** `intent.subintent_min_confidence` (default 0.50, limits
  0.35 to 0.80).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Directly
  drives C11.1's answer-format match without live SERP inspection.
* **Tests:** classifies "X vs Y" as comparison, "what is X" as definition,
  and "X error code 42 fix" as troubleshooting.
* **Verified:** 2026-12-02.

### C5.3 Lexical modifier and question-word pattern scorer

* **Origin:** paper-inspired (Jansen, Booth & Spink 2008).
* **What it does:** Applies transparent lexical rules over question words
  ("how", "why", "what"), comparison markers ("vs", "or", "difference"),
  troubleshooting markers ("fix", "error", "not working"), and navigational
  markers ("login", "sign in", "download") to produce deterministic intent
  signals.
* **Sources:** Bernard J. Jansen, Danielle L. Booth, and Amanda Spink,
  *Determining the informational, navigational, and transactional intent of
  Web queries*, Information Processing & Management 2008
  (https://doi.org/10.1016/j.ipm.2007.07.015).
* **Clean-room note:** Independently maintained Java rule table with
  configurable modifier lists per intent class.
* **Settings:** `intent.extra_modifier_patterns` (configurable per class).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. High
  precision on explicit intent phrasing.
* **Tests:** detects comparison, how-to, and navigational triggers cleanly
  on a fixed query fixture.
* **Verified:** 2026-12-02.

### C5.4 Embedding prototype intent classification

* **Origin:** paper-inspired (Reimers & Gurevych 2019).
* **What it does:** Compares each Search Console query's `Qwen3-Embedding-0.6B`
  vector against curated prototype centroids for each intent and sub-intent
  class, classifying queries whose wording lacks obvious trigger words.
* **Sources:** Nils Reimers and Iryna Gurevych, *Sentence-BERT*, EMNLP 2019
  (https://aclanthology.org/D19-1410/).
* **Clean-room note:** Nearest-centroid cosine classification in Java over
  Meanders' local `llama.cpp` embeddings.
* **Settings:** `intent.prototype_min_cosine` (default 0.55, limits 0.35
  to 0.80).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Handles
  short, terse queries with no question words.
* **Tests:** classifies "heat pump winter efficiency drop" as
  troubleshooting/informational without explicit "why" or "fix" tokens.
* **Verified:** 2026-12-02.

### C5.5 Click-through and position-adjusted intent signal

* **Origin:** paper-inspired (Lee, Liu & Cho 2005).
* **What it does:** Examines first-party Search Console CTR relative to
  average position and impression concentration across site URLs. High
  top-position CTR concentrated on a single page signals navigational or
  direct-answer intent; flatter CTR spread across pages signals broader
  informational exploration.
* **Sources:** Uichin Lee, Zhenyu Liu, and Junghoo Cho, *Automatic
  identification of user goals in web search*, WWW 2005
  (https://doi.org/10.1145/1060745.1060804).
* **Clean-room note:** Uses first-party Search Console click/impression
  ratios in Java rather than external search-engine click logs.
* **Settings:** `intent.ctr_min_impressions` (default 20, limits 20 to
  100).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Grounds
  intent classification in real site-level search behavior.
* **Tests:** distinguishes a high-CTR single-URL navigational query from a
  low-CTR broad informational query.
* **Verified:** 2026-12-02.

### C5.6 Mixed-intent and ambiguity detection

* **Origin:** paper-inspired (Song et al. 2007).
* **What it does:** Computes Shannon entropy across the intent probability
  distribution (C5.1–C5.4) and across the distinct forum pages receiving
  Search Console impressions for the query. High entropy flags the query as
  ambiguous or multi-intent so C13 can avoid targeting an unfocused term.
* **Sources:** Ruihua Song et al., *Identifying ambiguous queries in web
  search*, ACM SIGIR 2007 (https://doi.org/10.1145/1277741.1277880).
* **Clean-room note:** Computes normalized entropy in Java over C5 class
  probabilities and Search Console page splits.
* **Settings:** `intent.ambiguity_max_entropy` (default 0.65, limits 0.40
  to 0.85).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Prevents
  picking ambiguous queries that split intent across topics.
* **Tests:** a query with a 50/50 split across two intents exceeds the
  ambiguity threshold; a single-intent query stays well below it.
* **Verified:** 2026-12-02.

### C5.7 Commercial and transactional modifier detection

* **Origin:** paper-inspired (Dai et al. 2006).
* **What it does:** Distinguishes commercial investigation queries ("best",
  "review", "cost", "worth it") from pure transactional or navigational
  queries ("buy now", "coupon", "login"), allowing C13 to target helpful
  informational/comparison angles while C17 filters pure login/brand queries.
* **Sources:** Honghua Kathy Dai et al., *Detecting online commercial
  intention (OCI)*, WWW 2006 (https://doi.org/10.1145/1135777.1135902).
* **Clean-room note:** Lightweight Tribuo + lexical feature scorer in Java
  with configurable commercial-modifier lists.
* **Settings:** `intent.commercial_threshold` (default 0.60, limits 0.40
  to 0.85).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Sharpens
  the boundary between comparison articles and excluded brand queries.
* **Tests:** separates "heat pump running cost comparison" (commercial
  investigation) from "buy heat pump coupon" (transactional).
* **Verified:** 2026-12-02.

### C5.8 Query-to-page-type compatibility match

* **Origin:** paper-inspired (Kang & Kim 2003).
* **What it does:** Scores how well a query's classified intent matches the
  XenForo content type of the page currently receiving Search Console
  impressions (for example a troubleshooting query landing on a general
  discussion thread vs. a dedicated guide or Q&A post). Low compatibility
  surfaces Tier 3 Gap candidates for C13.6.
* **Sources:** In-Ho Kang and GilChang Kim, *Query type classification for
  web document retrieval*, ACM SIGIR 2003
  (https://doi.org/10.1145/860435.860449).
* **Clean-room note:** Maps C5 intent labels against XenForo thread/resource
  structural metadata in Java.
* **Settings:** `intent.min_page_compatibility` (default 0.45, limits 0.25
  to 0.70).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Directly
  identifies poor-match pages for Tier 3 Gap opportunities.
* **Tests:** a how-to query landing on a short unguided chat thread scores
  low compatibility; landing on a structured guide scores high.
* **Verified:** 2026-12-02.

### C5.9 Intent separation between article and linked page

* **Origin:** owner-designed (port of `autopilot.md` section 9.5 and
  `v3-prompt.md` section 4.2).
* **What it does:** Verifies that a candidate article's target search has a
  single primary intent that differs from its linked page's intent. Rejects
  any candidate that is a beginner overview or synonym rewording of the
  linked page's own intent (FAIL), preventing cannibalization. This is the
  single intent-comparison check consumed by C6.6 alongside C6.6's
  query-variant checks.
* **Sources:** `autopilot.md` section 9.5; `v3-prompt.md` section 4.2.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** none. Single distinct intent is fixed by the plugin.
* **Weight:** none (rule).
* **Tests:** a supporting article with the same overview intent as its
  linked page fails; a narrower troubleshooting sub-intent passes.
* **Verified:** 2026-12-02.

### C5.10 Engagement-backed intent validation (GA4)

* **Origin:** paper-inspired (Fox et al. 2005).
* **What it does:** Combines first-party GA4 engagement rate and average
  engaged time for the landing page (respecting GA4's 1–2 day data lag) to
  validate whether visitors arriving from the query find the answer format
  satisfying. Low engagement on a ranking page signals an intent mismatch.
* **Sources:** Steve Fox et al., *Evaluating implicit measures to improve
  web search*, ACM TOIS 2005 (https://doi.org/10.1145/1059981.1059982).
* **Clean-room note:** Uses first-party GA4 aggregate engagement metrics in
  Java rather than browser instrumentation logs.
* **Settings:** `intent.ga4_min_sessions` (default 30, limits 20 to 100),
  `intent.ga4_low_engagement_rate` (default 0.35, limits 0.20 to 0.55).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Closes
  the loop with real post-click user satisfaction.
* **Tests:** a page with 20% engagement rate over 50 sessions is flagged as
  an intent-mismatch signal; a page with 70% engagement passes.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c5.<number>` (for example `methods.c5.2`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), intent-class distributions, ambiguity rates, and C5.9 separation
  rejections.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for C5.1–C5.8 and C5.10? Recommendation:
   approve them as starting points for the autotuner.
