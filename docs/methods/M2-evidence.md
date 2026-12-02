# Family M2: evidence

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

M2 decides whether the data is good enough to act on. It can block actions
from M3 (search) and M4 (allocation) when the evidence is too weak, and it
supplies the lift estimates that C18 measures feed into. M1 can veto or
reverse M2's decisions. M5 only times them.

Meta-algorithms control settings and actions. They are not scored link
methods, so they have no weights and no ADR-0017 weight table. Nine methods
(M2.1 to M2.9) are paper-inspired or follow a standard statistical text, and
are implemented clean-room in Java (Hipparchus, ADR-0018) from the published
idea only. M2.10 is a rule based on ADR-0003, approved in ADR-0029.

## What M2 may not do

* M2 never blocks placement or tuning for an update window. M1.4 only flags
  the data (ADR-0020). M2 reads the flags and leaves flagged data out.
* M2 never waits for an answer from the owner. When evidence conflicts, M5.9
  keeps the current champion and settings and records the conflict.
* M2 works with C18 for measurement. C18 defines how an outcome is measured
  and M2 decides whether the result is strong enough to use.

## Methods

### M2.1 Minimum sample size

* **Origin:** paper-inspired (standard text).
* **What it does:** Requires enough data before any change, using a power
  calculation for the size of effect that matters (M2.3).
* **Sources:** Jacob Cohen, *Statistical Power Analysis for the Behavioral
  Sciences*, 2nd edition, Lawrence Erlbaum Associates, 1988.
* **Clean-room note:** The published idea is to choose a sample size from the
  wanted power, the effect size and the error rate. Meanders computes it with
  its own routine and its own defaults.
* **Settings:** `evidence.sample.power` (default 0.8, limits 0.7 to 0.99),
  `evidence.sample.min_pages` (default 30, limits 10 to 1,000).
* **Weight:** none (rule).
* **Tests:** a set below the computed size returns "not enough data"; the
  size grows when the effect to detect shrinks.
* **Verified:** 2026-12-02.

### M2.2 Significance testing

* **Origin:** paper-inspired.
* **What it does:** Requires statistical significance before promotion, using
  tests that suit ranking data (paired bootstrap and permutation tests).
