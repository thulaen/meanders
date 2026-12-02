# Family C7: near-duplicate and similarity

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family measures exact, lexical near-duplicate, partial-overlap, and
semantic similarity across 60,000+ forum threads and submitted drafts.
Per Appendix A's boundary rule, C7 measures similarity between texts; family
C6 decides whether two pages compete, using C7's measurements together with
Search Console query data.

All ten methods in this family are researched from primary patent and paper
sources (Appendix A step 2). Every method is implemented clean-room from the
published idea only. No claims, formulas, code, or wording are copied, and
this catalog never states that any search engine uses any patent. Patent
status is what Google Patents showed on 2026-12-02 and is not a legal
opinion.

## Weight balance (ADR-0017)

C7.1 is an exact-match rule (`Weight: none (rule)`). The nine scoring methods
(C7.2 to C7.10) each have a proposed starting weight, floor, ceiling, and
share cap. Starting weights sum to 1.00 across the nine scoring methods; no
method can be set to zero or switched off by an agent or meta-algorithm
(only the owner may disable a method for safety via M1.10). Starting weights
are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C7.1 | Exact normalized content hash | Paper-inspired (standard) | none (rule) | — | — | — |
| C7.2 | Token-shingle MinHash resemblance | Patent-inspired (`US6119124A`) | 0.14 | 0.04 | 0.25 | 0.28 |
| C7.3 | Shingle containment ratio | Patent-inspired (`US6119124A`) | 0.12 | 0.04 | 0.22 | 0.25 |
| C7.4 | Boilerplate-filtered shingle sketch | Patent-inspired (`US6119124A`) | 0.08 | 0.03 | 0.16 | 0.20 |
| C7.5 | Weighted-feature SimHash fingerprint | Patent-inspired (`US7158961B1`) | 0.14 | 0.04 | 0.25 | 0.28 |
| C7.6 | Multi-table bit-block Hamming lookup | Patent-inspired (`US8548972B1`) | 0.08 | 0.03 | 0.16 | 0.20 |
| C7.7 | Overlapping-block checksum fingerprint | Patent-inspired (`US7707157B1`) | 0.08 | 0.03 | 0.16 | 0.20 |
| C7.8 | Local-window winnowing fingerprint | Paper-inspired (Schleimer et al. 2003) | 0.10 | 0.03 | 0.18 | 0.22 |
| C7.9 | Stopword-anchored signature similarity | Paper-inspired (Theobald et al. 2008) | 0.08 | 0.03 | 0.16 | 0.20 |
| C7.10 | Dense embedding cosine similarity | Paper-inspired (Reimers & Gurevych 2019) | 0.18 | 0.06 | 0.30 | 0.35 |

## Methods

### C7.1 Exact normalized content hash

* **Origin:** paper-inspired (standard cryptographic hashing, FIPS 180-4
  SHA-256).
* **What it does:** Strips BBCode markup, normalizes Unicode (NFC), folds
  case, collapses whitespace, and computes a SHA-256 digest of the canonical
  text. Two threads or drafts with identical digests are flagged as exact
  duplicates immediately before running approximate methods.
* **Sources:** NIST FIPS 180-4, *Secure Hash Standard (SHS)*, 2015.
* **Clean-room note:** Standard public hash algorithm (JDK `MessageDigest`).
  The BBCode and forum-chrome normalization pipeline is designed
  independently for XenForo posts.
* **Settings:** `similarity.exact_strip_quotes` (default true; strips
  `[QUOTE]` blocks before hashing so quoted replies do not mask identical
  body text).
* **Weight:** none (rule).
* **Tests:** two posts differing only in whitespace or BBCode bold tags
  produce the same hash. Changing one word produces a different hash.
* **Verified:** 2026-12-02.

### C7.2 Token-shingle MinHash resemblance

* **Origin:** patent-inspired (`US6119124A`) and paper-inspired (Broder
  1997).
* **What it does:** Tokenizes normalized text into overlapping `k`-word
  shingles, hashes each shingle with `m` independent hash functions, and
  keeps the minimum hash per function to form a fixed-length sketch. Computes
  estimated Jaccard resemblance between two threads as the fraction of
  matching sketch positions, accelerated with the Java Vector API (SIMD).
