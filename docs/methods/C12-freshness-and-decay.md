# Family C12: freshness and decay

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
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

The remaining seven methods (C12.4 to C12.10) were researched in Appendix A
step 6. They are paper-inspired, implemented clean-room in Java from the
published idea only, and they score time sensitivity and decay across the
forum. No method here is proposed, and no weight applies to the three rule
checks.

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

## Weight balance (ADR-0017)

C12.1 to C12.3 are rules (`Weight: none (rule)`). The seven researched methods
C12.4 to C12.10 score how time-sensitive a topic or page is. They have
proposed starting weights that sum to 1.00, each with a floor above zero, a
ceiling and a share cap. No method can be set to zero or switched off by an
agent or meta-algorithm; only the owner can, for safety (M1.10). Starting
weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C12.4 | Time-sensitive query classification | Paper-inspired (Dakka et al. 2012) | 0.16 | 0.05 | 0.26 | 0.30 |
| C12.5 | Query burst detection | Paper-inspired (Kleinberg 2002) | 0.14 | 0.04 | 0.22 | 0.26 |
| C12.6 | Recency prior | Paper-inspired (Li & Croft 2003) | 0.14 | 0.04 | 0.22 | 0.26 |
| C12.7 | Recency-aware ranking features | Paper-inspired (Dong et al. 2010) | 0.14 | 0.04 | 0.22 | 0.26 |
| C12.8 | Page change frequency | Paper-inspired (Cho & Garcia-Molina 2003) | 0.14 | 0.04 | 0.22 | 0.26 |
| C12.9 | Survival-based decay | Paper-inspired (Cox 1972) | 0.14 | 0.04 | 0.22 | 0.26 |
| C12.10 | Temporal expression normalization | Paper-inspired (Strötgen & Gertz 2010) | 0.14 | 0.04 | 0.22 | 0.26 |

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

### C12.4 Time-sensitive query classification

* **Origin:** paper-inspired.
* **What it does:** Scores how likely a target search is to need a recent
  answer, from the words in the query and from how its clicks are spread over
  time. The score decides whether C12.2 treats the topic as short-lived.
* **Sources:** Anirban Dakka, Luis Gravano and Panagiotis G. Ipeirotis,
  "Answering general time-sensitive queries", *IEEE Transactions on Knowledge
  and Data Engineering* 24(2), 2012, pages 220 to 235.
* **Clean-room note:** The published idea is a time-sensitivity measure from
  the spread of matching documents over time. Meanders uses its own Search
  Console date spread and its own cut-off, and no live web results (ADR-0005).
* **Settings:** `fresh.tsq.min_days_of_data` (default 90, limits 28 to 730),
  `fresh.tsq.threshold` (default 0.6, limits 0.3 to 0.9).
* **Weight:** start 0.16, floor 0.05, ceiling 0.26, share cap 0.30.
* **Tests:** a query whose clicks cluster in a short period scores high; a
  steady query scores low; fewer days than the minimum returns "not enough
  data".
* **Verified:** 2026-12-02.

### C12.5 Query burst detection

* **Origin:** paper-inspired.
* **What it does:** Finds periods when a query's volume jumps well above its
  normal level, which marks a topic that is tied to an event or season.
