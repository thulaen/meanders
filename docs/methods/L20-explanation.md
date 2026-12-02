# Family L20: explanation

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family produces the "why this?" signals shown with each link
suggestion, so you can see why the system proposes a link and decide faster.
Part 21 already names TreeSHAP for the boosted-tree ranker. L20 turns the
scores from L1 to L19 into short, true reasons: which signals counted most,
which phrase or sentence matched, and what would have to change for the
suggestion to rank lower or higher. It does not change any score.

Nine methods are paper-inspired and one (L20.10) is a guard, approved in ADR-0029,
that keeps every explanation true and free of private data. Every researched
method is implemented clean-room in Java from the published idea only.

## Weight balance (ADR-0017)

Several methods apply to different model types (L20.3 to trees, L20.2 and L20.4 to
others). The weights are renormalized over the methods that apply to a
suggestion, so they still sum to 1.00 for that suggestion. Here the weights decide how much each method counts when the system picks and
orders the reasons it shows. L20.10 is a rule (`Weight: none (rule)`). The
nine scoring methods have proposed starting weights that sum to 1.00, each
with a floor above zero, a ceiling and a share cap. No method can be set to
zero or switched off by an agent or meta-algorithm; only the owner can, for
safety (M1.10). Starting weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L20.1 | Local surrogate explanation | Paper-inspired (Ribeiro et al. 2016) | 0.14 | 0.04 | 0.22 | 0.26 |
| L20.2 | Additive feature attribution | Paper-inspired (Lundberg & Lee 2017) | 0.12 | 0.04 | 0.20 | 0.24 |
| L20.3 | Exact tree attribution | Paper-inspired (Lundberg et al. 2020) | 0.14 | 0.04 | 0.22 | 0.26 |
| L20.4 | Path-integrated attribution | Paper-inspired (Sundararajan et al. 2017) | 0.08 | 0.03 | 0.16 | 0.20 |
| L20.5 | High-precision rule explanation | Paper-inspired (Ribeiro et al. 2018) | 0.10 | 0.03 | 0.18 | 0.22 |
| L20.6 | Counterfactual explanation | Paper-inspired (Wachter et al. 2018) | 0.12 | 0.04 | 0.20 | 0.24 |
| L20.7 | Phrase-level reasons | Paper-inspired (Zhang et al. 2014) | 0.10 | 0.03 | 0.18 | 0.22 |
| L20.8 | Explanation style by aim | Paper-inspired (Tintarev & Masthoff 2007) | 0.10 | 0.03 | 0.18 | 0.22 |
| L20.9 | Faithfulness measurement | Paper-inspired (Hooker et al. 2019) | 0.10 | 0.03 | 0.18 | 0.22 |
| L20.10 | Truthful and private explanations | Approved (ADR-0029; agent-proposed; privacy part follows ADR-0019) | none (rule) | — | — | — |

## Methods

### L20.1 Local surrogate explanation

* **Origin:** paper-inspired.
* **What it does:** Explains one suggestion by fitting a small, simple model
  to the ranker's scores for slightly changed copies of that suggestion, then
  reading off which signals that simple model relies on.
