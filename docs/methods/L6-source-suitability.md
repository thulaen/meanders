# Family L6: source suitability

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family scores which forum pages make the strongest internal-link
sources based on reader reach (Search Console and GA4, respecting their
3-day and 1–2 day data lags per M1.9), topical authority, graph position,
and prose readiness.

All ten methods in this family are researched from primary peer-reviewed
papers (Appendix A step 4). Every method is implemented clean-room in Java
over Apache AGE (ADR-0010), PostgreSQL, and first-party analytics data.

## Weight balance (ADR-0017)

Every method in L6 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L6.1 | Internal PageRank source equity | Paper-inspired (Page et al. 1999) | 0.14 | 0.04 | 0.24 | 0.28 |
| L6.2 | Out-link dilution penalty | Paper-inspired (Page et al. 1999) | 0.11 | 0.04 | 0.20 | 0.24 |
| L6.3 | HITS hub score | Paper-inspired (Kleinberg 1999) | 0.09 | 0.03 | 0.18 | 0.22 |
| L6.4 | Organic search reach (Search Console) | Paper-inspired (Joachims et al. 2005) | 0.12 | 0.04 | 0.22 | 0.26 |
| L6.5 | GA4 engaged-reader reach | Paper-inspired (Fox et al. 2005) | 0.12 | 0.04 | 0.22 | 0.26 |
| L6.6 | Topic-cluster topical authority | Paper-inspired (Haveliwala 2002) | 0.11 | 0.04 | 0.20 | 0.24 |
| L6.7 | Shallow click-depth proximity | Paper-inspired (Broder et al. 2000) | 0.08 | 0.03 | 0.16 | 0.20 |
| L6.8 | Content quality and prose readiness | Paper-inspired (Agichtein et al. 2008) | 0.09 | 0.03 | 0.18 | 0.22 |
| L6.9 | Evergreen traffic stability | Paper-inspired (Efron 2010) | 0.07 | 0.02 | 0.14 | 0.18 |
| L6.10 | Historical add-on click-through yield | Paper-inspired (Craswell et al. 2008) | 0.07 | 0.02 | 0.14 | 0.18 |

## Methods

### L6.1 Internal PageRank source equity

* **Origin:** paper-inspired (Page et al. 1999).
* **What it does:** Scores a candidate source page by its log-normalized
  internal PageRank in Apache AGE (ADR-0010), favoring well-connected pages
  that pass meaningful graph equity to linked destinations.