* **Sources:**
  * Patent `US6119124A`, *Method for clustering closely resembling data
    objects*, assignee Digital Equipment Corp, filed 1998-03-26, granted
    2000-09-12, status on 2026-12-02: Expired - Lifetime. Claims cover
    parsing objects into overlapping token shingles, permuting shingle IDs,
    selecting minimum elements to form sketches, and grouping sketch elements
    to measure resemblance and cluster objects. (Read all 24 claims on Google
    Patents; did not read the full specification body.)
  * Andrei Z. Broder, *On the resemblance and containment of documents*,
    SEQUENCES 1997.
* **Clean-room note:** Uses the published idea of min-wise independent
  sketches over word shingles. Implemented independently in Java using
  universal hash families and SIMD vector comparisons rather than random
  universe permutations or super-shingle clustering.
* **Settings:** `similarity.minhash_shingle_size` (default 5, limits 3 to
  9), `similarity.minhash_num_hashes` (default 128, limits 64 to 256).
* **Weight:** start 0.14, floor 0.04, ceiling 0.25, share cap 0.28. Strong
  general-purpose lexical overlap signal; capped so semantic and local-copy
  methods still contribute.
* **Tests:** identical texts score 1.0. Disjoint texts score near 0.0. Two
  texts sharing 50% of shingles score within ±0.10 of 0.50.
* **Verified:** 2026-12-02.

### C7.3 Shingle containment ratio

* **Origin:** patent-inspired (`US6119124A`) and paper-inspired (Broder
  1997).
* **What it does:** Measures asymmetric containment: the estimated fraction
  of a shorter draft's shingles that appear inside a longer existing forum
  thread. Catches cases where a new 800-word article repeats a subsection of
  a 4,000-word thread even when symmetric Jaccard resemblance (C7.2) is low.
* **Sources:**
  * Patent `US6119124A` (same metadata and status as C7.2; claim 4 covers
    determining containment from proportional-size sketches).
  * Andrei Z. Broder, *On the resemblance and containment of documents*,
    SEQUENCES 1997.
* **Clean-room note:** Uses the published asymmetric containment concept.
  Implemented independently in Java by sampling shingles modulo a rate
  parameter and computing intersection divided by the smaller set size.
* **Settings:** `similarity.containment_shingle_size` (default 5, limits 3
  to 9), `similarity.containment_sample_mod` (default 8, limits 1 to 32).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.25. Essential
  for detecting excerpt overlap against long forum threads.
* **Tests:** an 800-word excerpt copied verbatim from a 4,000-word thread
  scores near 1.0 on containment while scoring low on symmetric Jaccard.
* **Verified:** 2026-12-02.

### C7.4 Boilerplate-filtered shingle sketch

* **Origin:** patent-inspired (`US6119124A`).
* **What it does:** Maintains a corpus document-frequency table of shingles
  across the forum and strips shingles that appear in more than a configured
  share of threads (such as recurring forum disclaimers, moderation notices,
  or template headers) before computing resemblance. Prevents shared forum
  boilerplate from inflating similarity scores.
* **Sources:** Patent `US6119124A` (same metadata and status as C7.2; claims
  10, 13, and 14 cover eliminating frequently occurring shingles such as
  shared headers or footers before sketching).
* **Clean-room note:** Uses the published idea of removing high-frequency
  corpus shingles. Built independently on Meanders' OpenSearch/PostgreSQL
  corpus statistics with configurable document-frequency thresholds.
* **Settings:** `similarity.boilerplate_max_doc_freq_share` (default 0.05,
  limits 0.01 to 0.15).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Refines
  lexical similarity on boilerplate-heavy forum sections.
* **Tests:** two unrelated threads sharing a 40-word forum disclaimer score
  near 0.0 after boilerplate filtering.
* **Verified:** 2026-12-02.

### C7.5 Weighted-feature SimHash fingerprint

* **Origin:** patent-inspired (`US7158961B1`) and paper-inspired (Charikar
  2002).
* **What it does:** Extracts TF-IDF-weighted token features from a thread,
  hashes each feature to a 64-bit vector, accumulates signed weights per bit
  position using Java Vector API (SIMD), and takes the sign of each
  coordinate to produce a 64-bit SimHash fingerprint. Computes normalized
  Hamming similarity `1 - (hamming_distance / 64)` between pairs.
* **Sources:**
  * Patent `US7158961B1`, *Methods and apparatus for estimating similarity*,
    assignee Google LLC, filed 2001-12-31, granted 2007-01-02, status on
    2026-12-02: Expired - Lifetime (expired 2023-09-03). Claims cover
    hashing weighted object features into n-coordinate vectors, summing
    them, and producing a compact bit representation for similarity
    comparison. (Read claims 1–11 on Google Patents; did not read claims
    12–24 or the specification body.)
  * Moses S. Charikar, *Similarity estimation techniques from rounding
    algorithms*, STOC 2002.
