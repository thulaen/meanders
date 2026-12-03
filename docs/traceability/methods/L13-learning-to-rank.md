# Traceability: family L13, learning to rank

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L13](../../methods/L13-learning-to-rank.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L13-001 | L13.1 trains metric-weighted boosted trees (`ltr.trees`) so swapping high-impact candidates incurs proportionally larger gradient weight. | L13.1 Metric-weighted boosted-tree ranking | Beats unweighted baseline on golden set. | Training set has zero positive labels for a query group, expect group skipped without NaN (derived). | none yet |
| REQ-L13-002 | L13.2 trains a strongly L2-regularized (`ltr.lambda`) boosted ranker that handles missing features cleanly. | L13.2 Regularized scalable tree boosting | Candidate with a missing feature still receives a valid score. | All optional features missing on a candidate, expect deterministic default branch score (derived). | none yet |
| REQ-L13-003 | L13.3 trains a histogram leaf-wise boosted ranker (`ltr.leaves`) as a challenger on the same feature set. | L13.3 Histogram leaf-wise boosting challenger | Challenger trains on the same data and its scores correlate with the champion. | Dataset smaller than `ltr.leaves`, expect tree depth bounded cleanly (derived). | none yet |
| REQ-L13-004 | L13.4 converts owner decisions into pairwise preferences (up to `ltr.pair.max_per_sentence`) for pairwise ranking training. | L13.4 Pairwise preference ranking | Preferences in training set are respected on held-out pairs. | Sentence has only one labeled candidate, expect zero pairs generated without error (derived). | none yet |
| REQ-L13-005 | L13.5 trains a listwise softmax ranker over candidate lists of size `ltr.list.size`. | L13.5 Listwise softmax ranking | With one accepted candidate per list, loss decreases over epochs. | Candidate list shorter than `ltr.list.size`, expect padded/masked cleanly (derived). | none yet |
| REQ-L13-006 | L13.6 trains a listwise likelihood ranker once at least `ltr.mle.min_lists` labeled lists exist, returning "not enough data" below the minimum. | L13.6 Listwise likelihood ranking | Below `ltr.mle.min_lists`, method reports "not enough data" and skips training. | Exact `ltr.mle.min_lists` threshold reached, expect training permitted (derived). | none yet |
| REQ-L13-007 | L13.7 selects a training loss that bounds the ranking measure named by `ltr.loss.measure` so out-of-order pairs strictly increase loss. | L13.7 Metric-bound loss framework | On a toy list, loss falls when an out-of-order pair is swapped into order. | Already perfectly ordered list, expect minimum bounded loss (derived). | none yet |
| REQ-L13-008 | L13.8 computes temperature-scaled (`ltr.sce.temperature`) softmax cross-entropy loss for binary labels. | L13.8 Softmax cross-entropy for binary labels | With binary labels, loss matches hand-computed value. | All labels in a list are 0, expect zero-gradient safe handling without NaN (derived). | none yet |
| REQ-L13-009 | L13.9 trains a neural ranker (`ltr.nn.hidden`) with feature transforms to complement boosted trees. | L13.9 Neural ranker with feature transforms | Transformed features yield lower loss than raw features on benchmark fixture. | Extreme outlier feature value, expect transform bounds activation without Inf (derived). | none yet |
| REQ-L13-010 | L13.10 validates every training run against `ltr.contract.version` (feature store contract) and fails the run on missing required features or future-data leakage. | L13.10 Feature contract and leakage guard | Feature built from later data fails the run; missing required feature fails the run. | Contract version mismatch between training and serving, expect promotion blocked (derived). | none yet |
| REQ-L13-011 | Each L13 method is gated by an OpenFeature flag `methods.l13.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L13-012 | Each L13 method emits telemetry reporting the number of calls, the duration (p50 and p95), the training time, the held-out nDCG@10 and Precision@6, and the share of runs rejected by L13.10. | Feature flags and telemetry | Execute L13 training and verify the call count, duration quantiles, training time, held-out nDCG@10 and Precision@6, and the share of runs rejected by L13.10 are reported (derived). | High-cardinality feature values excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