* **Sources:** Lawrence Page, Sergey Brin, Rajeev Motwani, and Terry
  Winograd, *The PageRank Citation Ranking: Bringing Order to the Web*,
  Stanford InfoLab Technical Report 1999 (http://ilpubs.stanford.edu:8090/422/).
* **Clean-room note:** Standard internal PageRank power iteration in Java
  over the forum link graph.
* **Settings:** `source.pagerank_damping` (default 0.85, limits 0.70 to
  0.95).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Core
  graph-equity signal for link sources.
* **Tests:** a well-linked hub thread outscores an isolated low-PageRank
  thread.
* **Verified:** 2026-12-02.

### L6.2 Out-link dilution penalty

* **Origin:** paper-inspired (Page et al. 1999).
* **What it does:** Penalizes candidate source pages that already contain
  many outgoing internal links (`out_degree`), reflecting both equity
  dilution and reader click-attention dilution.
* **Sources:** Lawrence Page et al., *The PageRank Citation Ranking*,
  Stanford 1999 (http://ilpubs.stanford.edu:8090/422/).
* **Clean-room note:** Inverse-out-degree decay factor computed in Java
  over Apache AGE out-link counts.
* **Settings:** `source.max_soft_out_links` (default 15, limits 5 to 40).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Keeps
  Meanders from overloading a few busy posts with dozens of links.
* **Tests:** a page with 2 existing out-links outscores an equal-PageRank
  page with 25 existing out-links.
* **Verified:** 2026-12-02.

### L6.3 HITS hub score

* **Origin:** paper-inspired (Kleinberg 1999).
* **What it does:** Scores candidate source pages by their HITS hub score
  in the forum link graph, favoring pages that already serve as useful
  reference hubs pointing to authoritative threads.
* **Sources:** Jon M. Kleinberg, *Authoritative Sources in a Hyperlinked
  Environment*, JACM 1999 (https://doi.org/10.1145/324133.324140).
* **Clean-room note:** Reuses overnight HITS hub scores computed in Java
  alongside L5.8.
* **Settings:** `source.hits_iterations` (default 20, limits 10 to 50).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22.
  Identifies natural hub sources in the link graph.
* **Tests:** a guide thread linking to five authoritative threads scores
  higher than a thread with no authoritative out-links.
* **Verified:** 2026-12-02.

### L6.4 Organic search reach (Search Console)

* **Origin:** paper-inspired (Joachims et al. 2005).
* **What it does:** Scores source pages by log-scaled 90-day Search Console
  clicks and impressions (respecting the 3-day lag per M1.9), prioritizing
  source pages that actively attract search visitors.
* **Sources:** Thorsten Joachims et al., *Accurately Interpreting
  Clickthrough Data as Implicit Feedback*, ACM SIGIR 2005
  (https://doi.org/10.1145/1076034.1076063).
* **Clean-room note:** Log-normalized Search Console reach score computed
  in Java over stored first-party data.
* **Settings:** `source.gsc_window_days` (default 90, limits 28 to 180).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Links
  placed on high-reach pages drive real reader clicks.
* **Tests:** a page with 500 organic clicks in 90 days outscores a page
  with 0 clicks.
* **Verified:** 2026-12-02.

### L6.5 GA4 engaged-reader reach

* **Origin:** paper-inspired (Fox et al. 2005).
* **What it does:** Scores source pages by GA4 engaged sessions and average
  engaged time (respecting the 1–2 day lag per M1.9), favoring pages where
  readers spend time reading rather than bouncing immediately.
* **Sources:** Steve Fox et al., *Evaluating implicit measures to improve
  web search*, ACM TOIS 2005 (https://doi.org/10.1145/1059981.1059982).
* **Clean-room note:** Computes normalized engaged-session reach in Java
  over stored GA4 page metrics.
* **Settings:** `source.ga4_min_engaged_seconds` (default 20, limits 10 to
  60).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Pairs
  search reach with actual on-page reader engagement.
* **Tests:** a page with 200 engaged sessions (90s avg) outscores a page
  with 200 sessions that bounce in 5s.
* **Verified:** 2026-12-02.

### L6.6 Topic-cluster topical authority

* **Origin:** paper-inspired (Haveliwala 2002).
* **What it does:** Combines topic-sensitive PageRank within the page's C4
  topic cluster with its C3.8 entity coverage so links originate from
  topically authoritative pages in the same domain.
* **Sources:** Taher H. Haveliwala, *Topic-Sensitive PageRank*, WWW 2002
  (https://doi.org/10.1145/511446.511513).
* **Clean-room note:** Topic-scoped PageRank computed in Java over C4
  cluster subgraphs in Apache AGE.
* **Settings:** `source.topic_pr_damping` (default 0.85, limits 0.70 to
  0.95).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24.
  Ensures link equity comes from topically relevant authority.
* **Tests:** a central guide inside the same topic cluster outscores an
  off-topic high-PageRank thread.
* **Verified:** 2026-12-02.

### L6.7 Shallow click-depth proximity

* **Origin:** paper-inspired (Broder et al. 2000).
* **What it does:** Favors source pages close to `{FORUM_ROOT}` (click
  depth 1–3 from L5.4's BFS depth map) so adding an outgoing link from them
  meaningfully shortens the destination page's click depth.
* **Sources:** Andrei Broder et al., *Graph structure in the Web*, Computer
  Networks 2000 (https://doi.org/10.1016/S1389-1286(00)00083-9).
* **Clean-room note:** Inverse click-depth score computed in Java from
  L5.4's BFS depth table.
* **Settings:** `source.shallow_max_clicks` (default 3, limits 1 to 5).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
  Flattens site architecture when linking to deep destinations.
* **Tests:** a source page at depth 2 outscores a source page at depth 6.
* **Verified:** 2026-12-02.

### L6.8 Content quality and prose readiness

* **Origin:** paper-inspired (Agichtein et al. 2008).
* **What it does:** Scores whether the source post has enough clean,
  non-quoted, non-code prose (outside L10.4 forbidden BBCode zones) to
  support natural in-sentence link placement without looking forced.
* **Sources:** Eugene Agichtein et al., *Finding High-Quality Content in
  Social Media*, ACM WSDM 2008 (https://doi.org/10.1145/1341531.1341557).
* **Clean-room note:** Lightweight Java prose-ratio and word-count scorer
  over parsed BBCode.
* **Settings:** `source.min_clean_prose_words` (default 80, limits 30 to
  200).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22.
  Avoids suggesting links inside 1-line replies or code-only posts.
* **Tests:** a 200-word prose post scores high; a 15-word post mostly
  inside `[QUOTE]` scores near zero.
* **Verified:** 2026-12-02.

### L6.9 Evergreen traffic stability

* **Origin:** paper-inspired (Efron 2010).
* **What it does:** Measures consistency of Search Console impressions
  across rolling weeks (down-weighting transient news spikes from C13.2 and
  `short_lived` pages from C12.3) so links sit on durable evergreen sources.
* **Sources:** Miles Efron, *Linear Time Series Models for Term Weighting
  in Information Retrieval*, ACM SIGIR 2010
  (https://doi.org/10.1145/1835449.1835531).
* **Clean-room note:** Computes inverse coefficient of variation over
  weekly impressions in Java.
* **Settings:** `source.stability_window_weeks` (default 12, limits 4 to
  26).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18.
  Prioritizes durable link placements over short-lived spikes.
* **Tests:** a page with steady weekly impressions outscores a single-week
  spike page with the same total impressions.
* **Verified:** 2026-12-02.

### L6.10 Historical add-on click-through yield

* **Origin:** paper-inspired (Craswell et al. 2008).
* **What it does:** Uses first-party GA4 custom-event click data on
  previously Meanders-placed internal links (handoff brief day-one
  prerequisite) with empirical-Bayes shrinkage to boost source pages whose
  readers historically click placed links.
* **Sources:** Nick Craswell et al., *An Experimental Comparison of Click
  Position-Bias Models*, ACM WSDM 2008
  (https://doi.org/10.1145/1341531.1341545).
* **Clean-room note:** Empirical-Bayes smoothed click-yield rate computed
  in Java from GA4 link-click events.
* **Settings:** `source.click_yield_prior_views` (default 100, limits 20
  to 500).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18.
  Rewards proven high-CTR source pages once history accumulates.
* **Tests:** a source page with 5% link CTR over 400 views outscores one
  with 0.5% CTR; a page with 0 history falls back to the site prior.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l6.<number>` (for example `methods.l6.1`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), and source-suitability score distributions.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for L6.1 to L6.10? Recommendation:
   approve them as starting points for the autotuner.
