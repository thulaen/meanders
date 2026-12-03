# Family M4: allocation

Status: Approved by the owner on 2026-12-02 (ADR-0029, ADR-0073)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-02

## Purpose

M4 decides how much traffic and how many link placements each option gets. An
option is a configuration of settings, a challenger model, or a placement
rule. M4 and M3 are peers: M3 proposes new settings, and M4 allocates
placements between the options that exist. M1 sets the minimum shares and can
reverse a promotion, M2 decides whether the evidence supports a shift, and M5
times it.

Meta-algorithms control settings and actions. They are not scored link
methods, so they have no weights and no ADR-0017 weight table. Instead, M4
gives every option a minimum share above zero (ADR-0017), so no option is
ever starved. Four methods (M4.1, M4.2, M4.5 and M4.9) are paper-inspired. M4.4 pairs a
design record with a textbook idea. The others are design records.

L19 explores single candidates inside one configuration. M4 allocates between
whole configurations. M4.5 compares two whole rankers by mixing their lists,
and L19.9 mixes explored items into one list for learning.

## What M4 may not do

* M4 never gives an option a share of zero, and never ends one (ADR-0017).
* M4 never promotes by itself. M4.7 promotes only after the release gates and
  shadow mode, and M1 can reverse it (ADR-0020).
* M4 never splits visitors. It splits pages (M4.3), as the brief requires.

## Methods

### M4.1 Thompson sampling

* **Origin:** paper-inspired.
* **What it does:** Gives winning configurations more placements over time,
  by drawing from a belief about each configuration's success rate. Every
  configuration keeps a minimum share. This is the brief's bandit allocation.
