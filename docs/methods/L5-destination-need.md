# Family L5: destination need

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family scores which forum pages most need incoming internal links:
orphan pages, thinly linked pages, deep pages far from `{FORUM_ROOT}`,
newly published pages in cold start, and pages ranking just below the top
in Search Console.

All ten methods in this family are researched from primary peer-reviewed
papers (Appendix A step 4). Every method is implemented clean-room in Java
over Apache AGE (ADR-0010), PostgreSQL, and first-party Search Console data.

## Weight balance (ADR-0017)

Every method in L5 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L5.1 | Orphan page detection | Paper-inspired (Broder et al. 2000) | 0.14 | 0.04 | 0.24 | 0.28 |
| L5.2 | Thinly-linked in-degree deficit | Paper-inspired (Page et al. 1999) | 0.12 | 0.04 | 0.22 | 0.26 |
| L5.3 | Striking-distance ranking boost | Paper-inspired (Joachims et al. 2005) | 0.14 | 0.04 | 0.24 | 0.28 |
| L5.4 | Click-depth distance from forum root | Paper-inspired (Broder et al. 2000) | 0.10 | 0.03 | 0.18 | 0.22 |
| L5.5 | PageRank-to-impressions under-linking gap | Paper-inspired (Page et al. 1999) | 0.11 | 0.04 | 0.20 | 0.24 |
| L5.6 | High-impression low-CTR opportunity need | Paper-inspired (Craswell et al. 2008) | 0.08 | 0.03 | 0.16 | 0.20 |
| L5.7 | Newly published cold-start boost | Paper-inspired (Schein et al. 2002) | 0.09 | 0.03 | 0.18 | 0.22 |
| L5.8 | Unlinked topical authority deficit | Paper-inspired (Kleinberg 1999) | 0.08 | 0.03 | 0.16 | 0.20 |
| L5.9 | Declining-position recovery need | Paper-inspired (Efron 2010) | 0.07 | 0.02 | 0.14 | 0.18 |
| L5.10 | Link-equity saturation dampening | Paper-inspired (Haveliwala 2002) | 0.07 | 0.02 | 0.14 | 0.18 |

## Methods

### L5.1 Orphan page detection

* **Origin:** paper-inspired (Broder et al. 2000).
* **What it does:** Identifies valid `{FORUM_ROOT}` content pages with zero
  incoming internal links (`in_degree == 0`) in Apache AGE (ADR-0010) and
  assigns maximum destination-need priority so isolated threads are woven
  into the forum graph.
