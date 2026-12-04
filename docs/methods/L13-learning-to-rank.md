# Family L13: learning to rank

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family combines the scores from retrieval (L1 to L4) and the fit,
safety and reranking families (L5 to L12) into one final order of link
candidates. This is step 3 of the brief's ranking pipeline. The business rules
of step 4 (diversity in L14, link limits and cooldowns in L10 and L11) act
on its output, and L15 supplies a cannibalization risk that L13 may read as a
feature. It learns from the owner's accept, reject and edit
decisions and from the labeled set (ADR-0003). Its main model is a boosted
tree ranker (ADR-0018 names XGBoost4J and a LightGBM challenger).

Nine methods are paper-inspired and one (L13.10) is an owner-designed guard on
the feature contract. Every researched method is implemented clean-room in
Java from the published idea only.

## Weight balance (ADR-0017)

Here the weights decide how much each runtime scoring method counts in the final
ensemble score, and they are separate from the model parameters that each
method learns. `L13.10` is a rule (`Weight: none (rule)`), and `L13.7` and
`L13.8` are **training loss objectives** (`Weight: none (training loss)`) used
during offline model fitting rather than runtime ensemble scorers (Gap 244 /
ADR-0097). The seven runtime scoring methods (`L13.1`–`L13.6`, `L13.9`) have
proposed starting weights that sum to 1.00, each with a floor above zero, a
ceiling and a share cap. No method can be set to zero or switched off by an
agent or meta-algorithm; only the owner can, for safety (M1.10). Starting
weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L13.1 | Metric-weighted boosted-tree ranking | Paper-inspired (Burges 2010) | 0.22 | 0.06 | 0.36 | 0.40 |
| L13.2 | Regularized scalable tree boosting | Paper-inspired (Chen & Guestrin 2016) | 0.18 | 0.05 | 0.30 | 0.34 |
| L13.3 | Histogram leaf-wise boosting challenger | Paper-inspired (Ke et al. 2017) | 0.16 | 0.04 | 0.26 | 0.30 |
| L13.4 | Pairwise preference ranking | Paper-inspired (Joachims 2002) | 0.12 | 0.03 | 0.22 | 0.26 |
| L13.5 | Listwise softmax ranking | Paper-inspired (Cao et al. 2007) | 0.12 | 0.03 | 0.22 | 0.26 |
| L13.6 | Listwise likelihood ranking | Paper-inspired (Xia et al. 2008) | 0.10 | 0.03 | 0.18 | 0.22 |
| L13.7 | Metric-bound loss framework | Paper-inspired (Wang et al. 2018) | none (training loss) | - | - | - |
| L13.8 | Softmax cross-entropy for binary labels | Paper-inspired (Bruch et al. 2019) | none (training loss) | - | - | - |
| L13.9 | Feature-transformed CPU surrogate / neural ranker | Paper-inspired (Qin et al. 2021) | 0.10 | 0.03 | 0.18 | 0.22 |
| L13.10 | Feature contract and leakage guard | Owner-designed (ADR-0003, ADR-0018) | none (rule) | - | - | - |

## Methods

### L13.1 Metric-weighted boosted-tree ranking

* **Origin:** paper-inspired.
* **What it does:** Trains boosted trees so that swapping two candidates
  matters more when it changes the ranking measure (nDCG@10) more. It is the
  default final ranker.