* **Sources:** Olivier Chapelle and Lihong Li, "An empirical evaluation of
  Thompson sampling", *Advances in Neural Information Processing Systems 24*
  (NIPS 2011), pages 2249 to 2257
  ([proceedings](https://papers.nips.cc/paper/4321-an-empirical-evaluation-of-thompson-sampling));
  the handoff brief (bandit allocation).
* **Clean-room note:** The published idea is to sample from a posterior over
  success rates. Meanders uses its own priors, its own success definition
  (the owner accepts and keeps the link) and its own minimum share.
* **Settings:** `alloc.ts.min_share` (default 0.1 per option, limits 0.02 to
  0.3; the effective share is the smaller of the setting and 1 divided by the
  number of options), `alloc.ts.prior_strength` (default 2, limits 1 to 20).
* **Weight:** none (rule).
* **Tests:** a clearly better option gets the larger share; no option falls
  below the minimum; a fixed seed repeats the split.
* **Verified:** 2026-12-02.

### M4.2 Upper confidence allocation

* **Origin:** paper-inspired.
* **What it does:** A deterministic alternative to M4.1: it gives the next
  placements to the option with the best optimistic estimate, with the same
  minimum share.
* **Sources:** Peter Auer, Nicolò Cesa-Bianchi and Paul Fischer, "Finite-time
  analysis of the multiarmed bandit problem", *Machine Learning* 47(2-3),
  2002, pages 235 to 256
  ([DOI](https://doi.org/10.1023/A:1013689704352)).
* **Clean-room note:** The published idea is an optimism bonus that falls
  with the number of trials. Meanders uses its own bonus scale and the
  minimum-share rule.
* **Settings:** `alloc.ucb.scale` (default 0.5, limits 0.1 to 2.0),
  `alloc.method` (default "thompson", values "thompson" and "ucb"; only M3 or
  the owner changes it, and it never turns allocation off).
* **Weight:** none (rule).
* **Tests:** the same inputs give the same split; an untried option is tried
  within a fixed number of rounds; no option falls below the minimum.
* **Verified:** 2026-12-02.

### M4.3 Page-level split assignment

* **Origin:** design record (handoff brief).
* **What it does:** Splits pages, not visitors, into test and control groups,
  because link effects belong to pages. The assignment uses a stable hash of
  the page identifier, so a page stays in its group.
* **Sources:** the handoff brief (evaluation, "split pages, not visitors").
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `alloc.split.test_share` (default 0.5, limits 0.1 to 0.9),
  `alloc.split.salt_rotation_days` (default 0 meaning never, limits 0 to 365).
* **Weight:** none (rule).
* **Tests:** the same page always lands in the same group; the group sizes
  match the share within a small tolerance; no visitor identifier is used.
* **Verified:** 2026-12-02.

### M4.4 Stratified assignment

* **Origin:** design record with a paper-inspired idea.
* **What it does:** Balances the test and control groups by topic, traffic
  and page age, so the groups are alike before the test starts.
* **Sources:** Guido W. Imbens and Donald B. Rubin, *Causal Inference for
  Statistics, Social, and Biomedical Sciences*, Cambridge University Press,
  2015, chapters on stratified randomized experiments
  ([publisher](https://doi.org/10.1017/CBO9781139025751)).
* **Clean-room note:** The published idea is to randomize inside strata. The
  strata, their cut points and the balance check are Meanders' own.
* **Settings:** `alloc.strata.dimensions` (default "topic,traffic,age"),
  `alloc.strata.max_imbalance` (default 0.1 standardized difference, limits
  0.01 to 0.3).
* **Weight:** none (rule).
* **Tests:** after assignment each stratum is balanced within the limit; a
  stratum with one page is merged with its neighbor.
* **Verified:** 2026-12-02.

### M4.5 Interleaving

* **Origin:** paper-inspired.
* **What it does:** Compares two rankers by mixing their results into one
  list and counting which ranker's items the owner accepts. It needs far less
  data than a split test.
* **Sources:** Olivier Chapelle, Thorsten Joachims, Filip Radlinski and
  Yisong Yue, "Large-scale validation and analysis of interleaved search
  evaluation", *ACM Transactions on Information Systems* 30(1), 2012, article
  6 ([DOI](https://doi.org/10.1145/2094072.2094078)).
* **Clean-room note:** The published idea is to alternate items from two
  rankings and credit the chosen ones. Meanders uses its own mixing rule and
  its own credit rule, and applies only the L10 safety rules to the mix.
* **Settings:** `alloc.interleave.method` (default "team draft", values "team
  draft" and "balanced"), `alloc.interleave.min_lists` (default 200, limits
  50 to 10,000).
* **Weight:** none (rule).
* **Tests:** two identical rankers tie; a clearly better ranker wins; each
  mixed list holds no vetoed candidate.
* **Verified:** 2026-12-02.

### M4.6 Shadow mode

* **Origin:** design record (brief release practice).
* **What it does:** Runs challengers on live inputs without affecting what the
  owner sees, and logs their scores for comparison.
* **Sources:** the handoff brief (model registry and release gates).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `alloc.shadow.min_days` (default 7, limits 1 to 60),
  `alloc.shadow.max_extra_cpu` (default 0.15 of the ranking cost, limits 0.01
  to 0.5).
* **Weight:** none (rule).
* **Tests:** a shadow run changes no visible result; it stays inside the CPU
  limit (M1.8); its scores are logged.
* **Verified:** 2026-12-02.

### M4.7 Champion and challenger

* **Origin:** design record (ADR-0020).
* **What it does:** Promotes a challenger automatically after it passes the
  release gates and shadow mode (M4.6, at least `alloc.shadow.min_days`). M1
  can reverse the promotion. The previous champion stays available for
  rollback.
* **Sources:** ADR-0020; the handoff brief (release gates).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `alloc.promote.keep_previous` (default 3 versions, limits 1 to
  20). The minimum shadow period is `alloc.shadow.min_days` (M4.6).
* **Weight:** none (rule).
* **Tests:** a challenger that fails any gate is not promoted; a promoted
  challenger can be rolled back by M1.3; the previous version is kept.
* **Verified:** 2026-12-02.

### M4.8 Budget pacing

* **Origin:** design record (L11).
* **What it does:** Spreads placements over time so that a cycle does not put
  all its placements on the first day. It works with the L11 limits and does
  not replace them.
* **Sources:** L11; Appendix A (M4.8 scope row).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `alloc.pace.curve` (default "even", values "even" and "front
  light"), `alloc.pace.daily_cap_fraction` (default 0.2 of the cycle budget,
  limits 0.05 to 1.0).
* **Weight:** none (rule).
* **Tests:** no day exceeds the cap; the sum over the cycle matches the budget;
  L11 limits still hold.
* **Verified:** 2026-12-02.

### M4.9 Exploration decay

* **Origin:** paper-inspired.
* **What it does:** Reduces exploration as evidence grows, so the share spent
  on weak options falls over time but never reaches zero.
* **Sources:** Peter Auer, Nicolò Cesa-Bianchi and Paul Fischer, "Finite-time
  analysis of the multiarmed bandit problem", *Machine Learning* 47(2-3),
  2002, pages 235 to 256
  ([DOI](https://doi.org/10.1023/A:1013689704352)); the decaying
  random-exploration rule in that paper.
* **Clean-room note:** The published idea is an exploration rate that shrinks
  with the number of rounds. Meanders uses its own decay curve and a floor
  above zero (ADR-0017).
* **Settings:** `alloc.decay.half_life_rounds` (default 200, limits 20 to
  5,000), `alloc.decay.floor` (default 0.05, limits 0.01 to 0.2).
* **Weight:** none (rule).
* **Tests:** the exploration share falls with rounds and stops at the floor;
  the floor is never zero.
* **Verified:** 2026-12-02.

### M4.10 Holdout reserve

* **Origin:** design record (brief evaluation).
* **What it does:** Keeps a fixed share of pages untouched as a control for
  the lift estimates in M2. Holdout pages receive no new placements from the
  tuned configurations and stay in the holdout for the measurement window.
* **Sources:** the handoff brief (evaluation); M2.4; M2.5.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `alloc.holdout.share` (default 0.05, limits 0.01 to 0.2),
  `alloc.holdout.refresh_weeks` (default 26, limits 8 to 104).
* **Weight:** none (rule).
* **Tests:** a holdout page gets no new placement from tuned options; the
  share matches the setting; the holdout is balanced by M4.4.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m4.<number>` (for example
  `methods.m4.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed.
* **Telemetry:** each method reports the number of allocations, the duration
  (p50 and p95), the share per option, the number of minimum-share
  interventions, and the number of promotions and rollbacks.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Minimum share.** Is 10 percent per option the right floor? Recommendation:
   yes for up to four options, and lower it for more, never below 2 percent.
2. **Holdout share.** Is a 5 percent holdout acceptable given that its pages
   get no new placements? Recommendation: yes, because it gives M2 a clean
   control and is a small share of the forum.
3. **Allocation method.** Should Thompson sampling or upper confidence be the
   default? Recommendation: Thompson sampling, as the brief states.
