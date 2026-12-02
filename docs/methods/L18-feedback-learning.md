# Family L18: feedback learning

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family learns from what the owner does with suggestions: accept, reject
or edit, and what readers do with placed links (C18). The owner decides on
suggestions in a list, and the position in that list changes what the owner
sees first, so raw decisions are biased. This family estimates that bias and
corrects it, so L13 trains on fair labels and L19 knows what to explore.

L18 supplies three things: corrected training labels, a propensity (the
chance that the owner looked at a suggestion at its position), and
preference pairs. Nine methods are paper-inspired, and each is implemented
clean-room in Java from the published idea only. One (L18.10) is a rule, approved in ADR-0029,
that fixes how decisions become labels. Its accept, reject and
owner-outranks-agent parts follow ADR-0003; its edit rule was an agent proposal approved in ADR-0029.

## Weight balance (ADR-0017)

L18.10 is a rule (`Weight: none (rule)`). The nine scoring methods are
estimators of the same quantity, the chance that a suggestion was examined.
Their starting weights are the shares they hold in the combined estimate, and
they sum to 1.00. Each has a floor above zero, a ceiling and a share cap. No
method can be set to zero or switched off by an agent or meta-algorithm; only
the owner can, for safety (M1.10). Starting weights are proposals until
outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L18.1 | Inverse-propensity weighting | Paper-inspired (Joachims et al. 2017) | 0.14 | 0.04 | 0.24 | 0.28 |
| L18.2 | Bias estimation from result-list swaps | Paper-inspired (Wang et al. 2018) | 0.12 | 0.04 | 0.20 | 0.24 |
| L18.3 | Joint propensity and relevance learning | Paper-inspired (Ai et al. 2018) | 0.12 | 0.04 | 0.20 | 0.24 |
| L18.4 | Position-bias model comparison | Paper-inspired (Craswell et al. 2008) | 0.10 | 0.03 | 0.18 | 0.22 |
| L18.5 | Dynamic Bayesian click model | Paper-inspired (Chapelle & Zhang 2009) | 0.12 | 0.04 | 0.20 | 0.24 |
| L18.6 | User browsing model | Paper-inspired (Dupret & Piwowarski 2008) | 0.10 | 0.03 | 0.18 | 0.22 |
| L18.7 | Preference pairs from decisions | Paper-inspired (Joachims et al. 2005) | 0.10 | 0.03 | 0.18 | 0.22 |
| L18.8 | Policy-aware top-k correction | Paper-inspired (Oosterhuis & de Rijke 2020) | 0.10 | 0.03 | 0.18 | 0.22 |
| L18.9 | Bias estimation without interventions | Paper-inspired (Agarwal et al. 2019) | 0.10 | 0.03 | 0.18 | 0.22 |
| L18.10 | Decision-to-label rules | Approved (ADR-0029; agent-proposed; ADR-0003 parts owner-designed) | none (rule) | — | — | — |

## Methods

### L18.1 Inverse-propensity weighting

* **Origin:** paper-inspired.
* **What it does:** Gives each decision a training weight equal to one divided
  by the chance that the owner examined that suggestion, so suggestions shown
  low in the list count more when they are accepted.
