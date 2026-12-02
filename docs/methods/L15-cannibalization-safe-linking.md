# Family L15: cannibalization-safe linking

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family makes sure a suggested link doesn't make two pages compete harder
for the same searches. C6 (cannibalization and duplication) finds pages that
already compete and produces a competition score. L15 reads that score and adds
link-specific checks: does this link point a reader from a page to a page that
answers the same question, does it move authority between rivals, and does it
change who ranks for a shared search?

Each of the nine scoring methods produces a risk value between 0 and 1.
The family combines them into one cannibalization risk, which L13 uses as a
feature and which lowers a candidate's rank. The tenth method is the plugin's
hard veto. Every researched method is implemented clean-room in Java from the
published idea only.

## Weight balance (ADR-0017)

L15.10 is a rule (`Weight: none (rule)`). The nine scoring methods have
proposed starting weights that sum to 1.00, each with a floor above zero, a
ceiling and a share cap. No method can be set to zero or switched off by an
agent or meta-algorithm; only the owner can, for safety (M1.10). Starting
weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L15.1 | Structural-context similarity | Paper-inspired (Jeh & Widom 2002) | 0.12 | 0.04 | 0.20 | 0.24 |
| L15.2 | Topic-sensitive authority flow | Paper-inspired (Haveliwala 2002) | 0.12 | 0.04 | 0.20 | 0.24 |
| L15.3 | Hub and authority role check | Paper-inspired (Kleinberg 1999) | 0.10 | 0.03 | 0.18 | 0.22 |
| L15.4 | Click-graph query clustering | Paper-inspired (Beeferman & Berger 2000) | 0.13 | 0.04 | 0.22 | 0.26 |
| L15.5 | Shared-document query clustering | Paper-inspired (Wen et al. 2002) | 0.11 | 0.04 | 0.19 | 0.22 |
| L15.6 | Anchor-based intent signal | Paper-inspired (Fujii 2008) | 0.09 | 0.03 | 0.16 | 0.20 |
| L15.7 | Search intent mismatch check | Paper-inspired (Broder 2002) | 0.10 | 0.03 | 0.18 | 0.22 |
| L15.8 | Result-list overlap | Paper-inspired (Webber et al. 2010) | 0.13 | 0.04 | 0.22 | 0.26 |
| L15.9 | Trust propagation safety | Paper-inspired (Gyöngyi et al. 2004) | 0.10 | 0.03 | 0.18 | 0.22 |
| L15.10 | Competing-destination veto | Owner-designed (`autopilot.md` section 11) | none (rule) | — | — | — |

## Methods

### L15.1 Structural-context similarity

* **Origin:** paper-inspired.
* **What it does:** Two pages are similar when pages that link to them are
  similar. It finds pages that sit in the same link neighborhood as the
  destination, which are likely competitors, and raises the risk of linking
  between them.
