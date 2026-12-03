# Family L12: relevance reranking

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family rescores the best link candidates that retrieval (L1 to L4) found,
using models that read the source sentence and the destination page together
or compare them token by token. It runs on a short list, so it can afford
slower and more exact models than retrieval can. Its scores feed the final
ranking in L13. Late-interaction rescoring of top candidates belongs here.

Nine methods are paper-inspired and one (L12.10) is an owner-designed guard
that keeps reranking inside its time budget. Every researched method is
implemented clean-room in Java from the published idea only. Models run
through ONNX Runtime or a llama.cpp model server on the CPU first (ADR-0023
keeps the model servers in their own containers).

## Weight balance (ADR-0017)

L12.10 is a rule (`Weight: none (rule)`). The nine scoring methods have
proposed starting weights that sum to 1.00. Each has a floor above zero, a
ceiling and a share cap. No method can be set to zero or switched off by an
agent or meta-algorithm; only the owner can, for safety (M1.10). Starting
weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| L12.1 | Pairwise cross-encoder relevance | Paper-inspired (Nogueira & Cho 2019) | 0.16 | 0.05 | 0.27 | 0.32 |
| L12.2 | Generative relevance label scoring | Paper-inspired (Nogueira et al. 2020) | 0.14 | 0.04 | 0.24 | 0.28 |
| L12.3 | Late-interaction token matching | Paper-inspired (Khattab & Zaharia 2020) | 0.14 | 0.04 | 0.24 | 0.28 |
| L12.4 | Compressed late-interaction scoring | Paper-inspired (Santhanam et al. 2022) | 0.09 | 0.03 | 0.16 | 0.20 |
| L12.5 | Pairwise preference rescoring | Paper-inspired (Pradeep et al. 2021) | 0.10 | 0.03 | 0.18 | 0.22 |
| L12.6 | Poly-encoder context scoring | Paper-inspired (Humeau et al. 2020) | 0.09 | 0.03 | 0.16 | 0.20 |
| L12.7 | Kernel soft-match scoring | Paper-inspired (Xiong et al. 2017) | 0.09 | 0.03 | 0.16 | 0.20 |
| L12.8 | Query-term histogram matching | Paper-inspired (Guo et al. 2016) | 0.09 | 0.03 | 0.16 | 0.20 |
| L12.9 | Listwise language-model reranking | Paper-inspired (Sun et al. 2023) | 0.10 | 0.03 | 0.18 | 0.22 |
| L12.10 | Rerank budget and fallback guard | Owner-designed (brief: resource scheduler) | none (rule) | — | — | — |

## Methods

### L12.1 Pairwise cross-encoder relevance

* **Origin:** paper-inspired.
* **What it does:** Reads the source sentence and the destination's best
  passage as one input and returns a probability that the destination is the
  right page to link to. The model is fine-tuned on Meanders' labeled
  accept and reject decisions.
