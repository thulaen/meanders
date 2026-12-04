# Family C14: query and page matching

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0096)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Rules read: 2026-12-02

## Purpose

This family normalizes forum and Search Console URLs to one canonical page
identity, aggregates Search Console metrics across URL variants, and matches
each page to its best search. Following the approved research order
(Appendix A step 1), this file writes design records for the three ported
owner-designed methods from the plugin:

* [autopilot.md](../../reference/plugin/skills/seo-cluster/references/autopilot.md)
  (sections 3 and 9.1).

The remaining seven methods (C14.4 to C14.10, covering query-to-page matching
and query relations across the index) were researched in Appendix A step 6.
They are paper-inspired and implemented clean-room in Java. No method here is
proposed, and no weight applies to the three rule methods.

## Related plugin rules owned by other families

These nearby rules belong to other families, so C14 does not repeat them:

| Plugin rule | Owner |
|---|---|
| Candidate pool filtering (thin-data skip, spike skip) and tier classification (`autopilot.md` sections 7, 9.1, 14) | C13 |
| Existing cannibalization where two pages get 20+ impressions for one query (`autopilot.md` section 9.2) | C6 |
| Hard exclusions for non-content forum URLs (`/forums/`, `/tags/`, `whats-new`, etc.) (`autopilot.md` section 9.2) | C17 |
| Handling deleted, merged, or redirected pages (`autopilot.md` section 14) | L17 |

## Rules the settings may not weaken

The plugin's rules are the owner's. Every setting defaults to the plugin's
value, and its limits allow only the same rule or a stricter one. A looser
value needs a new owner decision.

## Adaptations for Meanders

* **Index-backed title and content lookup.** In `autopilot.md` section 9.1,
  the plugin checks whether a query matches a page by inspecting the page
  title in the browser or Search Console slug. Meanders checks the page's
  stored title and first post from its XenForo index.
* **Privacy (ADR-0019).** Examples use neutral thread slugs and `{FORUM_ROOT}`.

## Weight balance (ADR-0017)

C14.1 to C14.3 are rules (`Weight: none (rule)`). The seven researched methods C14.4 to C14.10 score how well a query matches a page. The researched methods have proposed starting weights
that sum to 1.00, each with a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C14.4 | Learned sparse term matching | Paper-inspired (Formal et al. 2021; ADR-0052) | 0.16 | 0.05 | 0.26 | 0.30 |
| C14.5 | Dense passage matching | Paper-inspired (Karpukhin et al. 2020) | 0.14 | 0.04 | 0.22 | 0.26 |
| C14.6 | Query-flow reformulation links | Paper-inspired (Boldi et al. 2008) | 0.14 | 0.04 | 0.22 | 0.26 |
| C14.7 | Query relation from logs | Paper-inspired (Baeza-Yates & Tiberi 2007) | 0.14 | 0.04 | 0.22 | 0.26 |
| C14.8 | Suffix stripping | Paper-inspired (Porter 1980) | 0.14 | 0.04 | 0.22 | 0.26 |
| C14.9 | Entity linking of queries | Paper-inspired (Mihalcea & Csomai 2007) | 0.14 | 0.04 | 0.22 | 0.26 |
| C14.10 | Query segmentation | Paper-inspired (Hagen et al. 2011) | 0.14 | 0.04 | 0.22 | 0.26 |

## Methods

### C14.1 Canonical URL normalization

* **Origin:** owner-designed (port of `autopilot.md` section 3).
* **What it does:** Normalizes every forum and Search Console URL before
  matching, counting, or storing it:
  1. Drops the query string and `#fragment`.
  2. Normalizes trailing navigation segments (ADR-0096, Gap 99 / #3, aligning
     with Part 9 `REQ-09-014`):
     * Drops trailing `latest`, `unread`, `reply`, and explicit `page-1`
       segments to the thread root (`/threads/slug.76365/`).
     * Preserves explicit paginated thread segments `page-<n>` (`n >= 2`) as
       distinct canonical page identities `(thread_id, page_number)` so a
       ranking Page 4 of a long thread is matched against Page 4's actual posts
       instead of Page 1.
     * Resolves trailing `post-<n>` segments via the synced
       `(post_id -> page_number)` mapping to the hosting page URL
       (`/threads/slug.76365/page-4/` when Post #90940 lives on Page 4, or
       `/threads/slug.76365/` when on Page 1; if the post is not yet synced,
       falls back to the thread root until sync resolves it).
  3. Decodes percent-encoding for comparison (for example `%E2%80%99` as a
     curly apostrophe), while storing the URL as Search Console gave it
     after steps 1 and 2.
  4. Ensures a single trailing slash.
  5. Extracts the numeric ID at the end of a `threads/….<id>/` or
     `resources/….<id>/` slug (plus `page_number`, defaulting to `1` when
     omitted) as the canonical page identity so two URLs with the same type,
     numeric ID, and page number resolve to the same page even if the slug
     text changed.
