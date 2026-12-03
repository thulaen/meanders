# Family L27: precedent and citation authority (law)

Status: Approved by the owner on 2026-12-03 (ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

This law-inspired family treats canonical forum guides, official fixes, and
long-standing reference threads as legal precedents inside a citation network.
It scores foundational *stare decisis* authority, tracks precedent vitality vs.
depreciation when newer threads supersede older workarounds (Shepardizing),
distinguishes inward landmark authority from outward survey hubs, and decays
overruled or outdated advice cleanly.

Eight methods are paper-inspired from empirical legal-network and sociometric
citation literature and two (L27.9, L27.10) are patent-inspired from verified
historical-authority patents, all implemented clean-room in Java using JGraphT
and PostgreSQL history tables. Under the two-speed execution architecture
(ADR-0091, Part 34), precedent authority/hub scores, citation half-life curves,
and treatment-polarity graphs pre-compute during the nightly `Heavy-JVM` window
into PostgreSQL and Caffeine lookup tables; daytime candidate scoring reads
those tables in parallel via `StructuredTaskScope` inside the live latency
budget (`< 2s` p95).

## Weight balance (ADR-0017, ADR-0091)

Every method in L27 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be set
to zero or switched off by an agent or meta-algorithm (only the owner may
disable a method for safety via M1.10).

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L27.1 | Precedent hub-and-authority duality | Paper-inspired (Fowler et al. 2007) | 0.12 | 0.04 | 0.22 | 0.26 |
| L27.2 | Landmark stare-decisis centrality | Paper-inspired (Fowler & Jeon 2008) | 0.12 | 0.04 | 0.22 | 0.26 |
| L27.3 | Shepardizing treatment vitality score | Paper-inspired (Hansford & Spriggs 2006) | 0.11 | 0.04 | 0.20 | 0.24 |
| L27.4 | Precedent citation depreciation curve | Paper-inspired (Landes & Posner 1976) | 0.11 | 0.04 | 0.20 | 0.24 |
| L27.5 | Post-overruling citation half-life guard | Paper-inspired (Black & Spriggs 2013) | 0.10 | 0.03 | 0.18 | 0.22 |
| L27.6 | Cross-jurisdiction citation bridging | Paper-inspired (Lupu & Voeten 2012) | 0.10 | 0.03 | 0.18 | 0.22 |
| L27.7 | Doctrinal multi-factor authority index | Paper-inspired (van Opijnen 2012) | 0.09 | 0.03 | 0.17 | 0.21 |
| L27.8 | Attenuated status-chain endorsement | Paper-inspired (Katz 1953) | 0.09 | 0.03 | 0.17 | 0.21 |
| L27.9 | Historical link-stability endurance score | Patent-inspired (US7346839B2, expired) | 0.08 | 0.03 | 0.16 | 0.20 |
| L27.10 | Long-term citation behavior trust prior | Patent-inspired (US7716225B1, expired) | 0.08 | 0.03 | 0.16 | 0.20 |

## Methods

### L27.1 Precedent hub-and-authority duality

* **Origin:** paper-inspired (Fowler et al. 2007).
* **What it does:** Separates inward authority (foundational answer threads
  heavily cited by later posts) from outward hubness (comprehensive index or
  roundup threads that cite many strong answers), rewarding links that flow
  from topical hubs to genuine authorities and from new discussions to
  canonical precedents.
* **Sources:** James H. Fowler, Timothy R. Johnson, James F. Spriggs II,
  Sangick Jeon, and Paul J. Wahlbeck, *Network Analysis and the Law: Measuring
  the Legal Importance of Precedents at the U.S. Supreme Court*, Political
  Analysis 15(3), 2007, pages 324 to 346, DOI 10.1093/pan/mpm011.
* **Clean-room note:** Uses the published legal-citation hub/authority duality
  concept, implemented independently in Java via iterative normalized matrix
  updates over the forum's time-ordered link DAG during `Heavy-JVM`.
* **Settings:** `l27.fowler.iters` (default 25, limits 10 to 80),
  `l27.fowler.authority_blend` (default 0.65, limits 0.30 to 0.90).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Separates
  true answer authorities from directory-style link lists.
* **Tests:** a canonical answer cited by 10 well-curated guides scores higher
  authority than a thread cited only by low-authority replies.
* **Verified:** 2026-12-03.

### L27.2 Landmark stare-decisis centrality

* **Origin:** paper-inspired (Fowler & Jeon 2008).
* **What it does:** Tracks how long a foundational guide has continued to draw
  fresh citations from newer threads across multiple years, rewarding evergreen
  landmark threads that remain actively relied upon (*stare decisis*) over
  one-week viral spikes.
* **Sources:** James H. Fowler and Sangick Jeon, *The authority of Supreme
  Court precedent*, Social Networks 30(1), 2008, pages 16 to 30, DOI
  10.1016/j.socnet.2007.05.001.
* **Clean-room note:** Uses the published longitudinal inward-relevance
  centrality concept, computed independently in Java over annual citation
  cohorts in PostgreSQL.
* **Settings:** `l27.landmark.min_active_quarters` (default 4, limits 2 to 16),
  `l27.landmark.recency_weight` (default 0.40, limits 0.10 to 0.80).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Elevates
  proven enduring reference threads to the backbone of the forum.
* **Tests:** a guide cited steadily across 6 consecutive quarters outscores a
  thread with the same total citations confined to a single week 3 years ago.
* **Verified:** 2026-12-03.

### L27.3 Shepardizing treatment vitality score

* **Origin:** paper-inspired (Hansford & Spriggs 2006).
* **What it does:** Classifies how subsequent forum posts treat a linked thread
  (positive endorsement such as "this worked" or "confirmed fix" vs. negative
  treatment such as "outdated", "replaced by", or "no longer applies") using
  CoreNLP dependency and negation cues (`depparse` and `openie` from Pass 1 per
  ADR-0092, paired with a lightweight lexical stance table, never loading the
  excluded CoreNLP `sentiment` annotator) and discounts links pointing to
  negatively treated threads.
* **Sources:** Thomas G. Hansford and James F. Spriggs II, *The Politics of
  Precedent on the U.S. Supreme Court*, Princeton University Press, 2006, ISBN
  978-0691123547.
* **Clean-room note:** Uses the published precedent-vitality balance
  (positive minus negative subsequent treatments), implemented independently in
  Java over CoreNLP-extracted stance signals on citing posts.
* **Settings:** `l27.shepard.neg_weight` (default 2.0, limits 1.0 to 5.0),
  `l27.shepard.min_treatments` (default 2, limits 1 to 10).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Prevents
  Meanders from sending readers to broken or superseded advice.
* **Tests:** a thread with 4 negative "outdated/replaced" follow-up mentions
  scores strictly lower than an unchallenged peer with equal links.
* **Verified:** 2026-12-03.

### L27.4 Precedent citation depreciation curve

* **Origin:** paper-inspired (Landes & Posner 1976).
* **What it does:** Fits an economic capital-depreciation rate per forum
  category (fast-moving software/hardware sections depreciate quickly; classic
  fundamentals depreciate slowly) so linking respects each section's natural
  precedent lifespan.
* **Sources:** William M. Landes and Richard A. Posner, *Legal Precedent: A
  Theoretical and Empirical Analysis*, Journal of Law and Economics 19(2),
  1976, pages 249 to 307, DOI 10.1086/466868.
* **Clean-room note:** Uses the published citation-age depreciation model,
  fitted independently in Java per forum category from historical link click
  and organic-citation age curves.
* **Settings:** `l27.deprec.default_half_life_days` (default 365, limits 90 to
  1825), `l27.deprec.category_shrinkage` (default 0.25, limits 0.05 to 0.70).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Tailors
  age decay to each forum section's real obsolescence pace.
* **Tests:** in a fast-decay category, a 3-year-old thread depreciates faster
  than an identical-age thread in an evergreen category.
* **Verified:** 2026-12-03.

### L27.5 Post-overruling citation half-life guard

* **Origin:** paper-inspired (Black & Spriggs 2013).
* **What it does:** Detects when a newer official guide or owner-marked
  replacement thread supersedes an older thread (via C12 freshness signals or
  ledger supersession links) and rapidly transfers link-scoring preference to
  the superseding thread.
* **Sources:** Ryan C. Black and James F. Spriggs II, *The Citation and
  Depreciation of U.S. Supreme Court Precedent*, Journal of Empirical Legal
  Studies 10(2), 2013, pages 325 to 358, DOI 10.1111/jels.12012.
* **Clean-room note:** Uses the published sharp depreciation shift following
  negative overruling events, implemented independently in Java using Meanders'
  ledger supersession flags and C12 version-change annotations.
* **Settings:** `l27.overrule.discount_factor` (default 0.20, limits 0.05 to
  0.50), `l27.overrule.successor_boost` (default 1.35, limits 1.05 to 2.00).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Steers
  internal links smoothly from retired guides to their official replacements.
* **Tests:** marking Thread A superseded by Thread B immediately drops A's
  score and boosts B's score for identical candidate contexts.
* **Verified:** 2026-12-03.

### L27.6 Cross-jurisdiction citation bridging

* **Origin:** paper-inspired (Lupu & Voeten 2012).
* **What it does:** Identifies canonical guides that are cited across multiple
  distinct forum categories ("jurisdictions"), rewarding cross-section links to
  broadly persuasive reference pages while resisting parochial echo-chamber
  linking when a better cross-forum standard exists.
* **Sources:** Yonatan Lupu and Erik Voeten, *Precedent in International
  Courts: A Network Analysis of Case Citations by the European Court of Human
  Rights*, British Journal of Political Science 42(2), 2012, pages 413 to 439,
  DOI 10.1017/S0007123411000433.
* **Clean-room note:** Uses the published cross-jurisdiction citation-breadth
  metric, computed independently in Java over distinct XenForo node/category
  IDs citing each target thread.
* **Settings:** `l27.juris.min_sections` (default 2, limits 2 to 8),
  `l27.juris.breadth_log_scale` (default 1.0, limits 0.3 to 2.5).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Surfaces
  universal reference threads trusted across the whole community.
* **Tests:** a guide cited from 5 distinct forum sections outscores one with
  the same citation count confined to 1 section.
* **Verified:** 2026-12-03.

### L27.7 Doctrinal multi-factor authority index

* **Origin:** paper-inspired (van Opijnen 2012).
* **What it does:** Combines structured legal-style metadata factors (pinned or
  sticky status, author expertise tier, number of verified replies, and inward
  citation depth) into a normalized doctrinal authority prior so newly written
  high-value guides can earn links before accumulating years of citations.
* **Sources:** Marc van Opijnen, *Citation Analysis and Beyond: in Search of
  Indicators Measuring Case Law Importance*, Legal Knowledge and Information
  Systems (JURIX 2012), Frontiers in Artificial Intelligence and Applications
  250, 2012, pages 95 to 104, DOI 10.3233/978-1-61499-167-0-95.
* **Clean-room note:** Uses the published multi-signal case-importance framing
  combining structural metadata with citation metrics, written independently in
  Java from XenForo thread metadata and C8 quality signals.
* **Settings:** `l27.doctrine.metadata_weight` (default 0.40, limits 0.15 to
  0.70), `l27.doctrine.citation_weight` (default 0.60, limits 0.30 to 0.85).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Prevents
  cold-start citation lag from starving new official reference posts.
* **Tests:** a newly published authoritative sticky guide with zero citations
  still earns a non-trivial doctrinal authority score.
* **Verified:** 2026-12-03.

### L27.8 Attenuated status-chain endorsement

* **Origin:** paper-inspired (Katz 1953).
* **What it does:** Measures transitive endorsement along time-ordered directed
  citation chains (a newer thread endorsing an older thread that endorses a
  core manual), attenuating each hop geometrically so deeper foundational
  precedents get fair credit without cycle amplification.
* **Sources:** Leo Katz, *A new status index derived from sociometric
  analysis*, Psychometrika 18(1), 1953, pages 39 to 43, DOI 10.1007/BF02289026.
* **Clean-room note:** Uses the published attenuated-path status index applied
  strictly to the chronological citation DAG in Java during `Heavy-JVM`.
* **Settings:** `l27.status.attenuation` (default 0.30, limits 0.05 to 0.50),
  `l27.status.max_chain_hops` (default 4, limits 2 to 6).
* **Weight:** start 0.09, floor 0.03, ceiling 0.17, share cap 0.21. Captures
  multi-generation endorsement chains across long-lived forum topics.
* **Tests:** a foundational guide endorsed by two generations of downstream
  guides scores higher than a dead-end leaf with identical direct in-degree.
* **Verified:** 2026-12-03.

### L27.9 Historical link-stability endurance score

* **Origin:** patent-inspired (`US7346839B2`).
* **What it does:** Evaluates the stability of a destination thread's inbound
  link profile and edit/revision cadence over time, rewarding steady durable
  reference threads over volatile threads experiencing erratic link churn.
* **Sources:** Patent `US7346839B2`, *Information retrieval based on
  historical data*, assignee Google Inc., filed 2003-12-31 (priority
  2003-09-30), granted 2008-03-18, status on 2026-12-03: Expired - Lifetime.
  Independent claims cover identifying a document, determining historical data
  associated with changes to the document or links pointing to it over time,
  and generating a score based at least partly on that historical data.
  (Reviewed independent claim 1 and abstract on Google Patents; did not copy
  specification formulas or wording.)
* **Clean-room note:** Inspired by the published general idea of using document
  and link history stability as a trust cue; Meanders computes its own rolling
  variance of first-party internal link counts and XenForo revision logs in
  Java, without copying any claims, formulas, or wording, and never claims how
  any search engine ranks pages.
* **Settings:** `l27.hist.stability_window_days` (default 180, limits 60 to
  730), `l27.hist.churn_penalty` (default 0.30, limits 0.05 to 0.80).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Favors
  dependable reference pages with consistent historical endorsement.
* **Tests:** a thread with steady inbound link growth scores higher than a
  thread with identical current links that suffered repeated broken-link churn.
* **Verified:** 2026-12-03.

### L27.10 Long-term citation behavior trust prior

* **Origin:** patent-inspired (`US7716225B1`).
* **What it does:** Combines verified long-term reader return clicks and owner
  accept-rate persistence on links pointing to a destination thread into a
  conservative Bayesian trust prior that protects proven guides from short-
  term noise.
* **Sources:** Patent `US7716225B1`, *Ranking documents based on user behavior
  and/or feature data*, assignee Google Inc., filed 2004-06-17, granted
  2010-05-11, status on 2026-12-03: Expired - Lifetime. Independent claims
  cover associating links with features or user-selection probabilities and
  computing link-based document weights from those selection likelihoods rather
  than treating all links equally. (Reviewed independent claim 1 and abstract
  on Google Patents; did not copy specification formulas or wording.)
* **Clean-room note:** Inspired by the published idea of weighting documents
  using longitudinal aggregate user-interaction reliability; Meanders computes
  its own first-party GA4 and owner-acceptance Beta-Binomial prior in Java
  without copying any claims, formulas, or wording, and never claims how any
  search engine ranks pages.
* **Settings:** `l27.behavior.prior_strength` (default 10.0, limits 2.0 to
  50.0), `l27.behavior.window_days` (default 180, limits 30 to 365).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Anchors
  precedent scoring in real long-term reader satisfaction.
* **Tests:** a target with 80% sustained click engagement over 100 observations
  outscores a 1-for-1 lucky target due to Bayesian shrinkage.
* **Verified:** 2026-12-03.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l27.<number>` (for example
  `methods.l27.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports calls, live lookup latency (p50 and p95),
  `Heavy-JVM` pre-compute duration, superseded/overruled target counts, cache
  hit ratio, and memory usage under `resources.cap_gb` (Part 34).

## Open questions

Open questions: none. Approved by ADR-0091.