* **Sources:** Rodrigo Nogueira and Kyunghyun Cho, *Passage Re-ranking with
  BERT*, arXiv 1901.04085, 2019
  ([arXiv](https://arxiv.org/abs/1901.04085)).
* **Clean-room note:** The published idea is a cross-encoder that scores a
  query-passage pair as relevant or not. Meanders chooses its own input
  layout, labels and training set, and exports to ONNX. It copies no code.
* **Settings:** `rerank.ce.max_tokens` (default 384, limits 128 to 512),
  `rerank.ce.top_k` (default 40, limits 10 to 100).
* **Weight:** start 0.16, floor 0.05, ceiling 0.27, share cap 0.32. The most
  direct signal of sentence-to-page fit.
* **Tests:** a correct pair outscores a same-topic wrong pair on the golden
  set; an over-long input is cut at a sentence boundary and the cut is logged.
* **Verified:** 2026-12-02.

### L12.2 Generative relevance label scoring

* **Origin:** paper-inspired.
* **What it does:** Asks a small sequence-to-sequence model whether the pair is
  relevant and uses the probability of the "yes" answer as the score.
* **Sources:** Rodrigo Nogueira, Zhiying Jiang, Ronak Pradeep and Jimmy Lin,
  *Document Ranking with a Pretrained Sequence-to-Sequence Model*, Findings
  of EMNLP 2020, pages 708 to 718, DOI 10.18653/v1/2020.findings-emnlp.63
  ([ACL Anthology](https://aclanthology.org/2020.findings-emnlp.63)).
* **Clean-room note:** The published idea is to read relevance from the
  probability of target label words. Meanders writes its own prompt text and
  scoring code and trains on its own labels.
* **Settings:** `rerank.s2s.max_tokens` (default 512, limits 128 to 1,024),
  `rerank.s2s.batch` (default 8, limits 1 to 32).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Works
  well with few labels, which suits the early phase.
* **Tests:** the label probability is in [0, 1] and orders a known good pair
  above a known bad pair; batch size doesn't change a score.
* **Verified:** 2026-12-02.

### L12.3 Late-interaction token matching

* **Origin:** paper-inspired.
* **What it does:** Encodes the source sentence and the destination text
  separately, keeps one vector per token, and scores each sentence token by
  its best match in the destination. Destination token vectors are computed
  ahead of time and stored.
* **Sources:** Omar Khattab and Matei Zaharia, *ColBERT: Efficient and
  Effective Passage Search via Contextualized Late Interaction over BERT*,
  SIGIR 2020, pages 39 to 48, DOI 10.1145/3397271.3401075
  ([arXiv](https://arxiv.org/abs/2004.12832)).
* **Clean-room note:** The published idea is per-token vectors and a
  best-match sum. Meanders builds its own encoder export, storage in
  OpenSearch (ADR-0009) and scoring loop.
* **Settings:** `rerank.li.dim` (default 128, limits 64 to 256),
  `rerank.li.top_k` (default 60, limits 20 to 200).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Cheaper
  than a cross-encoder because destination vectors are precomputed.
* **Tests:** the score equals the hand-computed best-match sum on a toy
  example; a changed destination text invalidates its stored vectors.
* **Verified:** 2026-12-02.

### L12.4 Compressed late-interaction scoring

* **Origin:** paper-inspired.
* **What it does:** Stores the token vectors in a compressed form, so the
  precomputed destination side fits the disk and memory budget, and scores
  with the compressed vectors.
* **Sources:** Keshav Santhanam, Omar Khattab, Jon Saad-Falcon, Christopher
  Potts and Matei Zaharia, *ColBERTv2: Effective and Efficient Retrieval via
  Lightweight Late Interaction*, NAACL 2022, pages 3715 to 3734, DOI
  10.18653/v1/2022.naacl-main.272
  ([ACL Anthology](https://aclanthology.org/2022.naacl-main.272)).
* **Clean-room note:** The published idea is compressing token vectors
  against a set of centroids. Meanders chooses its own quantization and
  checks the score loss against uncompressed scores (L12.3).
* **Settings:** `rerank.lic.bits` (default 2, limits 1 to 8),
  `rerank.lic.max_score_loss` (default 0.02, limits 0.005 to 0.1).
* **Weight:** start 0.09, floor 0.03, ceiling 0.16, share cap 0.20. Mostly a
  storage saver, so it adds less new signal.
* **Tests:** the compressed score stays within `max_score_loss` of the
  uncompressed score on the golden set; the store shrinks by the expected
  factor.
* **Verified:** 2026-12-02.

### L12.5 Pairwise preference rescoring

* **Origin:** paper-inspired.
* **What it does:** Takes the top few candidates and compares them two at a
  time. It asks which of two destinations fits the sentence better, and
  combines the wins into a score.
* **Sources:** Ronak Pradeep, Rodrigo Nogueira and Jimmy Lin, *The
  Expando-Mono-Duo Design Pattern for Text Ranking with Pretrained
  Sequence-to-Sequence Models*, arXiv 2101.05667, 2021
  ([arXiv](https://arxiv.org/abs/2101.05667)).
* **Clean-room note:** The published idea is a pairwise stage after a
  pointwise stage. Meanders writes its own pair sampler and win-count
  aggregation, and limits the pairs it compares.
* **Settings:** `rerank.pair.top_k` (default 12, limits 4 to 20),
  `rerank.pair.max_pairs` (default 66, limits 6 to 190).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Strong
  between near-equal candidates, costly, so it runs on a short list.
* **Tests:** with a consistent judge, wins give the same order as the true
  ranking; the pair count never passes `max_pairs`.
* **Verified:** 2026-12-02.

### L12.6 Poly-encoder context scoring

* **Origin:** paper-inspired.
* **What it does:** Represents the source context as a small set of learned
  vectors and lets the destination vector attend to them, giving more detail
  than a single vector at lower cost than a full cross-encoder.
* **Sources:** Samuel Humeau, Kurt Shuster, Marie-Anne Lachaux and Jason
  Weston, *Poly-encoders: Architectures and Pre-training Strategies for Fast
  and Accurate Multi-sentence Scoring*, ICLR 2020
  ([arXiv](https://arxiv.org/abs/1905.01969)).
* **Clean-room note:** The published idea is several context codes combined by
  attention with a candidate vector. Meanders designs its own code count and
  training and exports the model to ONNX.
* **Settings:** `rerank.poly.codes` (default 16, limits 4 to 64).
* **Weight:** start 0.09, floor 0.03, ceiling 0.16, share cap 0.20.
* **Tests:** with one code the score matches a plain bi-encoder score; more
  codes never change the order of an obvious best pair.
* **Verified:** 2026-12-02.

### L12.7 Kernel soft-match scoring

* **Origin:** paper-inspired.
* **What it does:** Builds a word-to-word similarity grid between the sentence
  and the destination, groups the similarities into soft bins, and turns the
  bin counts into a score. It captures near-synonyms that exact matching
  misses.
* **Sources:** Chenyan Xiong, Zhuyun Dai, Jamie Callan, Zhiyuan Liu and
  Russell Power, *End-to-End Neural Ad-hoc Ranking with Kernel Pooling*,
  SIGIR 2017, pages 55 to 64, DOI 10.1145/3077136.3080809
  ([arXiv](https://arxiv.org/abs/1706.06613)).
* **Clean-room note:** The published idea is kernel pooling over a similarity
  matrix. Meanders picks its own kernels and embeddings and trains on its own
  labels.
* **Settings:** `rerank.knrm.kernels` (default 11, limits 5 to 21).
* **Weight:** start 0.09, floor 0.03, ceiling 0.16, share cap 0.20. Small and
  fast, a useful cheap check on the big models.
* **Tests:** identical texts score highest; replacing words with unrelated
  words lowers the score monotonically.
* **Verified:** 2026-12-02.

### L12.8 Query-term histogram matching

* **Origin:** paper-inspired.
* **What it does:** For each key term in the sentence, builds a histogram of
  how closely the destination's words match it, weights each term by its
  importance, and combines the terms into a score.
* **Sources:** Jiafeng Guo, Yixing Fan, Qingyao Ai and W. Bruce Croft, *A Deep
  Relevance Matching Model for Ad-hoc Retrieval*, CIKM 2016, DOI
  10.1145/2983323.2983769 ([arXiv](https://arxiv.org/abs/1711.08611)).
* **Clean-room note:** The published idea is per-term matching histograms with
  a term gate. Meanders defines its own bins and gate inputs (term rarity from
  C10) and trains its own model.
* **Settings:** `rerank.drmm.bins` (default 30, limits 10 to 60).
* **Weight:** start 0.09, floor 0.03, ceiling 0.16, share cap 0.20.
* **Tests:** a destination with every key term scores above one missing the
  rarest term; the gate weights sum to one.
* **Verified:** 2026-12-02.

### L12.9 Listwise language-model reranking

* **Origin:** paper-inspired.
* **What it does:** Shows a language model a short list of candidate
  destinations with the sentence and asks for a ranked order. It slides a
  window over longer lists so the model never sees more than it can handle.
* **Sources:** Weiwei Sun and co-authors, *Is ChatGPT Good at Search?
  Investigating Large Language Models as Re-Ranking Agents*, EMNLP 2023, pages
  14918 to 14937, DOI 10.18653/v1/2023.emnlp-main.923
  ([ACL Anthology](https://aclanthology.org/2023.emnlp-main.923)).
* **Clean-room note:** The published idea is listwise ranking with a sliding
  window. Meanders uses only the local reasoning model of ADR-0061 (never a hosted
  model, so no text leaves the machine) and its own prompt and parser.
* **Settings:** `rerank.list.window` (default 8, limits 4 to 20),
  `rerank.list.stride` (default 4, limits 2 to 10).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Runs in
  the heavy window only (ADR-0078).
* **Tests:** an unparseable model answer leaves the input order and logs a
  parse failure; every candidate appears exactly once in the output.
* **Verified:** 2026-12-02.

### L12.10 Rerank budget and fallback guard

* **Origin:** owner-designed (brief: resource scheduler, ADR-0034 cap).
* **What it does:** Gives every rerank run a time and memory budget. When a
  model is missing, too slow or over budget, it skips that model and uses
  the others, and it writes down which models ran. It never drops a
  candidate because a model was skipped.
* **Sources:** the handoff brief (resource scheduler);
  M1.8 (resource guard).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `rerank.budget_ms` (default 4,000 per source sentence, limits
  500 to 60,000), `rerank.overnight_budget_ms` (default 60,000, limits 5,000
  to 600,000).
* **Weight:** none (rule).
* **Tests:** a slow model is skipped after the budget and the run still
  returns scores from the others; the skipped model is named in the record.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.l12.<number>` (for example
  `methods.l12.3`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no agent
  or meta-algorithm can switch the method off (ADR-0017; only the owner may
  disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), the model memory in use, the share of runs skipped by L12.10, and
  the rank change it caused compared with the retrieval order.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights, floors,
   ceilings and share caps for L12.1 to L12.9? Recommendation: approve them as
   starting points for the autotuner.
2. **Model choice.** Which base models do the cross-encoder and generative
   models start from? Recommendation: decide in part 6 with the licence check
   in ADR-0021.
3. **Listwise model.** Is a local 4B model acceptable for L12.9 overnight?
   Recommendation: yes, because the brief already plans an overnight 4B
   reranker. Superseded by ADR-0078: the 4B reranker was removed (ADR-0076),
   and L12.9 runs on the local reasoning model of ADR-0061 in the heavy window.