* **Source:** `autopilot.md` section 3; amended by ADR-0096 (Gap 99 / #3).
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `canonical.strip_segments` (default: `latest`, `unread`,
  `reply`, `page-1`; `page-<n>` for `n >= 2` is preserved and `post-<n>` is
  resolved via `(post_id -> page_number)` per ADR-0096 and Part 9; can be
  extended for new non-canonical XenForo route suffixes, never shortened).
* **Weight:** none (rule).
* **Tests:** `/threads/heat-pump.76365/post-90940?foo=1#bar` resolves via the
  synced post map to `/threads/heat-pump.76365/page-4/` (`thread:76365:page:4`)
  when Post #90940 lives on Page 4, to `/threads/heat-pump.76365/`
  (`thread:76365:page:1`) when on Page 1 or not yet synced, and
  `/threads/heat-pump.76365/page-4` preserves `/page-4/` (`thread:76365:page:4`)
  while `/page-1` collapses to `page:1`. Two URLs with different slugs ending
  in `.76365/` on the same page number match as the same page.

### C14.2 Variant metric aggregation

* **Origin:** owner-designed (port of `autopilot.md` section 3).
* **What it does:** Combines Search Console metrics across all URL variants
  that C14.1 maps to the same canonical page identity. Sums impressions and
  clicks across all variants, and computes average position as the
  impression-weighted average across variants.
* **Source:** `autopilot.md` section 3.
* **Clean-room note:** Not applicable.
* **Settings:** none. The aggregation formulas are fixed by the plugin.
* **Weight:** none (rule).
* **Tests:** variant A (100 impressions, position 10.0) and variant B (300
  impressions, position 14.0) for the same thread ID aggregate to 400
  impressions and impression-weighted average position 13.0.

### C14.3 Page best-search selection

* **Origin:** owner-designed (port of `autopilot.md` section 9.1).
* **What it does:** Selects a page's **best search** from its aggregated
  Search Console queries: the query with the highest impressions that the
  page's content actually answers (checked against the page's title and
  opening post in the XenForo index). If the top-impression query is
  unrelated to the page's title (Google showing the page for something
  else), it moves to the next highest-impression query that matches. If no
  query matches the page's topic, the page is skipped.
* **Source:** `autopilot.md` section 9.1.
* **Clean-room note:** Not applicable.
* **Settings:** `matching.min_title_relevance_score` (default 0.35, limits
  0.35 to 0.75; a higher floor is stricter about rejecting unrelated top
  queries).
* **Weight:** none (rule).
* **Tests:** a page whose top query matches its title selects that query. A
  page whose top query is unrelated skips that query and selects the second
  query if it matches. A page with no matching queries is skipped.

### C14.4 Learned sparse term matching