* **Sources:** Christopher J. C. Burges, *From RankNet to LambdaRank to
  LambdaMART: An Overview*, Microsoft Research technical report
  MSR-TR-2010-82, 2010
  ([report](https://www.microsoft.com/en-us/research/?p=159784)).
* **Clean-room note:** The published idea is gradient weights scaled by the
  change in the ranking measure. Meanders uses its own training loop settings
  inside XGBoost4J (ADR-0018) and its own labels and features.
* **Settings:** `ltr.trees` (default 400, limits 50 to 2,000),
  `ltr.depth` (default 6, limits 3 to 10), `ltr.learning_rate` (default 0.05,
  limits 0.01 to 0.3).
* **Weight:** start 0.22, floor 0.06, ceiling 0.36, share cap 0.40. The
  strongest proven choice for tabular features.
* **Tests:** on the golden set it beats the unweighted baseline on
  nDCG@10; training with a fixed seed gives the same model twice.
* **Verified:** 2026-12-02.

### L13.2 Regularized scalable tree boosting

* **Origin:** paper-inspired.
* **What it does:** Trains a second boosted ranker with strong
  regularization and handling of missing feature values, so a candidate with a
  missing signal is still ranked and not dropped.
* **Sources:** Tianqi Chen and Carlos Guestrin, *XGBoost: A Scalable Tree
  Boosting System*, KDD 2016, pages 785 to 794, DOI 10.1145/2939672.2939785
  ([arXiv](https://arxiv.org/abs/1603.02754)).
* **Clean-room note:** The published idea is regularized boosting with
  sparsity-aware splits. L13.1 and L13.2 differ in their objective (L13.1 uses the metric-weighted ranking objective, L13.2 a pairwise objective) and in regularization settings. Meanders uses the library under its licence
  (ADR-0021) and writes its own feature handling and settings.
* **Settings:** `ltr.lambda` (default 1.0, limits 0.1 to 10),
  `ltr.min_child_weight` (default 5, limits 1 to 50).
* **Weight:** start 0.18, floor 0.05, ceiling 0.30, share cap 0.34.
* **Tests:** a candidate with a missing feature gets a score, and the score
  changes when the feature is supplied.
* **Verified:** 2026-12-02.

### L13.3 Histogram leaf-wise boosting challenger

* **Origin:** paper-inspired.
* **What it does:** Trains a LightGBM-style ranker as the challenger to
  L13.1 and L13.2. It is faster to train, which helps the weekly tuning run.
* **Sources:** Guolin Ke and seven co-authors, *LightGBM: A Highly Efficient
  Gradient Boosting Decision Tree*, NeurIPS 2017
  ([proceedings](https://proceedings.neurips.cc/paper/2017/file/6449f44a102fde848669bdd9eb6b76fa-Paper.pdf)).
* **Clean-room note:** The published idea is histogram splits with
  gradient-based sampling. Meanders uses a Java binding (ADR-0018) and its own
  settings, and compares it to the champion in shadow mode (M4.6).
* **Settings:** `ltr.leaves` (default 31, limits 8 to 255),
  `ltr.bins` (default 255, limits 32 to 511).
* **Weight:** start 0.16, floor 0.04, ceiling 0.26, share cap 0.30. The
  LightGBM native code runs in an isolated process (ADR-0021), as does
  XGBoost4J.
* **Tests:** the challenger trains on the same data and its scores correlate
  with L13.1 above a set level. Training time is reported, not asserted.
* **Verified:** 2026-12-02.

### L13.4 Pairwise preference ranking

* **Origin:** paper-inspired.
* **What it does:** Turns decisions into preferences between two candidates
  (the accepted link beats the rejected link shown for the same sentence) and
  fits a linear ranker to them. It is a simple, explainable second opinion.
* **Sources:** Thorsten Joachims, *Optimizing Search Engines using
  Clickthrough Data*, KDD 2002, pages 133 to 142
  ([ACM](https://dl.acm.org/doi/10.1145/775047.775067)).
* **Clean-room note:** The published idea is learning a ranker from
  preference pairs. Meanders builds its pairs from add-on decisions, using
  its own pair rules and a Java linear solver.
* **Settings:** `ltr.pair.max_per_sentence` (default 6, limits 2 to 20),
  `ltr.pair.l2` (default 0.01, limits 0.0001 to 1).
* **Weight:** start 0.12, floor 0.03, ceiling 0.22, share cap 0.26.
* **Tests:** preferences in the training set are respected on held-out pairs
  above chance; pairs from one sentence never cross into the test set.
* **Verified:** 2026-12-02.

### L13.5 Listwise softmax ranking

* **Origin:** paper-inspired.
* **What it does:** Treats the candidate list for one sentence as a whole and
  trains scores so the probability mass lands on the accepted candidates.
* **Sources:** Zhe Cao, Tao Qin, Tie-Yan Liu, Ming-Feng Tsai and Hang Li,
  *Learning to rank: from pairwise approach to listwise approach*, ICML
  2007, pages 129 to 136, DOI 10.1145/1273496.1273513
  ([record](https://doi.org/10.1145/1273496.1273513)).
* **Clean-room note:** The published idea is a list-level probability model.
  In Release 1 on CPU (`ADR-0097` Gap 237), Meanders runs a clean-room Java
  linear/GBDT listwise softmax surrogate trained with `L13.7`/`L13.8` loss
  gradients; deep neural listwise training is deferred to `v2+` GPU workers
  (Part 8, Part 32).
* **Settings:** `ltr.list.size` (default 20, limits 6 to 50),
  `ltr.list.epochs` (default 30, limits 5 to 200).
* **Weight:** start 0.12, floor 0.03, ceiling 0.22, share cap 0.26.
* **Tests:** with one accepted candidate per list the loss falls over epochs
  on CPU without GPU dependencies; list order within the input doesn't change
  the output.
* **Verified:** 2026-12-04.

### L13.6 Listwise likelihood ranking

* **Origin:** paper-inspired.
* **What it does:** Trains scores so the observed best-first order of a list
  has the highest likelihood. It uses the full order when the owner ranked
  several suggestions, not only accept or reject.
* **Sources:** Fen Xia, Tie-Yan Liu, Jue Wang, Wensheng Zhang and Hang Li,
  *Listwise approach to learning to rank: theory and algorithm*, ICML 2008,
  pages 1192 to 1199, DOI 10.1145/1390156.1390306
  ([record](https://doi.org/10.1145/1390156.1390306)).
* **Clean-room note:** The published idea is likelihood of the true order
  under a sequential choice model. Meanders implements its own version for the
  decision orders it records.
* **Settings:** `ltr.mle.min_lists` (default 300, limits 100 to 5,000).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. It can
  only learn once enough ordered lists exist.
* **Tests:** below `min_lists`, the method reports "not enough data" and
  contributes a neutral score; above it, the learned order matches a fixed
  ground truth on synthetic lists.
* **Verified:** 2026-12-04.

### L13.7 Metric-bound loss framework

* **Origin:** paper-inspired.
* **What it does:** Provides a training loss objective that bounds the ranking
  measure directly (`ndcg@10`, `precision@6`) during offline fitting of the
  `L13.1`–`L13.6` and `L13.9` scorers. It is strictly a training objective and
  never emits a runtime ensemble score (Gap 244 / ADR-0097).
* **Sources:** Xuanhui Wang, Cheng Li, Nadav Golbandi, Michael Bendersky and
  Marc Najork, *The LambdaLoss Framework for Ranking Metric Optimization*,
  CIKM 2018, pages 1313 to 1322, DOI 10.1145/3269206.3271784
  ([record](https://doi.org/10.1145/3269206.3271784)).
* **Clean-room note:** The published idea is a probabilistic loss that bounds
  a ranking measure. Meanders writes its own loss in Java and checks it
  against the L13.1 gradients.
* **Settings:** `ltr.loss.measure` (default `ndcg@10`, allowed `ndcg@10`,
  `precision@6`).
* **Weight:** none (training loss).
* **Tests:** on a toy list the loss falls when an out-of-order pair is
  corrected, and by more for higher-value pairs.
* **Verified:** 2026-12-04.

### L13.8 Softmax cross-entropy for binary labels

* **Origin:** paper-inspired.
* **What it does:** Provides a softmax cross-entropy training loss objective
  for the common case where labels are binary accepted/rejected decisions. It
  is strictly a training objective and never emits a runtime ensemble score
  (Gap 244 / ADR-0097).
* **Sources:** Sebastian Bruch, Xuanhui Wang, Michael Bendersky and Marc
  Najork, *An Analysis of the Softmax Cross Entropy Loss for
  Learning-to-Rank with Binary Relevance*, ICTIR 2019, pages 75 to 78, DOI
  10.1145/3341981.3344221
  ([record](https://doi.org/10.1145/3341981.3344221)).
* **Clean-room note:** The published idea is a bound for binary labels.
  Meanders uses its own implementation and switches to graded labels when
  the owner adds them.
* **Settings:** `ltr.sce.temperature` (default 1.0, limits 0.2 to 5).
* **Weight:** none (training loss).
* **Tests:** with binary labels the loss matches a hand-computed value; with
  graded labels the method reports that it is not applicable.
* **Verified:** 2026-12-04.

### L13.9 Feature-transformed CPU surrogate / neural ranker

* **Origin:** paper-inspired.
* **What it does:** Applies list-normalized and log-scaled feature transforms
  before fitting a complementary ranker. In Release 1 on CPU (Gap 237 /
  ADR-0097, Part 8), `L13.9` runs a clean-room Java GBDT/linear surrogate over
  the transformed features with zero GPU requirements; deep neural training
  with ONNX Runtime (MIT license, pinned in Part 33 per ADR-0097 Gap 237,
  closing ADR-0021's check) is deferred to `v2+` GPU workers (Part 32).
* **Sources:** Zhen Qin and seven co-authors, *Are Neural Rankers still
  Outperformed by Gradient Boosted Decision Trees?*, ICLR 2021
  ([ICLR page](https://iclr.cc/virtual/2021/poster/2911)).
* **Clean-room note:** The published idea is input transforms and careful
  training for tabular rankers. Meanders designs its own transforms from its
  own features and runs the CPU GBDT/linear surrogate in Release 1.
* **Settings:** `ltr.nn.hidden` (default 128, limits 32 to 512; used in `v2+`
  GPU mode), `ltr.nn.layers` (default 3, limits 1 to 6; used in `v2+` GPU mode).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
* **Tests:** transformed features give a lower loss than raw features on the
  same data on CPU with zero GPU dependencies; extreme outlier feature values
  stay bounded without `Inf`/`NaN`.
* **Verified:** 2026-12-04.

### L13.10 Feature contract and leakage guard

* **Origin:** owner-designed (ADR-0003: labels never train the model they
  grade; ADR-0018 and part 21: the boosted-tree model and its TreeSHAP
  explanations).
* **What it does:** Checks every training run. The feature list must match
  the feature contract (the feature store's home is part 3, per part 21). No feature may use the outcome it predicts or data
  from after the decision date. Labels used to grade a model are excluded from its training, the
  labeler is a different model from the one graded, and owner decisions
  outrank agent labels (ADR-0003). A run that fails any check is not used.
* **Sources:** ADR-0003, ADR-0018, part 21 (TreeSHAP); M2.10 (label quality audit).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `ltr.contract.version` (set with the feature store contract, part 3),
  the rule that no feature may use data after the decision date has no setting.
* **Weight:** none (rule).
* **Tests:** a feature built from later data fails the run; a missing
  contract feature fails the run; a graded label in the training set fails the
  run; an owner decision overrides a conflicting agent label; a clean run
  passes.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l13.<number>` (for example
  `methods.l13.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the training time, the held-out nDCG@10 and Precision@6, and the
  share of runs rejected by L13.10.

## Notes on L13.7 and L13.8

These two methods are offline training loss objectives (`Weight: none (training
loss)`, Gap 244 / ADR-0097) rather than runtime ensemble scorers; the seven
runtime scorers (`L13.1`–`L13.6`, `L13.9`) carry weights summing to `1.00`.

In Release 1 on CPU (`ADR-0097` Gap 237), `L13.5` and `L13.9` run clean-room
Java GBDT/linear surrogates without GPU dependencies; neural training with
ONNX Runtime (MIT license, pinned in Part 33 per ADR-0097 Gap 237, closing
ADR-0021's check) is deferred to `v2+` GPU workers (Part 32).

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights, floors,
   ceilings and share caps for L13.1 to L13.9? Recommendation: approve them as
   starting points for the autotuner.
2. **Training data size.** How many decisions are needed before the neural
   methods (L13.5, L13.6, L13.9) train? Recommendation: the minimum set by
   M2.1, with trees only until then.
4. **Position bias.** Owner decisions on shown suggestions depend on the
   position shown. Recommendation: L18 owns the correction, and L13 trains on
   corrected labels once L18 exists.