* **Clean-room note:** Uses the published random-hyperplane rounding
  (SimHash) idea. Implemented independently in Java with 64-bit xxHash64
  feature hashes and corpus TF-IDF weights.
* **Settings:** `similarity.simhash_bits` (default 64, limits 64 to 128),
  `similarity.simhash_max_hamming` (default 3, limits 1 to 6).
* **Weight:** start 0.14, floor 0.04, ceiling 0.25, share cap 0.28. Fast,
  compact whole-document near-duplicate signal.
* **Tests:** changing 2% of words in an 800-word thread yields a Hamming
  distance ≤ 3. Unrelated threads average ~32 bits difference.
* **Verified:** 2026-12-02.

### C7.6 Multi-table bit-block Hamming lookup

* **Origin:** patent-inspired (`US8548972B1`) and paper-inspired (Manku,
  Jain & Das Sarma 2007).
* **What it does:** Partitions each 64-bit SimHash fingerprint (C7.5) into
  `b` bit-blocks across permuted lookup tables so any two fingerprints
  differing in at most `k` bits are guaranteed to share at least one exact
  block in at least one table. Retrieves near-duplicate candidates across
  60,000+ threads in sub-linear time and scores exact bit-distance closeness.
* **Sources:**
  * Patent `US8548972B1`, *Near-duplicate document detection for web
    crawling*, assignee Google LLC, filed 2012-03-16, granted 2013-10-01,
    status on 2026-12-02: Expired - Fee Related. Claims cover matching a
    subsequence of fingerprint bit positions across permuted fingerprints and
    confirming total bit difference is at most k. (Read claims 1–4 on Google
    Patents; did not read claims 5–20 or the specification body.)
  * Gurmeet Singh Manku, Arvind Jain, and Anish Das Sarma, *Detecting
    Near-Duplicates for Web Crawling*, WWW 2007
    (https://doi.org/10.1145/1242572.1242592).
* **Clean-room note:** Uses the published pigeonhole bit-block partitioning
  idea for Hamming-ball lookup. Implemented independently in Java with
  in-memory Caffeine-cached prefix tables backed by PostgreSQL.
* **Settings:** `similarity.hamming_table_blocks` (default 4, limits 4 to
  8), `similarity.hamming_lookup_k` (default 3, limits 1 to 5).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Scales
  SimHash matching to the full 60,000+ thread corpus.
* **Tests:** every thread pair with Hamming distance ≤ 3 is recalled with
  100% recall against a brute-force scan on a 1,000-thread fixture.
* **Verified:** 2026-12-02.

### C7.7 Overlapping-block checksum fingerprint

* **Origin:** patent-inspired (`US7707157B1`).
* **What it does:** Samples fixed-width overlapping character windows across
  a post, computes rolling checksums, selects the smallest `s` checksums,
  and folds them into a compact fixed-byte signature to detect localized
  copy-paste duplication across threads.
* **Sources:** Patent `US7707157B1`, *Document near-duplicate detection*,
  assignee Google LLC, filed 2004-03-25, granted 2010-04-27, status on
  2026-12-02: Active (expires 2027-09-12). Claims cover sampling overlapping
  blocks, generating checksums, selecting a subset of checksums, and folding
  them into a fixed-length bit fingerprint. (Read claims 1–10 on Google
  Patents; did not read claims 11–18 or the specification body.)
* **Clean-room note:** Inspired by the published idea of compact
  overlapping-window checksums. Because `US7707157B1` is Active until
  2027-09-12, Meanders designs this method independently using standard
  sliding-window Rabin-Karp hashes and Bloom-filter bit-setting (never bit
  flipping by occurrence count) and compares signatures via Dice coefficient.
* **Settings:** `similarity.block_window_chars` (default 64, limits 32 to
  128), `similarity.block_signature_bytes` (default 16, limits 8 to 32).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Adds
  character-level robustness against minor tokenization changes.
* **Tests:** a post with a copied 200-character paragraph produces high Dice
  overlap with the source thread.
* **Verified:** 2026-12-02.

### C7.8 Local-window winnowing fingerprint

* **Origin:** paper-inspired (Schleimer, Wilkerson & Aiken 2003).
* **What it does:** Computes hashes of every `k`-gram in a post and slides a
  window of `w` consecutive hashes across the sequence, selecting the minimum
  hash in each window (breaking ties rightmost). Guarantees that any shared
  contiguous passage of at least `w + k - 1` tokens produces at least one
  matching fingerprint between two threads.
* **Sources:** Saul Schleimer, Daniel S. Wilkerson, and Alex Aiken,
  *Winnowing: Local Algorithms for Document Fingerprinting*, ACM SIGMOD 2003
  (https://theory.stanford.edu/~aiken/publications/papers/sigmod03.pdf).
* **Clean-room note:** Uses the published winnowing local-minimum selection
  algorithm. Implemented independently in Java over normalized token
  `k`-grams.
* **Settings:** `similarity.winnow_k` (default 5, limits 3 to 9),
  `similarity.winnow_window` (default 4, limits 2 to 10).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Strong
  guarantee for catching shared multi-sentence passages.
* **Tests:** any two posts sharing a verbatim 12-word passage share at least
  one winnowed fingerprint under default `k=5, w=4`.
* **Verified:** 2026-12-02.

### C7.9 Stopword-anchored signature similarity

* **Origin:** paper-inspired (Theobald, Siddharth & Paepcke 2008).
* **What it does:** Extracts short chains of content words anchored at
  frequent stopwords (such as "the", "is", "to", "in") to form a compact
  signature set, then scores Jaccard overlap between signature sets. Resists
  noise from forum headers, navigation chrome, and short non-prose fragments.
* **Sources:** Martin Theobald, Jonathan Siddharth, and Andreas Paepcke,
  *SpotSigs: Robust and Efficient Near Duplicate Detection in Large Web
  Collections*, ACM SIGIR 2008.
* **Clean-room note:** Uses the published stopword-anchored chain idea.
  Implemented independently in Java with configurable anchor-word lists and
  chain lengths.
* **Settings:** `similarity.spotsig_chain_length` (default 2, limits 2 to 4),
  `similarity.spotsig_distance` (default 1, limits 1 to 3).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Robust
  against forum-layout noise and short boilerplate edits.
* **Tests:** two articles with identical prose but different headers and
  titles score high on stopword-anchored overlap.
* **Verified:** 2026-12-02.

### C7.10 Dense embedding cosine similarity

* **Origin:** paper-inspired (Reimers & Gurevych 2019).
* **What it does:** Computes cosine similarity between full 1024-dimensional
  `Qwen3-Embedding-0.6B` vectors stored in OpenSearch (ADR-0009, never
  truncated) for a draft and candidate forum threads. Catches paraphrased
  semantic duplicates that share few exact shingles or SimHash bits.
* **Sources:** Nils Reimers and Iryna Gurevych, *Sentence-BERT: Sentence
  Embeddings using Siamese BERT-Networks*, EMNLP 2019.
* **Clean-room note:** Uses the published dense bi-encoder cosine similarity
  approach. Runs on Meanders' local `Qwen3-Embedding-0.6B` server via
  `llama.cpp` and OpenSearch k-NN (part 6).
* **Settings:** `similarity.dense_cosine_warn_threshold` (default 0.85,
  limits 0.75 to 0.92), `similarity.dense_cosine_duplicate_threshold`
  (default 0.92, limits 0.85 to 0.97).
* **Weight:** start 0.18, floor 0.06, ceiling 0.30, share cap 0.35. Highest
  single weight because it catches paraphrased duplicates that lexical
  methods miss, while capped at 0.35 so lexical signals stay influential.
* **Tests:** a paraphrased version of an existing thread scores above 0.85
  even when MinHash resemblance is below 0.20. An unrelated thread scores
  below 0.50.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c7.<number>` (for example `methods.c7.5`).
  It exists only while the method is not built, and it defaults to off. After
  the method is built, the flag is removed and no agent or meta-algorithm can
  switch the method off (ADR-0017; only the owner may disable a method for
  safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), score distributions, and near-duplicate hit rates across the
  corpus.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for C7.2 to C7.10? Recommendation:
   approve them as starting points for the autotuner to refine once outcome
   data exists.
2. **Active patent (`US7707157B1`) in C7.7.** `US7707157B1` is Active until
   2027-09-12. C7.7 uses an independent Bloom-filter Dice design rather than
   bit-flipping by occurrence count. Do you want to keep C7.7 as designed, or
   replace it with a purely paper-inspired character n-gram method?
   Recommendation: keep C7.7's independent Bloom-filter design.