* **Origin:** paper-inspired (Formal et al. 2021; ADR-0052, Gap 243 / ADR-0097).
* **What it does:** Scores how well the words of a query match the words of a page using ONNX Learned Sparse term weights (`rank_features` / `neural_sparse`) paired with exact/phrase filters (zero BM25 per ADR-0052), as a strong sparse-lexical baseline.
* **Sources:** Thibault Formal, Benjamin Piwowarski, and Stephane Clinchant, "SPLADE: Sparse Lexical and Expansion Model for First Stage Ranking", *Proceedings of ACM SIGIR 2021*, pages 2288 to 2292 ([DOI](https://doi.org/10.1145/3404835.3463098)).
* **Clean-room note:** The published idea is learned sparse expansion over vocabulary terms. Meanders uses OpenSearch `rank_features` / `neural_sparse` and exact/phrase filters (ADR-0009, ADR-0052; zero BM25) with ONNX encoding strictly inside the `onnx` and `worker` containers (ADR-0075).
* **Settings:** `match.sparse.min_weight` (default 0.05, limits 0.01 to 0.50), `match.sparse.top_k` (default 50, limits 10 to 300).
* **Weight:** start 0.16, floor 0.05, ceiling 0.26, share cap 0.30.
* **Tests:** a page with the query words scores above one without, using zero BM25 clauses; a very long page is not favored only for its length.
* **Verified:** 2026-12-04.

### C14.5 Dense passage matching

* **Origin:** paper-inspired.
* **What it does:** Matches the meaning of a query with the meaning of a page passage using embeddings, so a page can match a query that shares no words with it.
* **Sources:** Vladimir Karpukhin, Barlas Oguz, Sewon Min, Patrick Lewis, Ledell Wu, Sergey Edunov, Danqi Chen and Wen-tau Yih, "Dense passage retrieval for open-domain question answering", *Proceedings of EMNLP 2020*, pages 6769 to 6781 ([DOI](https://doi.org/10.18653/v1/2020.emnlp-main.550)).
* **Clean-room note:** The published idea is a two-encoder dot product over passages. Meanders uses its own embedding models (part 21) and OpenSearch vectors only (ADR-0009).
* **Settings:** `match.dense.top_k` (default 20, limits 5 to 200).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a paraphrase of a page title matches that page above an unrelated page.
* **Verified:** 2026-12-02.

### C14.6 Query-flow reformulation links

* **Origin:** paper-inspired.
* **What it does:** Uses the way searchers rewrite one query into another in the same session to connect queries that mean nearly the same, so their metrics can be combined for one page.
* **Sources:** Paolo Boldi, Francesco Bonchi, Carlos Castillo, Debora Donato, Aristides Gionis and Sebastiano Vigna, "The query-flow graph: model and applications", *Proceedings of CIKM 2008*, pages 609 to 618 ([DOI](https://doi.org/10.1145/1458082.1458163)).
* **Clean-room note:** The published idea is a graph of queries linked by session order. Meanders builds its own graph from Search Console data, which has no sessions, so it uses co-occurrence on the same page and day instead.
* **Settings:** `match.flow.min_cooccur` (default 5 days, limits 2 to 60).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** two queries seen on the same page on five days are linked; a single co-occurrence is not.
* **Verified:** 2026-12-02.

### C14.7 Query relation from logs

* **Origin:** paper-inspired.
* **What it does:** Finds queries that are related because they lead to the same pages, which helps C14.2 combine variants of one search.
* **Sources:** Ricardo Baeza-Yates and Alessandro Tiberi, "Extracting semantic relations from query logs", *Proceedings of KDD 2007*, pages 76 to 85 ([DOI](https://doi.org/10.1145/1281192.1281204)).
* **Clean-room note:** The published idea is a relation from shared clicked pages. Meanders uses its own Search Console page-query pairs and its own overlap level.
* **Settings:** `match.rel.min_overlap` (default 0.5, limits 0.2 to 0.95).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** two queries with the same top pages are related; queries with disjoint pages are not.
* **Verified:** 2026-12-02.

### C14.8 Suffix stripping

* **Origin:** paper-inspired.
* **What it does:** Reduces words to a common stem so "link", "links" and "linking" match, for English text only.
* **Sources:** M. F. Porter, "An algorithm for suffix stripping", *Program* 14(3), 1980, pages 130 to 137 ([DOI](https://doi.org/10.1108/eb046814)).
* **Clean-room note:** The published idea is a set of ordered suffix rules. Meanders writes its own rule set in Java for English and uses other languages' analyzers from OpenSearch for other languages (C16).
* **Settings:** `match.stem.languages` (default "en", values: a list of language codes).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** "links" and "linking" share a stem; a word without a rule is unchanged.
* **Verified:** 2026-12-02.

### C14.9 Entity linking of queries

* **Origin:** paper-inspired.
* **What it does:** Links the words of a query to known entities, so a page about the entity matches a query that uses another name for it.
* **Sources:** Rada Mihalcea and Andras Csomai, "Wikify! Linking documents to encyclopedic knowledge", *Proceedings of CIKM 2007*, pages 233 to 242 ([DOI](https://doi.org/10.1145/1321440.1321475)).
* **Clean-room note:** The published idea is keyword detection followed by sense disambiguation. Meanders links to the entities of C3, not to an outside encyclopedia.
* **Settings:** `match.entity.min_confidence` (default 0.6, limits 0.3 to 0.95).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a query naming an entity by an alias links to the same entity; a low-confidence link is dropped.
* **Verified:** 2026-12-02.

### C14.10 Query segmentation

* **Origin:** paper-inspired.
* **What it does:** Splits a multi-word query into meaningful phrases, so "free email provider" is matched as one phrase and one word, not three separate words.
* **Sources:** Matthias Hagen, Martin Potthast, Benno Stein and Christof Bräutigam, "Query segmentation revisited", *Proceedings of WWW 2011*, pages 97 to 106 ([DOI](https://doi.org/10.1145/1963405.1963423)).
* **Clean-room note:** The published idea is to score splits with phrase counts. Meanders uses its own phrase counts from its own pages and queries, not web n-gram data.
* **Settings:** `match.seg.min_count` (default 3, limits 1 to 100).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** a known phrase stays together; an unknown sequence is split into single words.
* **Verified:** 2026-12-02.


## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c14.<number>` (for example
  `methods.c14.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of URL variants collapsed, and how many pages had
  their top query skipped as unrelated.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Title-relevance threshold (C14.3).** The plugin checks whether the top
   query matches the page title by eye without a numeric threshold. The 0.35
   floor is a Meanders default. Do you approve 0.35 as the starting floor?
   Recommendation: approve 0.35 and calibrate against real forum pages.
2. **Method list.** Do you approve the three ported methods (C14.1 to C14.3)
   and the seven researched methods (C14.4 to C14.10) with their starting
   weights? Recommendation: approve them.