* **Sources:** Jon Kleinberg, "Bursty and hierarchical structure in streams",
  *Proceedings of KDD 2002*, pages 91 to 101
  ([DOI](https://doi.org/10.1145/775047.775061)).
* **Clean-room note:** The published idea is a state model whose high state
  marks a burst. Meanders writes its own two-state model on daily Search
  Console counts, with its own switching cost.
* **Settings:** `fresh.burst.cost` (default 1.0, limits 0.2 to 5.0),
  `fresh.burst.ratio` (default 2.0, limits 1.2 to 6.0).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a series with one injected burst reports one burst with the right
  dates; a flat series reports none.
* **Verified:** 2026-12-02.

### C12.6 Recency prior

* **Origin:** paper-inspired.
* **What it does:** Gives newer pages a mild boost over older ones when the
  topic is time-sensitive, using an age curve that fades with time.
* **Sources:** Xiaoyan Li and W. Bruce Croft, "Time-based language models",
  *Proceedings of CIKM 2003*, pages 469 to 475
  ([DOI](https://doi.org/10.1145/956863.956951)).
* **Clean-room note:** The published idea is an exponential age prior in a
  retrieval model. Meanders uses its own half-life per topic type and applies
  it only as a score input, never as a filter.
* **Settings:** `fresh.recency.half_life_days` (default 180, limits 14 to
  1,825).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** at the half-life the boost is half the maximum; a non-time-
  sensitive topic gets no boost.
* **Verified:** 2026-12-02.

### C12.7 Recency-aware ranking features

* **Origin:** paper-inspired.
* **What it does:** Builds age features (page age, last change age, age of the
  newest linked page) that the ranker can use for time-sensitive queries.
* **Sources:** Anlei Dong, Yi Chang, Zhaohui Zheng, Gilad Mishne, Jing Bai,
  Ruiqiang Zhang, Karolina Buchner, Ciya Liao and Fernando Diaz, "Towards
  recency ranking in web search", *Proceedings of WSDM 2010*, pages 11 to 20
  ([DOI](https://doi.org/10.1145/1718487.1718490)).
* **Clean-room note:** The published idea is to add freshness features to a
  learned ranker. Meanders picks its own features from its own page records
  and passes them through the L13.10 contract.
* **Settings:** `fresh.feat.age_buckets` (default "7,30,90,365" days, values:
  a list of day counts).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** the features are present for every candidate; a missing date is
  encoded as "unknown", not zero.
* **Verified:** 2026-12-02.

### C12.8 Page change frequency

* **Origin:** paper-inspired.
* **What it does:** Estimates how often a page changes from the times it was
  seen changed or unchanged, so a page that changes often is treated as more
  likely to have stale linked facts.
* **Sources:** Junghoo Cho and Hector Garcia-Molina, "Estimating frequency of
  change", *ACM Transactions on Internet Technology* 3(3), 2003, pages 256 to
  290 ([DOI](https://doi.org/10.1145/857166.857170)).
* **Clean-room note:** The published idea is an unbiased rate estimate from
  irregular visits. Meanders uses its own visit log and its own prior.
* **Settings:** `fresh.change.min_visits` (default 4, limits 2 to 50).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a page that changed on every visit gets a high rate; one that
  never changed gets a low rate; fewer visits than the minimum return "not
  enough data".
* **Verified:** 2026-12-02.

### C12.9 Survival-based decay

* **Origin:** paper-inspired.
* **What it does:** Models how long a page stays useful as a survival
  problem: each page has a chance per day of going out of date, which depends
  on its topic, type and age. It outputs the chance that the page is still
  current.
* **Sources:** David R. Cox, "Regression models and life-tables", *Journal of
  the Royal Statistical Society: Series B* 34(2), 1972, pages 187 to 220
  ([DOI](https://doi.org/10.1111/j.2517-6161.1972.tb00899.x)).
* **Clean-room note:** The published idea is a proportional-hazards model.
  Meanders fits its own model in Java (Hipparchus, ADR-0018) on its own page
  history, with its own covariates.
* **Settings:** `fresh.survival.min_pages` (default 200, limits 50 to 10,000),
  `fresh.survival.horizon_days` (default 180, limits 30 to 730).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a synthetic set with a known hazard recovers it within a
  tolerance; fewer pages than the minimum returns "not enough data".
* **Verified:** 2026-12-02.

### C12.10 Temporal expression normalization

* **Origin:** paper-inspired.
* **What it does:** Finds dates, years and relative phrases ("last year",
  "since version 3") in a page and turns them into absolute dates, so C12.1
  can tell which facts are dated and how old they are.
* **Sources:** Jannik Strötgen and Michael Gertz, "HeidelTime: high quality
  rule-based extraction and normalization of temporal expressions",
  *Proceedings of the 5th International Workshop on Semantic Evaluation
  (SemEval 2010)*, pages 321 to 324
  ([paper](https://aclanthology.org/S10-1071/)).
* **Clean-room note:** The published idea is rule-based tagging and
  normalization of time expressions. Meanders writes its own rules and word
  lists in Java and takes no code or rule files from the paper's tool.
* **Settings:** `fresh.timex.reference_date` (default "page publish date",
  values "page publish date" and "run date"), `fresh.timex.languages`
  (default taken from C16).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** "last year" in a page published in a given year resolves to the
  previous year; an unresolvable phrase is reported as unresolved, not guessed.
* **Verified:** 2026-12-02.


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

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Method list.** Do you approve the three ported methods (C12.1 to C12.3)
   and the seven researched methods (C12.4 to C12.10) with their starting
   weights? Recommendation: approve them.
