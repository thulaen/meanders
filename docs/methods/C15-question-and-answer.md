# Family C15: question and answer detection

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

This family detects explicit and implicit questions in XenForo forum posts,
identifies which reply posts actually answer them, flags unanswered threads,
clusters recurring community questions, and extracts follow-up questions to
feed opportunity discovery (C13) without relying on live People Also Ask
scraping (ADR-0005). It is the primary home of NLP technique 10 (question
detection and answer-post detection).

All ten methods in this family are researched from primary peer-reviewed
papers (Appendix A step 3). Every method is implemented clean-room in Java
from the published idea only, with no copied code or wording.

## Weight balance (ADR-0017)

Every method in C15 has a proposed starting weight, floor, ceiling, and share
cap. Starting weights sum to 1.00 across all ten methods; no method can be
set to zero or switched off by an agent or meta-algorithm (only the owner
may disable a method for safety via M1.10). Starting weights are proposals
until outcome data exists.

| ID | Method | Origin | Start | Floor | Ceiling | Share cap |
|---|---|---|---|---|---|---|
| C15.1 | Interrogative and implicit question detection | Paper-inspired (Cong et al. 2008) | 0.13 | 0.04 | 0.24 | 0.28 |
| C15.2 | Question-type taxonomy classification | Paper-inspired (Li & Roth 2002) | 0.09 | 0.03 | 0.18 | 0.22 |
| C15.3 | Thread-level question-answer pair extraction | Paper-inspired (Cong et al. 2008) | 0.10 | 0.03 | 0.18 | 0.22 |
| C15.4 | Cross-encoder answer-post relevance scoring | Paper-inspired (Nogueira & Cho 2019) | 0.14 | 0.04 | 0.24 | 0.28 |
| C15.5 | Forum engagement and endorsement answer signal | Paper-inspired (Agichtein et al. 2008) | 0.10 | 0.03 | 0.18 | 0.22 |
| C15.6 | Answer completeness and specificity scoring | Paper-inspired (Jeon et al. 2006) | 0.09 | 0.03 | 0.18 | 0.22 |
| C15.7 | Unanswered-thread detection | Paper-inspired (Asaduzzaman et al. 2013) | 0.11 | 0.04 | 0.20 | 0.24 |
| C15.8 | Duplicate-question clustering across threads | Paper-inspired (Jeon et al. 2005) | 0.08 | 0.03 | 0.16 | 0.20 |
| C15.9 | Follow-up and next-question extraction | Paper-inspired (Qu et al. 2018) | 0.09 | 0.03 | 0.18 | 0.22 |
| C15.10 | Solved-status and answer-freshness verification | Paper-inspired (Shah & Pomerantz 2010) | 0.07 | 0.02 | 0.14 | 0.18 |

## Methods

### C15.1 Interrogative and implicit question detection

* **Origin:** paper-inspired (Cong et al. 2008; brief NLP technique 10).
* **What it does:** Identifies both explicit questions (ending in `?`,
  wh-word clauses, auxiliary inversions) and implicit help-seeking requests
  ("looking for a way to…", "anyone know why…") in XenForo thread openings
  and replies using Apache OpenNLP POS patterns and a Tribuo classifier.