* **Sources:** Mark D. Smucker, James Allan and Ben Carterette, "A comparison
  of statistical significance tests for information retrieval evaluation",
  *Proceedings of CIKM 2007*, pages 623 to 632
  ([DOI](https://doi.org/10.1145/1321440.1321528)).
* **Clean-room note:** The published idea is to prefer randomization and
  bootstrap tests over the t-test for retrieval measures. Meanders uses its own
  resample count and its own handling of ties.
* **Settings:** `evidence.sig.alpha` (default 0.05, limits 0.001 to 0.1),
  `evidence.sig.resamples` (default 10,000, limits 1,000 to 100,000).
* **Weight:** none (rule).
* **Tests:** identical systems give a p-value near 1; a large known gain gives
  a p-value below alpha; a fixed seed repeats the result.
* **Verified:** 2026-12-02.

### M2.3 Effect size floor

* **Origin:** paper-inspired (standard text).
* **What it does:** Ignores differences too small to matter, even when they
  are significant with a large sample.
* **Sources:** Jacob Cohen, *Statistical Power Analysis for the Behavioral
  Sciences*, 2nd edition, Lawrence Erlbaum Associates, 1988.
* **Clean-room note:** The published idea is to report an effect size next to
  a p-value. Meanders sets its own floor in units of nDCG@10 and click rate.
* **Settings:** `evidence.effect.min_ndcg_gain` (default 0.005, limits 0.001 to
  0.05), `evidence.effect.min_click_gain` (default 0.02 relative, limits 0.005
  to 0.2).
* **Weight:** none (rule).
* **Tests:** a significant gain below the floor is reported as "too small to
  act on"; a gain above both passes.
* **Verified:** 2026-12-02.

### M2.4 Difference in differences

* **Origin:** paper-inspired.
* **What it does:** Estimates the lift of a change against matched control
  pages, after the measurement window (4 to 8 weeks by default, ADR-0020 and
  the brief).
* **Sources:** David Card and Alan B. Krueger, "Minimum wages and employment:
  a case study of the fast-food industry in New Jersey and Pennsylvania",
  *American Economic Review* 84(4), 1994, pages 772 to 793
  ([record](https://econpapers.repec.org/RePEc:aea:aecrev:v:84:y:1994:i:4:p:772-93)).
  C18.9 cites the staggered-rollout version of the idea.
* **Clean-room note:** The published idea compares the before-and-after change
  of a treated group with that of a control group. Meanders matches pages with
  its own rules (topic, traffic, age) and uses the M1.5 spike filter.
* **Settings:** `evidence.did.window_weeks` (default 6, limits 4 to 8; it follows `c18.window_weeks` and may not differ from it),
  `evidence.did.min_controls` (default 10 per treated page group, limits 3 to
  100).
* **Weight:** none (rule).
* **Tests:** a synthetic change with a known lift is recovered within a
  tolerance; with no change the estimate is near zero; fewer controls than the
  limit returns "not enough data".
* **Verified:** 2026-12-02.

### M2.5 Bayesian time-series lift

* **Origin:** paper-inspired.
* **What it does:** Estimates lift against a modeled counterfactual built from
  related series, after the same window. It is the check for M2.4.
* **Sources:** Kay H. Brodersen, Fabian Gallusser, Jim Koehler, Nicolas
  Remy and Steven L. Scott, "Inferring causal impact using Bayesian structural
  time-series models", *The Annals of Applied Statistics* 9(1), 2015, pages
  247 to 274. C18.5 holds the full record.
* **Clean-room note:** The published idea is a forecast of what would have
  happened without the change. Meanders uses its own model in Java and its own
  control series.
* **Settings:** `evidence.bsts.draws` (default 2,000, limits 500 to 20,000).
* **Weight:** none (rule).
* **Tests:** a known injected lift is recovered with the true value inside the
  credible interval; a flat series gives an interval around zero.
* **Verified:** 2026-12-02.

### M2.6 Seasonality adjustment

* **Origin:** paper-inspired.
* **What it does:** Removes seasonal and weekday effects from traffic before
  any lift estimate.
* **Sources:** Robert B. Cleveland, William S. Cleveland, Jean E. McRae and
  Irma Terpenning, "STL: a seasonal-trend decomposition procedure based on
  loess", *Journal of Official Statistics* 6(1), 1990, pages 3 to 73.
* **Clean-room note:** The published idea is to split a series into trend,
  seasonal and remainder parts with local regression. Meanders uses its own
  smoothing settings and its own weekly and yearly periods.
* **Settings:** `evidence.season.periods` (default "7,365", values: a list of
  day counts), `evidence.season.min_cycles` (default 2, limits 2 to 5).
* **Weight:** none (rule).
* **Tests:** a series with a weekly cycle and no trend leaves a flat
  remainder; a series shorter than the minimum cycles is left unadjusted and
  marked.
* **Verified:** 2026-12-02.

### M2.7 Confound detection

* **Origin:** paper-inspired.
* **What it does:** Flags news spikes, holidays and other outside events that
  could explain a change, using known event dates and unusual residuals.
  Flagged periods are left out of the lift estimate.
* **Sources:** Sean J. Taylor and Benjamin Letham, "Forecasting at scale",
  *The American Statistician* 72(1), 2018, pages 37 to 45
  ([DOI](https://doi.org/10.1080/00031305.2017.1380080)).
* **Clean-room note:** The published idea is to model holiday and event
  effects as separate terms. Meanders uses the M1.4 update windows and its own
  event list, and it takes no code from the paper's software.
* **Settings:** `evidence.confound.residual_multiple` (default 4 times the
  median absolute deviation, limits 3 to 10).
* **Weight:** none (rule).
* **Tests:** a day with an injected spike is flagged; an ordinary day is not;
  a listed holiday is flagged.
* **Verified:** 2026-12-02.

### M2.8 Multiple-testing control

* **Origin:** paper-inspired.
* **What it does:** Controls false positives when many experiments run at
  once, by limiting the expected share of false discoveries.
* **Sources:** Yoav Benjamini and Yosef Hochberg, "Controlling the false
  discovery rate: a practical and powerful approach to multiple testing",
  *Journal of the Royal Statistical Society: Series B* 57(1), 1995, pages 289
  to 300 ([DOI](https://doi.org/10.1111/j.2517-6161.1995.tb02031.x)).
* **Clean-room note:** The published idea is a step-up rule on sorted
  p-values. Meanders writes its own routine and its own handling of ties.
* **Settings:** `evidence.fdr.level` (default 0.1, limits 0.01 to 0.2).
* **Weight:** none (rule).
* **Tests:** with all null results few are kept; a clear signal among nulls
  is kept; the output is the same for any order of input.
* **Verified:** 2026-12-02.

### M2.9 Drift detection

* **Origin:** paper-inspired.
* **What it does:** Detects shifts in the input data and in model behavior,
  so M3 and M4 know when old results no longer apply. A detected drift is
  announced and may start a retraining job (L18, L13).
* **Sources:** João Gama, Indrė Žliobaitė, Albert Bifet, Mykola Pechenizkiy and
  Abdelhamid Bouchachia, "A survey on concept drift adaptation", *ACM
  Computing Surveys* 46(4), 2014, article 44
  ([DOI](https://doi.org/10.1145/2523813)).
* **Clean-room note:** The published idea is to compare recent data with a
  reference window. Meanders uses its own window sizes, its own distance and
  its own alert rule.
* **Settings:** `evidence.drift.reference_days` (default 60, limits 14 to 365),
  `evidence.drift.recent_days` (default 14, limits 3 to 60),
  `evidence.drift.threshold` (default 0.2, limits 0.05 to 0.6).
* **Weight:** none (rule).
* **Tests:** two samples from one source give no alert; a shifted sample
  gives an alert; windows with too little data return "not enough data".
* **Verified:** 2026-12-02.

### M2.10 Label quality audit

* **Origin:** proposed by an agent, approved in ADR-0029. The rule that owner decisions outrank agent
  labels is the owner's (ADR-0003). The other safeguards in ADR-0003 and the
  settings below were proposed by an agent and approved in ADR-0029.
* **What it does:** Applies the ADR-0003 safeguards to labels made by an
  agent: the labeler is a different model from the one it grades, agent labels
  never train the model they grade, owner decisions outrank agent labels, and
  a sample goes to the owner for review.
* **Sources:** ADR-0003; L18.10.
* **Clean-room note:** Not applicable. This is a design rule, not a published method.
* **Settings:** `evidence.labels.owner_sample` (default 0.05 of agent labels,
  limits 0.01 to 0.5), `evidence.labels.min_agreement` (default 0.8, limits
  0.5 to 0.99).
* **Weight:** none (rule).
* **Tests:** a label from the same model that is graded is rejected; an owner
  label replaces a conflicting agent label; agreement below the limit blocks
  use of the agent labels and raises an alert.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m2.<number>` (for example
  `methods.m2.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed.
* **Telemetry:** each method reports the number of checks, the duration (p50
  and p95), the number of "not enough data" results, and the number of
  actions it blocked.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Significance level.** Is 0.05 the right level for promotion decisions?
   Recommendation: start there with the false-discovery control at 0.1
   (M2.8), and let the owner change both.
2. **Measurement window.** Is six weeks the right default inside the 4 to 8
   week range from the brief? Recommendation: yes, and let the C18 window setting (C18.10) change it within the range.
3. **Owner sample of agent labels.** Is 5 percent right? Recommendation: start
   there, because the owner already reviews every link.