* **Sources:** Thorsten Joachims, Adith Swaminathan and Tobias Schnabel,
  *Unbiased Learning-to-Rank with Biased Feedback*, WSDM 2017, pages 781 to
  789, DOI 10.1145/3018661.3018699
  ([record](https://doi.org/10.1145/3018661.3018699)).
* **Clean-room note:** The published idea is reweighting by examination
  probability. Meanders writes its own weighting and clips the weights with
  its own cap.
* **Settings:** `fb.ipw.max_weight` (default 10, limits 2 to 50).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28.
* **Tests:** a decision at position 5 weighs more than the same decision at
  position 1; weights never exceed `max_weight`.
* **Verified:** 2026-12-02.

### L18.2 Bias estimation from result-list swaps

* **Origin:** paper-inspired.
* **What it does:** Estimates how much position matters from the logged
  decisions alone, by fitting a regression over the suggestion features and
  the position shown with an expectation-maximization loop, with no extra
  experiment needed.
* **Sources:** Xuanhui Wang, Nadav Golbandi, Michael Bendersky, Donald
  Metzler and Marc Najork, *Position Bias Estimation for Unbiased Learning to
  Rank in Personal Search*, WSDM 2018, pages 610 to 618
  ([DOI](https://doi.org/10.1145/3159652.3159732), [listing](https://research.google/pubs/position-bias-estimation-for-unbiased-learning-to-rank-in-personal-search/)).
* **Clean-room note:** The published idea is a regression-based expectation-maximization
  estimate of position bias from click logs. Meanders uses its own features,
  its own regression and its own stopping rule; the use of swaps between
  rankers is the separate idea in L18.9.
* **Settings:** `fb.swap.min_pairs` (default 200, limits 50 to 5,000).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** a synthetic log with a known position effect recovers it within a
  tolerance; fewer than `min_pairs` returns "not enough data".
* **Verified:** 2026-12-02.

### L18.3 Joint propensity and relevance learning

* **Origin:** paper-inspired.
* **What it does:** Trains the ranker and the position-bias estimate together,
  each one correcting the other, so no separate bias experiment is needed.
* **Sources:** Qingyao Ai, Keping Bi, Cheng Luo, Jiafeng Guo and W. Bruce
  Croft, *Unbiased Learning to Rank with Unbiased Propensity Estimation*,
  SIGIR 2018, pages 385 to 394, DOI 10.1145/3209978.3209986
  ([record](https://doi.org/10.1145/3209978.3209986)).
* **Clean-room note:** The published idea is two models that learn each
  other's correction. Meanders writes its own training loop around its own
  rankers (L13).
* **Settings:** `fb.dual.rounds` (default 5, limits 2 to 20).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** after training on a log with known bias, the bias estimate is
  closer to the truth than a flat estimate.
* **Verified:** 2026-12-02.

### L18.4 Position-bias model comparison

* **Origin:** paper-inspired.
* **What it does:** Fits several simple models of how attention falls with
  position (a fixed decay, a cascade where earlier items absorb attention) and
  keeps the one that predicts held-out decisions best.
* **Sources:** Nick Craswell, Onno Zoeter, Michael Taylor and Bill Ramsey, *An
  experimental comparison of click position-bias models*, WSDM 2008, pages 87
  to 94, DOI 10.1145/1341531.1341545
  ([record](https://doi.org/10.1145/1341531.1341545)).
* **Clean-room note:** The published idea is comparing position-bias models on
  held-out data. Meanders runs its own versions on its own decision log.
* **Settings:** `fb.pbm.models` (default fixed decay and cascade, allowed
  values listed in M1.1).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** on data made by a cascade, the cascade model wins; the selection
  is reproducible with a fixed seed.
* **Verified:** 2026-12-02.

### L18.5 Dynamic Bayesian click model

* **Origin:** paper-inspired.
* **What it does:** Models a sequence in which the owner looks at a suggestion,
  judges it attractive, and then is satisfied or moves on. It separates "looked
  attractive" from "was right".
* **Sources:** Olivier Chapelle and Ya Zhang, *A dynamic Bayesian network click
  model for web search ranking*, WWW 2009, pages 1 to 10, DOI
  10.1145/1526709.1526711
  ([record](https://doi.org/10.1145/1526709.1526711)).
* **Clean-room note:** The published idea is a chain of examine, attract and
  satisfy states. Meanders defines its own states for suggestion lists and
  fits them with its own estimator.
* **Settings:** `fb.dbn.persistence` (default 0.9, limits 0.5 to 1.0).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** with all suggestions rejected, relevance stays low; a suggestion
  accepted after others were rejected gains more relevance than one accepted
  first.
* **Verified:** 2026-12-02.

### L18.6 User browsing model

* **Origin:** paper-inspired.
* **What it does:** Makes examination depend on the position and on the
  distance to the last item the owner acted on, which fits an owner who
  reviews a list in bursts.
* **Sources:** Georges E. Dupret and Benjamin Piwowarski, *A user browsing
  model to predict search engine click data from past observations*, SIGIR
  2008, pages 331 to 338, DOI 10.1145/1390334.1390392
  ([record](https://doi.org/10.1145/1390334.1390392)).
* **Clean-room note:** The published idea is examination that depends on
  distance from the previous action. Meanders defines its own parameters
  from the add-on's decision times.
* **Settings:** `fb.ubm.max_gap` (default 8, limits 2 to 20).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** a decision right after a rejection at the next position gets a
  higher examination estimate than a decision after a long gap.
* **Verified:** 2026-12-02.

### L18.7 Preference pairs from decisions

* **Origin:** paper-inspired.
* **What it does:** Reads decisions as relative preferences, not absolute
  judgments. An accepted suggestion beats the rejected suggestions shown
  above it. These pairs train L13.4 and check the estimates above.
* **Sources:** Thorsten Joachims, Laura Granka, Bing Pan, Helene Hembrooke and
  Geri Gay, *Accurately interpreting clickthrough data as implicit feedback*,
  SIGIR 2005, pages 154 to 161, DOI 10.1145/1076034.1076063
  ([record](https://doi.org/10.1145/1076034.1076063)).
* **Clean-room note:** The published idea is that decisions are reliable as
  relative preferences and noisy as absolute scores. Meanders defines its own
  pair rules for the add-on's accept, reject and edit actions.
* **Settings:** `fb.pairs.max_per_list` (default 6, limits 2 to 20).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** an accept at position 3 yields pairs against the rejected items
  at positions 1 and 2; items below the last acted position yield no pairs.
* **Verified:** 2026-12-02.

### L18.8 Policy-aware top-k correction

* **Origin:** paper-inspired.
* **What it does:** Corrects for the fact that suggestions beyond the cut-off
  were never shown. It uses the ranking policy that produced the list, so a
  suggestion that was always hidden isn't treated as rejected.
* **Sources:** Harrie Oosterhuis and Maarten de Rijke, *Policy-Aware Unbiased
  Learning to Rank for Top-k Rankings*, SIGIR 2020, pages 489 to 498, DOI
  10.1145/3397271.3401102
  ([record](https://doi.org/10.1145/3397271.3401102)).
* **Clean-room note:** The published idea is to account for the logging policy
  when only the top k are shown. Meanders writes its own correction that reads
  the recorded policy version (M5.6).
* **Settings:** `fb.topk.cutoff` (default the add-on's list length, limits 3
  to 20).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** a suggestion never shown gets no negative label; one shown and
  rejected does.
* **Verified:** 2026-12-02.

### L18.9 Bias estimation without interventions

* **Origin:** paper-inspired.
* **What it does:** Estimates position bias from the data as it stands,
  using the different positions the same suggestion held at different times,
  with no deliberate shuffling. It lets learning start before any
  exploration happens (L19).
* **Sources:** Aman Agarwal, Ivan Zaitsev, Xuanhui Wang, Cheng Li, Marc
  Najork and Thorsten Joachims, *Estimating Position Bias without Intrusive
  Interventions*, WSDM 2019, pages 474 to 482, DOI 10.1145/3289600.3291017
  ([record](https://doi.org/10.1145/3289600.3291017)).
* **Clean-room note:** The published idea is to learn bias from natural
  variation in position. Meanders builds its own estimator and checks for
  confounding with its own tests.
* **Settings:** `fb.nointerv.min_overlap` (default 0.3, limits 0.1 to 0.8).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** with no position overlap between suggestions, the method reports
  that the estimate can't be identified.
* **Verified:** 2026-12-02.

### L18.10 Decision-to-label rules

* **Origin:** proposed by an agent, approved in ADR-0029. Owner-designed parts: accept is positive,
  reject is negative, and owner decisions outrank agent labels (ADR-0003). The
  edit rule and the use of reject reason codes need owner approval before they
  count.
* **What it does:** Defines how decisions become labels. Accept is positive,
  reject is negative, and an edit is a positive for the edited anchor and
  a negative for the original. A decision not yet made is no label. Owner
  decisions outrank agent labels, and agent labels never train the model that
  they grade (ADR-0003).
* **Sources:** ADR-0003; the handoff brief (add-on flow).
* **Clean-room note:** Not applicable. This is a design rule, not a published method.
* **Settings:** `fb.label.edit_policy` (default `edit_is_positive_for_edit`,
  allowed values listed in M1.1).
* **Weight:** none (rule).
* **Tests:** an edit produces one positive and one negative; an undecided
  suggestion produces no label; an owner decision replaces a conflicting
  agent label.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l18.<number>` (for example
  `methods.l18.3`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the number of decisions used, the estimated examination
  probability by position, and the share of decisions marked "not enough
  data".

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights, floors,
   ceilings and share caps for L18.1 to L18.9? Recommendation: approve them as
   starting points for the autotuner.
2. **Edit and reject labels.** Should an edit count as a positive for the
   edited anchor and a negative for the original anchor, and should reject
   reason codes change the label (for example "wrong place" versus "bad
   anchor")? Recommendation: yes to both, because the owner kept the link
   with a better anchor and the reason says what was wrong.
3. **Cold start.** How long should the estimates use a flat prior before the
   data suffice? Recommendation: until M2.1's minimum sample is reached, with
   L19 exploring in the meantime.