* **Sources:** Gao Cong, Long Wang, Chin-Yew Lin, Young-In Song, and
  Yueheng Sun, *Finding Question-Answer Pairs from Online Forums*, ACM SIGIR
  2008 (https://doi.org/10.1145/1390334.1390415).
* **Clean-room note:** Uses the published sequential-pattern forum question
  detection concept, implemented independently in Java with OpenNLP and
  Tribuo.
* **Settings:** `qa.question_min_score` (default 0.55, limits 0.35 to 0.85).
* **Weight:** start 0.13, floor 0.04, ceiling 0.24, share cap 0.28. Entry
  point for all downstream forum Q&A methods.
* **Tests:** detects both "Why does my pump short-cycle?" and "Wondering if
  anyone has fixed short-cycling on a 6 kW unit." Ignores plain statements.
* **Verified:** 2026-12-02.

### C15.2 Question-type taxonomy classification

* **Origin:** paper-inspired (Li & Roth 2002).
* **What it does:** Classifies each detected forum question into coarse
  answer types (definition, procedure/how-to, causal/why, comparison,
  troubleshooting, factoid) so C11 and C13 can align forum demand with
  article answer formats.
* **Sources:** Xin Li and Dan Roth, *Learning Question Classifiers*, COLING
  2002 (https://aclanthology.org/C02-1150/).
* **Clean-room note:** Implemented independently in Java using Tribuo over
  syntactic head words and embedding features.
* **Settings:** `qa.type_min_confidence` (default 0.50, limits 0.35 to
  0.80).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Maps
  forum questions cleanly to C5/C11 answer formats.
* **Tests:** classifies "How do I bleed a radiator?" as procedure and
  "What is COP?" as definition.
* **Verified:** 2026-12-02.

### C15.3 Thread-level question-answer pair extraction

* **Origin:** paper-inspired (Cong et al. 2008; brief NLP technique 10).
* **What it does:** Pairs each reply post in a XenForo thread with the
  specific earlier question post it addresses, using XenForo `[QUOTE]`
  references, reply-to post IDs, and lexical/embedding overlap when quotes
  are absent.
* **Sources:** Gao Cong et al., *Finding Question-Answer Pairs from Online
  Forums*, ACM SIGIR 2008 (https://doi.org/10.1145/1390334.1390415).
* **Clean-room note:** Uses XenForo's structured quote metadata plus Java
  similarity scoring to link replies to parent questions.
* **Settings:** `qa.max_reply_distance_posts` (default 20, limits 5 to 50).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Essential
  for multi-page forum threads where several questions appear.
* **Tests:** links reply #4 quoting post #1 to post #1's question, even when
  post #3 asks an unrelated side question.
* **Verified:** 2026-12-02.

### C15.4 Cross-encoder answer-post relevance scoring

* **Origin:** paper-inspired (Nogueira & Cho 2019; brief NLP technique 10).
* **What it does:** Scores each candidate reply post against its paired
  question using `Qwen3-Reranker-0.6B` on CPU (via `llama.cpp`) to separate
  substantive answers from chatter, "me too" replies, or off-topic tangents.
* **Sources:** Rodrigo Nogueira and Kyunghyun Cho, *Passage Re-ranking with
  BERT*, arXiv 2019 (https://arxiv.org/abs/1901.04085).
* **Clean-room note:** Uses Meanders' local `Qwen3-Reranker-0.6B` cross-
  encoder over `(question, reply)` pairs in Java.
* **Settings:** `qa.answer_min_rerank_score` (default 0.60, limits 0.40 to
  0.85).
* **Weight:** start 0.14, floor 0.04, ceiling 0.24, share cap 0.28. Highest
  accuracy signal for identifying real answer posts.
* **Tests:** ranks a detailed troubleshooting reply above a "same problem
  here" reply.
* **Verified:** 2026-12-02.

### C15.5 Forum engagement and endorsement answer signal

* **Origin:** paper-inspired (Agichtein et al. 2008).
* **What it does:** Combines XenForo community signals — reaction scores,
  marked-solution flags (when the forum node uses Q&A threads), and OP
  confirmation replies ("that fixed it, thanks") — to boost community-
  validated answer posts.
* **Sources:** Eugene Agichtein, Carlos Castillo, Debora Donato, Aristides
  Gionis, and Gilad Mishne, *Finding High-Quality Content in Social Media*,
  ACM WSDM 2008 (https://doi.org/10.1145/1341531.1341557).
* **Clean-room note:** Computes normalized community-endorsement features
  in Java from ingested XenForo post metadata.
* **Settings:** `qa.endorsement_min_reactions` (default 2, limits 1 to 10).
* **Weight:** start 0.10, floor 0.03, ceiling 0.18, share cap 0.22. Grounds
  answer selection in real forum-member feedback.
* **Tests:** a reply marked as solution or confirmed by the OP outscores an
  unendorsed reply of similar length.
* **Verified:** 2026-12-02.

### C15.6 Answer completeness and specificity scoring

* **Origin:** paper-inspired (Jeon, Croft, Lee & Park 2006).
* **What it does:** Scores whether a candidate answer post contains
  concrete, self-contained information (specific steps, figures, conditions,
  or explanations) rather than a bare "yes/no" or a naked external URL.
* **Sources:** Jiwoon Jeon, W. Bruce Croft, Joon Ho Lee, and Soyeon Park,
  *A Framework to Predict the Quality of Answers with Non-Textual Features*,
  ACM SIGIR 2006 (https://doi.org/10.1145/1148170.1148212).
* **Clean-room note:** Lightweight Java feature scorer over token length,
  C2 claim count, and structural completeness.
* **Settings:** `qa.answer_min_words` (default 25, limits 10 to 60).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Filters
  out thin replies when deciding if a thread is truly answered.
* **Tests:** a 100-word explanation with concrete steps scores high; a
  3-word "try restarting" reply scores low.
* **Verified:** 2026-12-02.

### C15.7 Unanswered-thread detection

* **Origin:** paper-inspired (Asaduzzaman et al. 2013).
* **What it does:** Flags question threads that have zero replies, or whose
  replies all fail the combined answer threshold (C15.4–C15.6), surfacing
  genuinely unanswered forum questions as first-party content opportunities
  for C13.
* **Sources:** Muhammad Asaduzzaman, Ahmed Shah Mashiyat, Chanchal K. Roy,
  and Kevin A. Schneider, *Answering Questions about Unanswered Questions of
  Stack Overflow*, IEEE MSR 2013 (https://doi.org/10.1109/MSR.2013.6624015).
* **Clean-room note:** Combines reply count and C15.4–C15.6 answer scores
  in Java to emit unanswered-thread flags.
* **Settings:** `qa.unanswered_min_age_days` (default 7, limits 3 to 30;
  avoids flagging brand-new threads still receiving replies).
* **Weight:** start 0.11, floor 0.04, ceiling 0.20, share cap 0.24. Direct
  source of first-party content gaps.
* **Tests:** a 14-day-old question thread with only "following" replies is
  flagged unanswered; a thread with a high-scoring answer post is not.
* **Verified:** 2026-12-02.

### C15.8 Duplicate-question clustering across threads

* **Origin:** paper-inspired (Jeon, Croft & Lee 2005).
* **What it does:** Embeds opening questions with `Qwen3-Embedding-0.6B`
  and clusters semantically equivalent questions across the forum in
  OpenSearch (ADR-0009), counting how many times members ask the same
  question to prioritize recurring demand.
* **Sources:** Jiwoon Jeon, W. Bruce Croft, and Joon Ho Lee, *Finding
  Similar Questions in Large Question and Answer Archives*, ACM CIKM 2005
  (https://doi.org/10.1145/1099554.1099572).
* **Clean-room note:** Dense cosine clustering of question embeddings in
  OpenSearch and Java.
* **Settings:** `qa.dup_question_min_cosine` (default 0.85, limits 0.75 to
  0.94).
* **Weight:** start 0.08, floor 0.03, ceiling 0.16, share cap 0.20. Shows
  which questions members ask repeatedly.
* **Tests:** three threads asking the same question in different words
  cluster together with count 3.
* **Verified:** 2026-12-02.

### C15.9 Follow-up and next-question extraction

* **Origin:** paper-inspired (Qu et al. 2018).
* **What it does:** Extracts recurring follow-up questions asked in replies
  to answered threads (for example "how does that change in winter?"),
  providing first-party adjacent questions for C13.7 (Expansion) and C11.4
  (related-question coverage) without live People Also Ask scraping
  (ADR-0005).
* **Sources:** Chen Qu et al., *Analyzing and Characterizing User Intent in
  Information-seeking Conversations*, ACM SIGIR 2018
  (https://doi.org/10.1145/3209978.3210124).
* **Clean-room note:** Detects non-OP and OP follow-up questions in replies
  via C15.1 and links them to the parent thread's topic in Java.
* **Settings:** `qa.followup_min_occurrences` (default 2, limits 1 to 5).
* **Weight:** start 0.09, floor 0.03, ceiling 0.18, share cap 0.22. Replaces
  live PAA with real forum member follow-ups.
* **Tests:** extracts a follow-up question from reply #5 and associates it
  with the thread's primary topic.
* **Verified:** 2026-12-02.

### C15.10 Solved-status and answer-freshness verification

* **Origin:** paper-inspired (Shah & Pomerantz 2010).
* **What it does:** Checks whether a previously top-scoring answer post is
  contradicted or superseded by later replies in the same thread (for example
  a later post noting a firmware or policy change), flagging stale answers
  for C12 (freshness) and L17.3 (outdated-target checks).
* **Sources:** Chirag Shah and Jeffrey Pomerantz, *Evaluating and
  Predicting Answer Quality in Community QA*, ACM SIGIR 2010
  (https://doi.org/10.1145/1835449.1835518).
* **Clean-room note:** Combines reply timestamps with C2.10 contradiction
  signals in Java to detect superseded answers.
* **Settings:** `qa.supersede_min_gap_days` (default 90, limits 30 to 365).
* **Weight:** start 0.07, floor 0.02, ceiling 0.14, share cap 0.18. Keeps
  old forum answers from misleading link suggestions.
* **Tests:** a reply 180 days later contradicting the original answer's
  procedure flags the thread for freshness review.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.c15.<number>` (for example
  `methods.c15.4`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed and no
  agent or meta-algorithm can switch the method off (ADR-0017; only the owner
  may disable a method for safety via M1.10).
* **Telemetry:** each method reports the number of calls, the duration (p50
  and p95), detected question counts, answered vs. unanswered thread ratios,
  and follow-up extraction counts.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Starting weights.** Do you approve the proposed starting weights,
   floors, ceilings, and share caps for C15.1 to C15.10? Recommendation:
   approve them as starting points for the autotuner.
