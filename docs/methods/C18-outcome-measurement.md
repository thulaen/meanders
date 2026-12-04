# Family C18: outcome measurement and attribution

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family measures what changed after an article or an internal link goes
live. It produces the measurement inputs that the evidence layer (M2) turns
into lift estimates, and that the search model (part 21) and the autotuner
use as outcomes. It decides nothing by itself: it never ranks a candidate,
changes a setting or places a link.

Two methods (C18.1, C18.10) are owner-designed and describe measurement the
brief already requires (GA4 link tagging and the data lag windows). Eight
methods are paper-inspired. Each is implemented clean-room in Java from the
published idea only, never from the authors' code.

## Weight balance (ADR-0017)

No method in this family has a weight. A method that only measures has no weight (README rule, added with this family). Each one is a measurement: it writes
an outcome record, and a scoring method or a meta-algorithm reads it later.
Measurements can't be balanced against each other, because they don't compete
for a share of one score. Their settings are bounded by M1 instead: each
setting below has a default and limits, and M1.1 holds the allowed values of
any list or name. The methods that read these measurements (L18 and the
search model) carry the weights. No agent or meta-algorithm
can switch a measurement off (ADR-0017). Only the owner can, for safety
(M1.10).

## How the methods fit together

1. C18.1 and C18.10 collect and align the raw clicks and page measures.
2. C18.7 turns position into an expected click rate, so a gain in position is
   not mistaken for a better link.
3. C18.6 judges whether a click was worth having.
4. C18.8 flags pages whose outcome is influenced by neighbors.
5. C18.4, C18.5 and C18.9 estimate lift against a counterfactual. M2.4 and
   M2.5 apply the significance rules.
6. C18.2 and C18.3 split credit when several links or changes touched the same
   outcome.

## Methods

### C18.1 Placed-link click measurement

* **Origin:** owner-designed (brief: link tagging fixed in Phase 1, GA4
  tagging from the first placed link; amended by ADR-0096 Gap 97 and ADR-0097
  Gaps 245, 256).
* **What it does:** Records every click on a placed internal link using the
  clean render-time `data-meanders-*` HTML attributes and client click listener
  (never URL query parameters, Part 10), paired with the optional zero-PII
  first-party aggregate click counter polled via `/feedback` when GA4 `(other)`
  row grouping hides long-tail `suggestion_id` rows (Part 5, Part 10). A click
  belongs to one link placement, one source page and one destination page. An
  unattributed click is recorded as untagged, never as zero clicks.
* **Sources:** the handoff brief, XenForo add-on and GA4 sections; Part 5 and
  Part 10 (`ADR-0096`, `ADR-0097`).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `c18.min_click_window_days` (default 7, limits 3 to 28); clean
  render-time tracking attributes are fixed by Part 10 (no URL query parameter).
* **Weight:** none (measurement).
* **Tests:** a `data-meanders-*` click event joins the right placement; an
  unattributed click is counted as untagged; a bot-flagged or non-`isTrusted`
  event is excluded.
* **Verified:** 2026-12-04.

### C18.2 Data-driven multi-touch credit

* **Origin:** paper-inspired.
* **What it does:** When a visit passes through several placed links before
  it ends in a valued outcome, this method gives each link a share of the
  credit. It learns the shares from observed paths instead of fixing them by
  rule.