* **Sources:** Glen Jeh and Jennifer Widom, *SimRank: a measure of
  structural-context similarity*, KDD 2002, pages 538 to 543, DOI
  10.1145/775047.775126
  ([record](https://doi.org/10.1145/775047.775126)).
* **Clean-room note:** The published idea is recursive similarity from shared
  neighbors. Meanders computes a bounded, approximate version over the forum
  link graph (L3) with its own iteration limit.
* **Settings:** `canni.simrank.iterations` (default 4, limits 2 to 8),
  `canni.simrank.decay` (default 0.6, limits 0.3 to 0.9).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** two pages with the same inbound linkers score close to 1; two
  pages with no shared linkers score 0.
* **Verified:** 2026-12-02.

### L15.2 Topic-sensitive authority flow

* **Origin:** paper-inspired.
* **What it does:** Estimates how much topical authority a new link would pass
  from the source page to the destination. If both pages compete for the same
  topic, passing authority to the rival hurts the source, so the risk rises.
* **Sources:** Taher H. Haveliwala, *Topic-Sensitive PageRank*, WWW 2002,
  pages 517 to 526
  ([paper](https://archives.iw3c2.org/www2002/CDROM/refereed/127)).
* **Clean-room note:** The published idea is authority computed per topic.
  Meanders uses its own topic ids (C4) and its own damping setting over the
  forum link graph.
* **Settings:** `canni.tspr.damping` (default 0.85, limits 0.5 to 0.95),
  `canni.tspr.topics` (default taken from C4, limits 1 to 50).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** a link between two pages on the same topic scores a higher risk
  than a link between pages on different topics.
* **Verified:** 2026-12-02.

### L15.3 Hub and authority role check

* **Origin:** paper-inspired.
* **What it does:** Labels pages as hubs (they point to good pages) or
  authorities (good pages point to them). A link from one authority to a
  rival authority is riskier than a link from a hub to an authority.
* **Sources:** Jon M. Kleinberg, *Authoritative sources in a hyperlinked
  environment*, Journal of the ACM 46(5), 1999, pages 604 to 632, DOI
  10.1145/324133.324140
  ([record](https://doi.org/10.1145/324133.324140)).
* **Clean-room note:** The published idea is mutually reinforcing hub and
  authority scores. Meanders computes its own scores on the forum graph and
  only reads their ratio.
* **Settings:** `canni.hits.iterations` (default 20, limits 5 to 100).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** a link from a clear hub to an authority scores a risk below a
  link from an authority to another authority on the same topic.
* **Verified:** 2026-12-02.

### L15.4 Click-graph query clustering

* **Origin:** paper-inspired.
* **What it does:** Groups searches that lead to the same pages, using the
  Search Console record of which pages got clicks for which searches. Two
  pages in the same group compete, even when their wording differs.
* **Sources:** Doug Beeferman and Adam Berger, *Agglomerative clustering of a
  search engine query log*, KDD 2000, pages 407 to 416, DOI
  10.1145/347090.347176
  ([record](https://doi.org/10.1145/347090.347176)).
* **Clean-room note:** The published idea is clustering over a bipartite
  graph of searches and clicked pages. Meanders builds the graph from its
  own Search Console data and writes its own clustering code.
* **Settings:** `canni.click.min_clicks` (default 5, limits 2 to 50),
  `canni.click.merge_threshold` (default 0.5, limits 0.2 to 0.9).
* **Weight:** start 0.13, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** two searches that share most clicked pages end in one cluster;
  searches with fewer than `min_clicks` are left unclustered.
* **Verified:** 2026-12-02.

### L15.5 Shared-document query clustering

* **Origin:** paper-inspired.
* **What it does:** Combines query wording similarity with the overlap of the
  pages searchers clicked, to decide whether two searches mean the same thing.
  It catches competition that the click graph alone misses on rarely clicked
  searches.
* **Sources:** Ji-Rong Wen, Jian-Yun Nie and Hong-Jiang Zhang, *Query
  clustering using user logs*, ACM Transactions on Information Systems 20(1),
  2002, pages 59 to 81, DOI 10.1145/503104.503108
  ([record](https://doi.org/10.1145/503104.503108)).
* **Clean-room note:** The published idea is mixing content and click
  similarity. Meanders uses its own mix setting and its own embeddings from
  OpenSearch.
* **Settings:** `canni.mix.click_share` (default 0.5, limits 0.2 to 0.8).
* **Weight:** start 0.11, floor 0.04, ceiling 0.19, share cap 0.22.
* **Tests:** two differently worded searches with many shared clicked pages
  score as the same intent; a pair with no overlap scores zero.
* **Verified:** 2026-12-02.

### L15.6 Anchor-based intent signal

* **Origin:** paper-inspired.
* **What it does:** Looks at the anchor texts that already point to two pages.
  If many links with the same wording point to both, the pages answer the same
  need, which raises the risk of linking them.
* **Sources:** Atsushi Fujii, *Modeling anchor text and classifying queries to
  enhance web document retrieval*, WWW 2008, from page 337
  ([paper](https://archives.iw3c2.org/www2008/papers/pdf/p337-fujiiA.pdf)).
* **Clean-room note:** The published idea is that anchor text describes what a
  page is for. Meanders uses only its own forum anchors (L8, L9) and its own
  similarity.
* **Settings:** `canni.anchor.min_links` (default 3, limits 1 to 20).
* **Weight:** start 0.09, floor 0.03, ceiling 0.16, share cap 0.20.
* **Tests:** two pages sharing the same top anchor phrases get a higher risk
  than two pages with different phrases; a page with fewer than `min_links`
  anchors falls back to a neutral value.
* **Verified:** 2026-12-02.

### L15.7 Search intent mismatch check

* **Origin:** paper-inspired.
* **What it does:** Classifies the main search of each page as informational,
  navigational or transactional, and lowers the risk when the two pages serve
  different kinds of need. A guide and a buying page can link to each other
  without competing.
* **Sources:** Andrei Broder, *A taxonomy of web search*, SIGIR Forum 36(2),
  2002, pages 3 to 10, DOI 10.1145/792550.792552
  ([record](https://doi.org/10.1145/792550.792552)).
* **Clean-room note:** The published idea is a three-way grouping of search
  goals. Meanders reuses its own intent classes from C5 and doesn't copy the
  paper's wording.
* **Settings:** `canni.intent.mismatch_discount` (default 0.5, limits 0.2 to
  0.9).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** two pages with the same intent keep their full risk; two pages
  with different intents get the discounted risk.
* **Verified:** 2026-12-02.

### L15.8 Result-list overlap

* **Origin:** paper-inspired.
* **What it does:** Compares the ranked lists of Search Console searches for
  two pages with a measure that weighs the top ranks most and works when the
  lists are only partly known. A high overlap means the pages trade places
  for the same searches.
* **Sources:** William Webber, Alistair Moffat and Justin Zobel, *A similarity
  measure for indefinite rankings*, ACM Transactions on Information Systems
  28(4), 2010, article 20 (pages 20:1 to 20:38), DOI 10.1145/1852102.1852106
  ([record](https://doi.org/10.1145/1852102.1852106)).
* **Clean-room note:** The published idea is a top-weighted overlap for
  incomplete rankings. Meanders writes its own version over the position
  data it holds and uses its own persistence setting.
* **Settings:** `canni.rbo.persistence` (default 0.9, limits 0.5 to 0.99).
* **Weight:** start 0.13, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** identical ranked lists give overlap 1; disjoint lists give 0; a
  swap at rank 1 changes the value more than a swap at rank 9.
* **Verified:** 2026-12-02.

### L15.9 Trust propagation safety

* **Origin:** paper-inspired.
* **What it does:** Starts from a small set of pages the owner trusts and
  follows links outward, so it can tell when a suggested link would send
  readers from a trusted page to a thin, weak or recently flagged page.
* **Sources:** Zoltán Gyöngyi, Hector Garcia-Molina and Jan Pedersen,
  *Combating Web Spam with TrustRank*, VLDB 2004, pages 576 to 587
  ([paper](https://vldb.org/conf/2004/RS15P3.PDF)).
* **Clean-room note:** The published idea is trust that decays with link
  distance from a trusted seed set. Meanders picks its own seeds (the owner's
  best pages) and its own decay.
* **Settings:** `canni.trust.decay` (default 0.85, limits 0.5 to 0.95),
  `canni.trust.seeds` (default taken from the ledger's best pages).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** a link toward a page far from every seed scores a higher risk
  than a link toward a page one hop from a seed.
* **Verified:** 2026-12-02.

### L15.10 Competing-destination veto

* **Origin:** owner-designed (port of `autopilot.md` section 11, the linking
  guardrail, and C6.7/C6.8).
* **What it does:** Rejects a link outright when any C6 gate (C6.1 to C6.8)
  flags the destination as competing with the source page's own main search,
  or with another page that already links in the same article. It also rejects
  a destination whose C6 competition score is at or above the limit. The gate
  check comes first and the score never softens it. It is a rule in the business rules stage of part 7, which runs after
  final ranking (L13). The nine scoring methods feed L13 as a feature; this
  veto removes a candidate from the ranked list and never changes another
  candidate's score.
* **Sources:** `autopilot.md` section 11; C6.7 and C6.8.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `canni.veto.competition_min` (default 0.7, limits 0.5 to 0.95,
  read from the C6 competition score).
* **Weight:** none (rule).
* **Tests:** a destination with a C6 score at or above the limit is rejected
  with the reason code; a destination below it and with no gate hit passes to
  scoring; a destination flagged by a C6 gate is rejected even with a low
  score.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l15.<number>` (for example
  `methods.l15.4`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the risk value distribution, and the number of candidates it
  pushed down or that L15.10 rejected.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights, floors,
   ceilings and share caps for L15.1 to L15.9? Recommendation: approve them as
   starting points for the autotuner.
2. **Veto limit.** Is a C6 competition score of 0.7 the right point for the
   veto? Recommendation: start there and let M1 and the labeled set move it
   within the limits.
3. **Search Console depth.** L15.4 and L15.8 need position and click data per
   search and page. Recommendation: use the Search Console data kept under the
   retention rule (ADR-0020) and mark a page "not enough data" when it has
   too few clicks.