* **Sources:** Andrei Broder et al., *Graph structure in the Web*, Computer
  Networks 2000 (https://doi.org/10.1016/S1389-1286(00)00083-9).
* **Clean-room note:** Direct zero-in-degree query in Java over Apache AGE.
* **Settings:** `need.orphan_min_age_days` (default 3, limits 0 to 14).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. High
  priority for connecting isolated forum content.
* **Tests:** a page with 0 internal in-links scores 1.0; a page with 5
  in-links scores 0.0 on the orphan indicator.
* **Verified:** 2026-12-02.

### L5.2 Thinly-linked in-degree deficit

* **Origin:** paper-inspired (Page et al. 1999).
* **What it does:** Compares each page's internal in-degree against the
  median in-degree of its C4 topic cluster and scores the normalized
  deficit so under-linked pages catch up to their topical peers.
* **Sources:** Lawrence Page, Sergey Brin, Rajeev Motwani, and Terry
  Winograd, *The PageRank Citation Ranking: Bringing Order to the Web*,
  Stanford InfoLab Technical Report 1999 (http://ilpubs.stanford.edu:8090/422/).
* **Clean-room note:** Computes cluster-relative in-degree deficit in Java
  over Apache AGE and C4 cluster tables.
* **Settings:** `need.thin_link_threshold` (default 3, limits 1 to 10).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Broad
  structural need signal across all non-orphan pages.
* **Tests:** a page with 1 in-link in a cluster whose median is 8 scores
  higher than a page with 7 in-links.
* **Verified:** 2026-12-02.

### L5.3 Striking-distance ranking boost

* **Origin:** paper-inspired (Joachims et al. 2005).
* **What it does:** Boosts destination pages whose best Search Console
  query (C14.3) ranks in the striking-distance band (default positions 8 to
  30, peaking near position 8) where additional internal links have the
  highest marginal visibility upside.
* **Sources:** Thorsten Joachims et al., *Accurately Interpreting
  Clickthrough Data as Implicit Feedback*, ACM SIGIR 2005
  (https://doi.org/10.1145/1076034.1076063).
* **Clean-room note:** Maps Search Console average position into a peaked
  need curve in Java.
* **Settings:** `need.striking_min_pos` (default 8, limits 5 to 12),
  `need.striking_max_pos` (default 30, limits 20 to 50).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28.
  Directly aligns internal linking with Search Console upside.
* **Tests:** a page at position 10 outscores a page at position 2 and a
  page at position 60.
* **Verified:** 2026-12-02.

### L5.4 Click-depth distance from forum root

* **Origin:** paper-inspired (Broder et al. 2000).
* **What it does:** Computes shortest-path click depth from `{FORUM_ROOT}`
  and top-level category pages in Apache AGE, prioritizing deep pages
  (depth ≥ 4) to flatten crawl depth across 60,000+ threads.
* **Sources:** Andrei Broder et al., *Graph structure in the Web*, Computer
  Networks 2000 (https://doi.org/10.1016/S1389-1286(00)00083-9).
* **Clean-room note:** Standard breadth-first shortest-path depth computed
  in overnight Java batch jobs.
* **Settings:** `need.deep_page_min_clicks` (default 4, limits 3 to 8).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
  Improves crawlability of buried forum threads.
* **Tests:** a page at click depth 6 scores higher than a page at click
  depth 2.
* **Verified:** 2026-12-02.

### L5.5 PageRank-to-impressions under-linking gap

* **Origin:** paper-inspired (Page et al. 1999).
* **What it does:** Compares each page's internal PageRank percentile
  against its 90-day Search Console impression percentile; pages with high
  search demand but low internal PageRank receive a strong positive gap
  score.
* **Sources:** Lawrence Page et al., *The PageRank Citation Ranking*,
  Stanford 1999 (http://ilpubs.stanford.edu:8090/422/).
* **Clean-room note:** Computes percentile rank difference in Java between
  internal PageRank and Search Console impressions.
* **Settings:** `need.pr_gap_min_impressions` (default 20, limits 20 to
  100).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Finds
  high-value pages neglected by the current link graph.
* **Tests:** a page at the 90th impression percentile and 20th PageRank
  percentile scores high.
* **Verified:** 2026-12-02.

### L5.6 High-impression low-CTR opportunity need

* **Origin:** paper-inspired (Craswell et al. 2008).
* **What it does:** Compares a page's observed Search Console CTR against
  the site's position-expected CTR curve; pages with strong impressions and
  lagging CTR get a moderate need boost alongside C11 title checks.
* **Sources:** Nick Craswell, Onno Zoeter, Michael Taylor, and Bill
  Ramsey, *An Experimental Comparison of Click Position-Bias Models*, ACM
  WSDM 2008 (https://doi.org/10.1145/1341531.1341545).
* **Clean-room note:** Fits a site-local position-CTR baseline in Java over
  stored Search Console data.
* **Settings:** `need.ctr_min_impressions` (default 50, limits 20 to 200).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Complements position-based need with click performance.
* **Tests:** a page at position 6 with 1% CTR (site baseline 4%) scores
  higher need than one at 6% CTR.
* **Verified:** 2026-12-02.

### L5.7 Newly published cold-start boost

* **Origin:** paper-inspired (Schein et al. 2002).
* **What it does:** Gives a time-decaying cold-start need boost to newly
  published threads and autopilot articles (within `cold_start_days`) that
  still have fewer than `target_initial_links` incoming links.
* **Sources:** Andrew I. Schein, Alexandrin Popescul, Lyle H. Ungar, and
  David M. Pennock, *Methods and Metrics for Cold-Start Recommendations*,
  ACM SIGIR 2002 (https://doi.org/10.1145/564376.564421).
* **Clean-room note:** Linear age-decay cold-start boost computed in Java
  from XenForo thread creation dates.
* **Settings:** `need.cold_start_days` (default 30, limits 14 to 90),
  `need.target_initial_links` (default 3, limits 1 to 5).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Helps
  new articles get indexed and discovered rapidly.
* **Tests:** a 5-day-old article with 0 in-links gets a strong boost; a
  60-day-old article gets 0.
* **Verified:** 2026-12-02.

### L5.8 Unlinked topical authority deficit

* **Origin:** paper-inspired (Kleinberg 1999).
* **What it does:** Computes HITS authority scores over the forum link
  graph in overnight batches and compares them against content depth
  (entity coverage C3.8), boosting high-depth pages that have low graph
  authority.
* **Sources:** Jon M. Kleinberg, *Authoritative Sources in a Hyperlinked
  Environment*, JACM 1999 (https://doi.org/10.1145/324133.324140).
* **Clean-room note:** Standard HITS power iteration in Java over Apache
  AGE adjacency lists.
* **Settings:** `need.hits_iterations` (default 20, limits 10 to 50).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Surfaces strong content guides lacking graph authority.
* **Tests:** a comprehensive guide with low HITS authority outscores a
  thin thread with the same in-degree.
* **Verified:** 2026-12-02.

### L5.9 Declining-position recovery need

* **Origin:** paper-inspired (Efron 2010).
* **What it does:** Computes a 60-day Search Console position trend for
  evergreen pages (excluding core-update windows flagged by M1.4 and
  short-lived pages from C12.3), boosting pages whose average position has
  slipped by at least `min_slip_places`.
* **Sources:** Miles Efron, *Linear Time Series Models for Term Weighting
  in Information Retrieval*, ACM SIGIR 2010
  (https://doi.org/10.1145/1835449.1835531).
* **Clean-room note:** Simple linear slope over weekly Search Console
  positions in Java (Hipparchus, ADR-0021).
* **Settings:** `need.recovery_window_days` (default 60, limits 30 to
  120), `need.min_slip_places` (default 3.0, limits 1.5 to 10.0).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Helps
  defend slipping evergreen pages.
* **Tests:** an evergreen page slipping from position 6 to 11 scores high;
  a stable page scores 0.0.
* **Verified:** 2026-12-02.

### L5.10 Link-equity saturation dampening

* **Origin:** paper-inspired (Haveliwala 2002).
* **What it does:** Applies a smooth saturation penalty to pages that
  already sit in the top 3 for their best search and whose in-degree exceeds
  `need.saturation_in_degree`, redirecting link budget to pages with real need.
* **Sources:** Taher H. Haveliwala, *Topic-Sensitive PageRank*, WWW 2002
  (https://doi.org/10.1145/511446.511513).
* **Clean-room note:** Computes logistic saturation dampening in Java over
  in-degree and Search Console position.
* **Settings:** `need.saturation_in_degree` (default 25, limits 10 to
  100).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Keeps
  already-dominant hubs from absorbing all new links.
* **Tests:** a top-2 page with 40 in-links is dampened relative to a
  position-12 page with 3 in-links.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l5.<number>` (for example `methods.l5.1`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), orphan-page counts, and destination-need score distributions.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for L5.1 to L5.10? Recommendation:
   approve them as starting points for the autotuner.
