# Family C16: language and locale handling

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family identifies English and the audience's configured regional
language(s) across forum posts and Search Console queries, checks regional
spelling and locale conventions, and performs multilingual and cross-lingual
matching in Meanders' shared embedding space. It is the primary home of NLP
techniques 11 (language identification) and 15 (multilingual and cross-
lingual matching).

Eight methods in this family are researched from primary peer-reviewed
papers and standards (Appendix A step 3), and two (C16.4 and C16.9) port
locale and low-resource language rules from the plugin. Per ADR-0019, real
audience countries and regional languages live in encrypted site settings,
never in the repository.

## Weight balance (ADR-0017)

C16.4 and C16.9 are rules (`Weight: none (rule)`). The eight scoring methods
(C16.1–C16.3, C16.5–C16.8, C16.10) each have a proposed starting weight,
floor, ceiling, and share cap. Starting weights sum to 1.00 across the eight
scoring methods; no method can be set to zero or switched off by an agent or
meta-algorithm (only the owner may disable a method for safety via M1.10).
Starting weights are proposals until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C16.1 | Character n-gram language identification | Paper-inspired (Lui & Baldwin 2012) | 0.16 | 0.05 | 0.28 | 0.32 |
| C16.2 | Code-switching sentence detection | Paper-inspired (Solorio et al. 2014) | 0.10 | 0.03 | 0.18 | 0.22 |
| C16.3 | Script and Unicode normalization | Paper-inspired (Unicode UAX #15) | 0.10 | 0.03 | 0.18 | 0.22 |
| C16.4 | Regional spelling consistency check | Owner-designed (`autopilot.md` section 14) | none (rule) | — | — | — |
| C16.5 | Currency, unit, and date-format locale alignment | Paper-inspired (RFC 5646 / BCP 47) | 0.10 | 0.03 | 0.18 | 0.22 |
| C16.6 | Multilingual dense cross-lingual matching | Paper-inspired (Feng et al. 2022) | 0.16 | 0.05 | 0.28 | 0.32 |
| C16.7 | Cross-lingual duplicate and cannibalization bridge | Paper-inspired (Artetxe & Schwenk 2019) | 0.14 | 0.04 | 0.24 | 0.28 |
| C16.8 | Transliteration and phonetic variant matching | Paper-inspired (Knight & Graehl 1998) | 0.12 | 0.04 | 0.22 | 0.26 |
| C16.9 | Low-resource term detection for safety routing | Owner-designed (`ranking-craft.md` section 11) | none (rule) | — | — | — |
| C16.10 | Audience-locale demand weighting | Paper-inspired (Manning et al. 2008) | 0.12 | 0.04 | 0.22 | 0.26 |

## Methods

### C16.1 Character n-gram language identification

* **Origin:** paper-inspired (Lui & Baldwin 2012; brief NLP technique 11).
* **What it does:** Identifies the primary language of each forum post and
  Search Console query (English vs. the audience's configured regional
  language or other languages) using character n-gram profiles via Apache
  OpenNLP `LanguageDetector`.
* **Sources:** Marco Lui and Timothy Baldwin, *langid.py: An Off-the-shelf
  Language Identification Tool*, ACL 2012
  (https://aclanthology.org/P12-3005/).
* **Clean-room note:** Uses the published character n-gram language
  identification concept implemented in Java via Apache OpenNLP (no Python).
* **Settings:** `locale.lid_min_confidence` (default 0.65, limits 0.45 to
  0.90).
* **Weight:** start 0.16, floor 0.05, ceiling 0.28, share cap 0.32. Core
  language tagger for all downstream multilingual methods.
* **Tests:** classifies an English post as `en` and a configured regional-
  language fixture as its ISO-639 code above `lid_min_confidence`.
* **Verified:** 2026-12-02.

### C16.2 Code-switching sentence detection

* **Origin:** paper-inspired (Solorio et al. 2014; brief NLP technique 11).
* **What it does:** Detects posts and sentences that mix English and the
  audience's configured regional language within the same thread (common in
  multilingual forums) by scoring token-level language transitions so
  mixed-language threads are indexed and matched accurately.
* **Sources:** Thamar Solorio et al., *Overview for the First Shared Task
  on Language Identification in Code-Switched Data*, EMNLP 2014
  (https://aclanthology.org/W14-3907/).
* **Clean-room note:** Implemented independently in Java using sliding
  character-n-gram windows over token spans.
* **Settings:** `locale.codeswitch_min_secondary_share` (default 0.15,
  limits 0.05 to 0.40).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Prevents
  mixed-language forum posts from being misclassified as noise.
* **Tests:** flags a post with 30% regional-language tokens inside English
  prose as code-switched; leaves monolingual posts unflagged.
* **Verified:** 2026-12-02.

### C16.3 Script and Unicode normalization

* **Origin:** paper-inspired (Unicode Standard Annex #15).
* **What it does:** Applies NFC/NFKC Unicode normalization, diacritic
  folding (for search matching), and punctuation standardization via JDK
  `java.text.Normalizer` and Apache Lucene ICU (ADR-0025) so accented and
  unaccented variants of regional terms match cleanly.
* **Sources:** Mark Davis and Ken Whistler, *Unicode Normalization Forms
  (UAX #15)*, Unicode Consortium (https://unicode.org/reports/tr15/).
* **Clean-room note:** Standard Unicode normalization wired into Java and
  Lucene ICU analyzers.
* **Settings:** `locale.fold_diacritics_for_matching` (default true).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22.
  Eliminates false misses caused by Unicode encoding differences.
* **Tests:** composed and decomposed Unicode forms of the same word
  normalize to identical byte sequences.
* **Verified:** 2026-12-02.

### C16.4 Regional spelling consistency check

* **Origin:** owner-designed (port of `autopilot.md` section 14 "Mixed
  countries" and `v3-prompt.md` section 1 `LOCALE`).
* **What it does:** Checks a submitted draft for consistent regional
  spelling (for example US English vs. UK English) matching the target
  locale selected by C13.8's mixed-country rule (or the default locale from
  settings). Mixing US and UK spellings within the same draft returns a
  WARN listing the mismatched words.
* **Sources:** `autopilot.md` section 14; `v3-prompt.md` section 1.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** `locale.default_variant` (default `en-US`, configurable in
  site settings).
* **Weight:** none (rule).
* **Tests:** a draft targeting `en-US` that mixes `"color"` and `"colour"`
  warns; consistent `en-US` passes.
* **Verified:** 2026-12-02.

### C16.5 Currency, unit, and date-format locale alignment

* **Origin:** paper-inspired (RFC 5646 / BCP 47).
* **What it does:** Checks that currency symbols, measurement units, and
  date formats in a draft align with the BCP 47 target locale chosen by
  C13.8 (using Java's `java.util.Locale` and `java.time.format` rules),
  flagging mismatched examples or ambiguous numeric dates.
* **Sources:** A. Phillips and M. Davis, *Tags for Identifying Languages
  (BCP 47 / RFC 5646)*, IETF 2009
  (https://www.rfc-editor.org/rfc/rfc5646).
* **Clean-room note:** Standard BCP 47 locale-tag matching in Java.
* **Settings:** `locale.require_explicit_currency_code` (default true).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Keeps
  examples and figures natural for the query's audience country.
* **Tests:** flags a draft targeting a metric locale that gives only
  imperial units without conversion.
* **Verified:** 2026-12-02.

### C16.6 Multilingual dense cross-lingual matching

* **Origin:** paper-inspired (Feng et al. 2022; brief NLP technique 15).
* **What it does:** Computes cosine similarity between English queries or
  drafts and regional-language forum threads in the shared multilingual
  `Qwen3-Embedding-0.6B` 1024-dimensional vector space stored in OpenSearch
  (ADR-0009), enabling cross-lingual retrieval and link discovery.
* **Sources:** Fangxiaoyu Feng et al., *Language-agnostic BERT Sentence
  Embedding*, ACL 2022 (https://aclanthology.org/2022.acl-long.62/).
* **Clean-room note:** Uses Meanders' local `Qwen3-Embedding-0.6B`
  multilingual embeddings in OpenSearch without training a separate
  translation model.
* **Settings:** `locale.crosslingual_min_cosine` (default 0.72, limits 0.55
  to 0.90).
* **Weight:** start 0.16, floor 0.05, ceiling 0.28, share cap 0.32. Core
  cross-lingual semantic matching signal.
* **Tests:** an English query retrieves a semantically equivalent regional-
  language thread above `crosslingual_min_cosine`.
* **Verified:** 2026-12-02.

### C16.7 Cross-lingual duplicate and cannibalization bridge

* **Origin:** paper-inspired (Artetxe & Schwenk 2019; brief NLP technique
  15).
* **What it does:** Uses cross-lingual sentence embeddings (C16.6) to
  detect when a proposed English article duplicates a topic already covered
  by a forum thread in the audience's regional language (or vice versa),
  feeding C6 and C7 so cross-lingual overlap is surfaced before writing.
* **Sources:** Mikel Artetxe and Holger Schwenk, *Massively Multilingual
  Sentence Embeddings for Zero-Shot Cross-Lingual Transfer and Beyond*,
  TACL 2019 (https://aclanthology.org/Q19-1038/).
* **Clean-room note:** Applies cross-lingual embedding similarity thresholds
  in Java over OpenSearch k-NN results.
* **Settings:** `locale.crosslingual_dup_threshold` (default 0.84, limits
  0.75 to 0.94).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Catches
  cross-lingual duplication that lexical shingles miss.
* **Tests:** flags a translated paraphrase of an existing thread above 0.84
  cosine similarity.
* **Verified:** 2026-12-02.

### C16.8 Transliteration and phonetic variant matching

* **Origin:** paper-inspired (Knight & Graehl 1998).
* **What it does:** Normalizes romanized and phonetic spelling variants of
  regional-language terms in Search Console queries (for example doubled
  vowels or consonant substitutions) using Apache Lucene ICU transliteration
  and phonetic filters (ADR-0025) so variant spellings map to the same forum
  topic.
* **Sources:** Kevin Knight and Jonathan Graehl, *Machine Transliteration*,
  Computational Linguistics 1998 (https://aclanthology.org/J98-4003/).
* **Clean-room note:** Uses deterministic Lucene ICU transliteration and
  phonetic rules in Java rather than a trained statistical WFST.
* **Settings:** `locale.phonetic_max_edit_distance` (default 2, limits 1 to
  3).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Handles
  informal romanized spellings common in forum searches.
* **Tests:** matches two romanized spelling variants of the same regional
  noun within edit distance 2.
* **Verified:** 2026-12-02.

### C16.9 Low-resource term detection for safety routing

* **Origin:** owner-designed (support for `ranking-craft.md` section 11 and
  C17.6).
* **What it does:** Detects when a candidate topic or draft asks for or
  provides a translation, word meaning, or grammar explanation in a
  configured low-resource regional language, and routes it to C17.6 so the
  policy engine enforces confirmed-source verification.
* **Sources:** `ranking-craft.md` section 11.
* **Clean-room note:** Not applicable. The method is the owner's own design.
* **Settings:** uses `policy.low_resource_languages` from C17.6 (populated
  in encrypted site settings, ADR-0019).
* **Weight:** none (rule).
* **Tests:** a query asking for the meaning of a term in a configured
  low-resource language triggers the C17.6 routing flag.
* **Verified:** 2026-12-02.

### C16.10 Audience-locale demand weighting

* **Origin:** paper-inspired (Manning, Raghavan & Schütze 2008).
* **What it does:** Aggregates first-party Search Console impressions by
  country code against the site's configured audience-country list (stored
  in encrypted settings, ADR-0019) to score how strongly a query aligns with
  the site's target audience locales.
* **Sources:** Christopher D. Manning, Prabhakar Raghavan, and Hinrich
  Schütze, *Introduction to Information Retrieval*, Cambridge University
  Press 2008 (https://nlp.stanford.edu/IR-book/).
* **Clean-room note:** Standard weighted-share aggregation over stored
  Search Console country dimensions in Java.
* **Settings:** `locale.audience_countries` (populated in encrypted site
  settings, ADR-0019).
* **Weight:** start 0.12, floor 0.04, ceiling 0.22, share cap 0.26. Keeps
  opportunity prioritization aligned with target audience countries.
* **Tests:** a query with 90% impressions from configured audience countries
  scores higher than one with 10%.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c16.<number>` (for example
  `methods.c16.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), detected language distributions, code-switch rates, and
  cross-lingual match counts.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for C16.1–C16.3, C16.5–C16.8, and
   C16.10? Recommendation: approve them as starting points for the
   autotuner.