* **Sources:** Xuhui Shao and Lexin Li, *Data-driven multi-touch attribution
  models*, KDD 2011, pages 258 to 264, DOI 10.1145/2020408.2020453
  ([record](https://bibtex.github.io/KDD-2011-ShaoL.html)).
* **Clean-room note:** The published idea is learning each touchpoint's
  contribution from path data. Meanders uses its own path table (click paths
  between forum pages) and its own Java estimator. It copies no formula or
  wording.
* **Settings:** `c18.credit_min_paths` (default 500, limits 100 to 5,000),
  `c18.credit_max_path_len` (default 6, limits 3 to 12).
* **Weight:** none (measurement).
* **Tests:** with two links always seen together, credit sums to the
  outcome; with too few paths, the method reports "not enough data".
* **Verified:** 2026-12-02.

### C18.3 Counterfactual removal credit

* **Origin:** paper-inspired.
* **What it does:** Asks how often the outcome would not have happened if one
  link had been absent, by comparing visits that saw the link with similar
  visits that did not. It reports a causal credit next to the learned credit
  from C18.2, so the owner can see where the two disagree.
* **Sources:** Brian Dalessandro, Claudia Perlich, Ori Stitelman and Foster
  Provost, *Causally motivated attribution for online advertising*, ADKDD
  2012, DOI 10.1145/2351356.2351363
  ([dblp](https://dblp.uni-trier.de/rec/conf/adkdd/DalessandroPSP12.html)).
* **Clean-room note:** Inspired by a causal view of channel credit.
  Meanders applies it to page paths with its own matching rules. It copies no
  formula.
* **Settings:** `c18.match_covariates` (default topic group, page age and
  traffic band), `c18.match_min_pairs` (default 200, limits 50 to 2,000).
* **Weight:** none (measurement).
* **Tests:** a link with no effect gets near-zero credit; matching fails
  loudly when pairs are too few.
* **Verified:** 2026-12-02.

### C18.4 Synthetic control for page groups

* **Origin:** paper-inspired.
* **What it does:** Builds a weighted blend of untouched pages that tracks a
  treated page group before the change. After the change, the gap between the
  treated group and the blend is the estimated effect.
* **Sources:** Alberto Abadie, Alexis Diamond and Jens Hainmueller,
  *Synthetic Control Methods for Comparative Case Studies*, Journal of the
  American Statistical Association 105(490), 2010, pages 493 to 505, DOI
  10.1198/jasa.2009.ap08746
  ([MIT repository](https://dspace.mit.edu/handle/1721.1/59447)).
* **Clean-room note:** The published idea is a convex blend of control units.
  Meanders builds its own pool from holdout pages (M4.10) and solves the
  weights with its own constrained fit in Java.
* **Settings:** `c18.synth_pre_weeks` (default 12, limits 6 to 26),
  `c18.synth_pool_min` (default 20, limits 10 to 200).
* **Weight:** none (measurement).
* **Tests:** a treated series built from the pool recovers a known injected
  lift; a pool that is too small is refused.
* **Verified:** 2026-12-02.

### C18.5 Bayesian counterfactual time series

* **Origin:** paper-inspired.
* **What it does:** Fits a time-series model on pre-change data and related
  control series, forecasts what would have happened, and reports the gap with
  an uncertainty range.
* **Sources:** Kay H. Brodersen, Fabian Gallusser, Jim Koehler, Nicolas Remy
  and Steven L. Scott, *Inferring causal impact using Bayesian structural
  time-series models*, Annals of Applied Statistics 9(1), 2015, pages 247 to
  274, DOI 10.1214/14-AOAS788
  ([arXiv 1506.00356](https://arxiv.org/abs/1506.00356)).
* **Clean-room note:** The published idea is a modeled counterfactual with
  control series. Meanders writes its own state-space model in Java. It never
  uses the authors' package or code.
* **Settings:** `c18.bsts_pre_days` (default 90, limits 56 to 365),
  `c18.bsts_interval` (default 0.95, limits 0.8 to 0.99).
* **Weight:** none (measurement).
* **Tests:** a flat series with no change gives an interval containing zero;
  a step of known size is recovered inside the interval.
* **Verified:** 2026-12-02.

### C18.6 Click satisfaction from dwell time

* **Origin:** paper-inspired.
* **What it does:** Judges whether a clicked link led to a satisfied visit
  using dwell time on the destination, compared with typical dwell for that
  kind of page. Meanders has no satisfaction labels, so a second page view
  within the session is the proxy for a satisfied visit.
* **Sources:** Youngho Kim, Ahmed Hassan Awadallah, Ryen W. White and Imed
  Zitouni, *Modeling dwell time to predict click-level satisfaction*, WSDM
  2014, pages 193 to 202, DOI 10.1145/2556195.2556220
  ([paper](https://www.microsoft.com/en-us/research/wp-content/uploads/2016/02/KimWSDM2014.pdf)).
* **Clean-room note:** The published idea is dwell time compared against
  per-segment distributions. Meanders learns its own distributions per page
  type from GA4 engagement data. It uses no published thresholds.
* **Settings:** `c18.dwell_segments` (default page type by length band),
  `c18.dwell_min_visits` (default 100, limits 30 to 1,000).
* **Weight:** none (measurement).
* **Tests:** a long dwell on a short page counts as satisfied; a segment with
  too few visits falls back to the site-wide curve and says so.
* **Verified:** 2026-12-02.

### C18.7 Expected click rate by position

* **Origin:** paper-inspired.
* **What it does:** Estimates how many clicks a link should get at its
  position, so a link in a prominent place isn't credited for the position
  alone. The outcome is a click rate above or below expectation.
* **Sources:** Matthew Richardson, Ewa Dominowska and Robert Ragno,
  *Predicting clicks: estimating the click-through rate for new ads*, WWW
  2007, pages 521 to 530
  ([record](https://dblp.dagstuhl.de/rec/conf/www/RichardsonDR07.html)).
* **Clean-room note:** One element of the published work is to normalize observed clicks by
  position before comparing. C18.7 only measures the expected rate. L18 owns
  the learning from accept and reject decisions and its position-bias
  correction. Meanders computes its own position curve from
  post and thread positions on the forum. It copies no model.
* **Settings:** `c18.position_bins` (default 8, limits 4 to 20),
  `c18.position_min_views` (default 1,000, limits 200 to 10,000).
* **Weight:** none (measurement).
* **Tests:** two equal links at different positions end with equal adjusted
  rates; a bin with too few views is merged with its neighbor.
* **Verified:** 2026-12-02.

### C18.8 Spillover and interference check

* **Origin:** paper-inspired.
* **What it does:** Flags pages whose outcome may be changed by links placed on
  their neighbors, so a control page that is linked from treated pages is not
  treated as untouched.
* **Sources:** Peter M. Aronow and Cyrus Samii, *Estimating average causal
  effects under general interference, with application to a social network
  experiment*, Annals of Applied Statistics 11(4), 2017, pages 1912 to 1947,
  DOI 10.1214/16-AOAS1005
  ([arXiv 1305.6156](https://arxiv.org/abs/1305.6156)).
* **Clean-room note:** The published idea is an exposure map from assignments
  to who is exposed. Meanders defines its own exposure classes from the link
  graph (directly linked, one hop away, unlinked). The same rule
  applies to the M4.10 holdout: a holdout page that receives a link from a
  treated page is no longer a clean control. It copies no estimator.
* **Settings:** `c18.exposure_hops` (default 2, limits 1 to 3).
* **Weight:** none (measurement).
* **Tests:** a control page that receives a link from a treated page is
  labeled exposed and dropped from the clean control set.
* **Verified:** 2026-12-02.

### C18.9 Staggered-start lift check

* **Origin:** paper-inspired.
* **What it does:** Estimates lift when links start on different dates, by
  comparing each start group only with pages not yet treated, and it reports
  pre-start trend differences so a bad control group is visible.
* **Sources:** Brantly Callaway and Pedro H. C. Sant'Anna,
  *Difference-in-Differences with multiple time periods*, Journal of
  Econometrics 225(2), 2021, pages 200 to 230, DOI
  10.1016/j.jeconom.2020.12.001
  ([record](https://econpapers.repec.org/RePEc:eee:econom:v:225:y:2021:i:2:p:200-230)).
* **Clean-room note:** The published idea is group-by-start-date comparisons
  with never-treated or not-yet-treated controls. Meanders writes its own
  group builder over placement dates. It copies no code or formulas.
* **Settings:** `c18.start_group_days` (default 7, limits 1 to 28),
  `c18.pretrend_warn` (default 0.1 relative gap, limits 0.02 to 0.3).
* **Weight:** none (measurement).
* **Tests:** two start groups with a known lift give the right lift per
  group; a pre-start gap above the warning level is reported.
* **Verified:** 2026-12-02.

### C18.10 Measurement window and lag alignment

* **Origin:** owner-designed (brief: Search Console lag of 3 days, GA4 lag of 1
  to 2 days, measurement window of 4 to 8 weeks).
* **What it does:** Aligns every measure to the date the data became final.
  A day inside the lag window is marked provisional and kept out of lift
  estimates until it is final. It also closes each measurement window after
  the configured length.
* **Sources:** the handoff brief; M1.9 (data freshness guard) and M2.4.
  C18.10 only marks data provisional. M1.9 enforces the block on decisions
  that use it.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `evidence.did.window_weeks` (owned by part 8),
  `guard.fresh.gsc_lag_days` (owned by part 9 / M1.9), and
  `guard.fresh.ga4_lag_days` (owned by part 5 / M1.9), all indexed in part 27
  (ADR-0090).
* **Weight:** none (measurement).
* **Tests:** a day inside the lag window stays provisional; the window closes
  on the configured day; a late Search Console revision updates the stored
  value and keeps the old one in history.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c18.<number>` (for example
  `methods.c18.5`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of records produced, the share of records marked
  provisional or "not enough data", and its input data age.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **No weights.** Do you accept that this family has no weights, because each
   method is a measurement and not a score? Recommendation: accept.
2. **Valued outcome.** Which outcome should C18.2 and C18.3 give credit for?
   Recommendation: a click on a placed link followed by a second page view.
   Question for the owner: do you want a different outcome, such as a thread
   reply?
3. **Estimator choice.** Do C18.4, C18.5 and C18.9 all run for every
   measurement, or does M3 pick one per case? Recommendation: all three run,
   and M2 uses their agreement as a quality signal.