* **Sources:** Marco Tulio Ribeiro, Sameer Singh and Carlos Guestrin, "Why
  should I trust you? Explaining the predictions of any classifier",
  *Proceedings of KDD 2016*, pages 1135 to 1144
  ([DOI](https://doi.org/10.1145/2939672.2939778)).
* **Clean-room note:** The published idea is a locally faithful simple model
  around one prediction. Meanders uses its own perturbation rules (turning
  whole signal groups on and off) and its own simple model, written in Java.
* **Settings:** `explain.lime.samples` (default 200, limits 50 to 2,000),
  `explain.lime.top_reasons` (default 3, limits 1 to 8).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** on a model with one known driving signal, that signal ranks first;
  a fixed seed gives the same reasons twice.
* **Verified:** 2026-12-02.

### L20.2 Additive feature attribution

* **Origin:** paper-inspired.
* **What it does:** Splits the difference between a suggestion's score and the
  average score fairly among the signals, so the parts add up to the total.
  It is used for models that are not trees.
* **Sources:** Scott M. Lundberg and Su-In Lee, "A unified approach to
  interpreting model predictions", *Advances in Neural Information Processing
  Systems 30* (NIPS 2017), pages 4765 to 4774
  ([proceedings](https://papers.nips.cc/paper/7062-a)).
* **Clean-room note:** The published idea is Shapley-style fair shares of a
  prediction. Meanders uses its own sampling of signal subsets and its own
  background set (recent suggestions of the same source post).
* **Settings:** `explain.shap.samples` (default 128, limits 32 to 1,024).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** the shares sum to the score difference within a tolerance;
  two identical signals receive equal shares.
* **Verified:** 2026-12-02.

### L20.3 Exact tree attribution

* **Origin:** paper-inspired.
* **What it does:** Computes the exact fair shares for the boosted-tree
  ranker (L13.1 to L13.3) in a short time, using the tree structure. It is the
  main explanation for the default ranker, as part 21 states.
* **Sources:** Scott M. Lundberg, Gabriel Erion, Hugh Chen, Alex DeGrave,
  Jordan M. Prutkin, Bala Nair, Ronit Katz, Jonathan Himmelfarb, Nisha Bansal
  and Su-In Lee, "From local explanations to global understanding with
  explainable AI for trees", *Nature Machine Intelligence* 2(1), 2020, pages
  56 to 67 ([DOI](https://doi.org/10.1038/s42256-019-0138-9)).
* **Clean-room note:** The published idea is exact shares computed from tree
  paths in polynomial time. Meanders uses the attribution output of the
  XGBoost4J model (ADR-0018) and its own grouping of signals by family, and
  copies no code.
* **Settings:** `explain.tree.group_by_family` (default on, values on and
  off).
* **Weight:** start 0.14, floor 0.04, ceiling 0.22, share cap 0.26.
* **Tests:** the shares plus the base value equal the raw margin score within floating-point
  tolerance;
  grouping by family keeps the total.
* **Verified:** 2026-12-02.

### L20.4 Path-integrated attribution

* **Origin:** paper-inspired.
* **What it does:** Explains the neural scorers that take numeric signals as input (L13.5, L13.9) by
  accumulating the change in score as each input signal moves from a neutral
  value to its real value.
* **Sources:** Mukund Sundararajan, Ankur Taly and Qiqi Yan, "Axiomatic
  attribution for deep networks", *Proceedings of the 34th International
  Conference on Machine Learning*, PMLR 70, 2017, pages 3319 to 3328
  ([proceedings](https://proceedings.mlr.press/v70/sundararajan17a.html)).
* **Clean-room note:** The published idea is integrating the gradient along a
  path from a baseline. Meanders uses its own baseline (the median suggestion
  of the batch) and its own step count.
* **Settings:** `explain.ig.steps` (default 32, limits 8 to 256).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20.
* **Tests:** the attributions sum to the score difference within a tolerance;
  a signal with no effect gets zero.
* **Verified:** 2026-12-02.

### L20.5 High-precision rule explanation

* **Origin:** paper-inspired.
* **What it does:** Finds a short if-then rule that almost always holds for
  suggestions like this one, such as "same topic group and a strong anchor
  match", so the reason is easy to read and to check.
* **Sources:** Marco Tulio Ribeiro, Sameer Singh and Carlos Guestrin,
  "Anchors: high-precision model-agnostic explanations", *Proceedings of the
  AAAI Conference on Artificial Intelligence* 32(1), 2018, pages 1527 to 1535
  ([DOI](https://doi.org/10.1609/aaai.v32i1.11491)).
* **Clean-room note:** The published idea is a rule that keeps the model's
  answer fixed with high probability. Meanders searches only its own named
  signal conditions and uses its own precision target.
* **Settings:** `explain.rule.precision` (default 0.95, limits 0.8 to 0.99),
  `explain.rule.max_conditions` (default 3, limits 1 to 5).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** the returned rule has at most the limit of conditions and meets
  the precision target on a sample; with no such rule, none is shown.
* **Verified:** 2026-12-02.

### L20.6 Counterfactual explanation

* **Origin:** paper-inspired.
* **What it does:** Says what would have to change for the suggestion to drop
  out or move up, such as "it would rank lower if the anchor did not match the
  sentence". It helps you see how close a suggestion is to the cut.
* **Sources:** Sandra Wachter, Brent Mittelstadt and Chris Russell,
  "Counterfactual explanations without opening the black box: automated
  decisions and the GDPR", *Harvard Journal of Law & Technology* 31(2), 2018,
  pages 841 to 887
  ([preprint](https://arxiv.org/abs/1711.00399)).
* **Clean-room note:** The published idea is the smallest change that flips
  an outcome. Meanders limits changes to signals that a person can act on
  (for example the anchor text or the placement), and uses its own distance.
* **Settings:** `explain.cf.max_changes` (default 2, limits 1 to 4).
* **Weight:** start 0.12, floor 0.04, ceiling 0.20, share cap 0.24.
* **Tests:** applying the stated change moves the suggestion across the cut
  in a rerun of the ranker; a signal the owner cannot change is never used.
* **Verified:** 2026-12-02.

### L20.7 Phrase-level reasons

* **Origin:** paper-inspired.
* **What it does:** Names the shared concepts or phrases that connect the
  source sentence and the destination page, so the reason reads like "both
  discuss the same step".
* **Sources:** Yongfeng Zhang, Guokun Lai, Min Zhang, Yi Zhang, Yiqun Liu and
  Shaoping Ma, "Explicit factor models for explainable recommendation based on
  phrase-level sentiment analysis", *Proceedings of SIGIR 2014*, pages 83 to 92
  ([DOI](https://doi.org/10.1145/2600428.2609579)).
* **Clean-room note:** The published idea is to extract explicit aspect
  phrases and use them as reasons. Meanders takes its phrases from the keyphrases that the content
  families (C1 to C5) already extract, and drops the sentiment part.
* **Settings:** `explain.phrase.max` (default 3, limits 1 to 6).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** every shown phrase occurs in both the source sentence and the
  destination page; none is shown when none is shared.
* **Verified:** 2026-12-02.

### L20.8 Explanation style by aim

* **Origin:** paper-inspired.
* **What it does:** Chooses the form of the reason by what it is for:
  showing why the link was proposed, helping you decide quickly, or helping
  you trust the system. A short reason for routine links, a fuller one for
  unusual ones.
* **Sources:** Nava Tintarev and Judith Masthoff, "A survey of explanations in
  recommender systems", *2007 IEEE 23rd International Conference on Data
  Engineering Workshop*, pages 801 to 810
  ([DOI](https://doi.org/10.1109/ICDEW.2007.4401070)).
* **Clean-room note:** The published idea is that explanations have named
  aims (transparency, trust, efficiency and others). Meanders defines its own
  styles and picks one by its own rules.
* **Settings:** `explain.style.default` (default `short`, values `short`,
  `full`), `explain.style.full_when_explored` (default on),
  `explain.style.short_max_reasons` (default 3, limits 1 to 8).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** an explored suggestion (L19) always gets the full style when the
  setting is on; the short style has at most the limit of reasons.
* **Verified:** 2026-12-02.

### L20.9 Faithfulness measurement

* **Origin:** paper-inspired.
* **What it does:** Tests whether the signals an explanation calls important
  really matter, by removing them and checking that the score changes. Its
  output is a faithfulness score per method. L20.9 only measures and
  down-weights the order of reasons. Hiding a single reason is done by
  L20.10, never by L20.9.
* **Sources:** Sara Hooker, Dumitru Erhan, Pieter-Jan Kindermans and Been Kim,
  "A benchmark for interpretability methods in deep neural networks",
  *Advances in Neural Information Processing Systems 32* (NeurIPS 2019), pages
  9737 to 9748
  ([proceedings](https://papers.nips.cc/paper/2019/hash/fe4b8556000d0f0cae99daa5c5c5a410-Abstract.html)).
* **Clean-room note:** The published idea is to remove the signals judged
  important and measure the loss. Meanders removes signals at inference time
  only (no retraining) on the held-out labeled set of M3.2, which is a cheaper test, and re-runs weekly with M3. Until the labeled set reaches its minimum size (M2.1) the score is "not measured".
* **Settings:** `explain.faith.removed_share` (default 0.2, limits 0.05 to
  0.5).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. This is a
  soft score that scales how much each explanation method counts.
* **Tests:** a method that marks random signals as important scores near
  zero; a method that marks the true driver scores high.
* **Verified:** 2026-12-02.

### L20.10 Truthful and private explanations

* **Origin:** proposed by an agent, approved in ADR-0029. The ban on private details follows ADR-0019.
  The faithfulness limit, the fallback text and the unverified mark are agent
  proposals that need owner approval before they count.
* **What it does:** A shown reason must come from the signals that really
  produced the score, judged by the faithfulness score of the method that made
  that reason (L20.9, one score per method). A reason from a method below the
  limit is suppressed for that suggestion only; the method itself keeps
  running and keeps its weight (ADR-0017). Until the first faithfulness run
  exists, reasons are shown with an "unverified" mark and are not suppressed. Reasons never show private details such as the owner's
  site names, other users' data, secret settings or model internals. If no
  method gives a reason that passes this check, the suggestion is shown with
  the text "no clear reason available" and not with an invented reason.
* **Sources:** ADR-0017, ADR-0019; L20.9.
* **Clean-room note:** Not applicable. This is a design rule, not a published method.
* **Settings:** `explain.guard.min_faithfulness` (default 0.5, limits 0.2 to
  0.9), `explain.guard.unverified_until_first_run` (default on, values on and
  off), `explain.guard.blocklist_source` (default "encrypted settings",
  ADR-0019).
* **Weight:** none (rule).
* **Tests:** a reason with a faithfulness score below the limit is not shown;
  a reason containing a name from the blocklist (the encrypted settings of
  ADR-0019, not stored in the repository) is blocked; before the first
  faithfulness run reasons show with the "unverified" mark; the fallback
  text appears when all reasons fail.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l20.<number>` (for example
  `methods.l20.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the faithfulness score, and the number of reasons blocked by
  L20.10.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights, floors,
   ceilings and share caps for L20.1 to L20.9? Recommendation: approve them as
   starting points for the autotuner.
2. **Approval of L20.10.** Approved in ADR-0029, because it only stops untrue or private
   reasons.
3. **Number of reasons.** Is three reasons per suggestion right for the
   short style? Recommendation: yes, and let the owner change it.
4. **Fallback text.** Is "no clear reason available" better than hiding the
   reason area? Recommendation: show it, because an honest gap builds more
   trust than a missing field.
