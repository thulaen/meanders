# Family M1: guardrails

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

M1 holds the hard limits, the safety checks and the rollback for everything
that tunes or changes Meanders. It is the top meta-algorithm layer: it can
veto or reverse any action from M2 to M20. Its own actions are exempt from M5
cooldowns and scheduling, so a rollback or the owner safety switch never
waits (Appendix A).

Under ADR-0091, while weighted methods in M2 to M4 and all extended families
M6 to M20 carry bounded autopilot weights, M1 remains strictly a pure hard-
veto rule family with no weight table (`none (rule)`): no weight can ever
outvote an M1 guardrail. Instead, M1.1 defines the limits for every weight and
setting in the 70-family catalog. Nine methods are design records and one
(M1.5) is paper-inspired. The design records come from the owner's decisions
(ADR-0017, ADR-0018, ADR-0020, ADR-0091) and the brief's guardrails.

## What M1 may not do

* No method here lets an agent switch a method off, set a weight to zero or
  raise one above its ceiling (ADR-0017). Only the owner can switch something
  off, and only for safety (M1.10).
* M1 never blocks a change for large size alone. It announces large changes
  and offers a one-click rollback (M1.6, ADR-0020).
* M1 never pauses placement or tuning because of an update window (M1.4,
  ADR-0020). It only flags the data.

## Methods

### M1.1 Hard bounds

* **Origin:** design record (ADR-0017).
* **What it does:** Stores a minimum and a maximum for every setting. For every
  method weight it stores a floor above zero, a ceiling around the researched
  default, and a cap on the share of the total weight. For outer linear
  blending across the 70 families (Part 7, Part 8, Gap 261 / ADR-0097), M1.1
  also enforces `M19.6` **correlation-cluster share caps** (`guard.bounds.max_cluster_share`,
  default `0.35`, limits `0.20` to `0.50`) so 5 to 8 collinear families cannot
  sum together to drown out orthogonal signals. Every other component must read
  these limits from M1.1 and may not hold its own copy.
* **Sources:** ADR-0017, ADR-0097 (Gap 261); each family's weight table and
  M19.6 correlation clusters.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `guard.bounds.source` (default "family files", values "family
  files" and "owner override"), `guard.bounds.max_cluster_share` (default 0.35,
  limits 0.20 to 0.50); the per-method bounds themselves are the limits listed
  in each method record and `contracts/methods/settings.yaml`.
* **Weight:** none (rule).
* **Tests:** a setting outside its bounds is rejected with the reason code; a
  weight of zero is rejected; a weight above its ceiling, share cap, or `M19.6`
  correlation-cluster share cap is clamped and recorded.
* **Verified:** 2026-12-04.

### M1.2 Step limit

* **Origin:** design record (Appendix A).
* **What it does:** Limits how far one setting may move in one tuning cycle,
  so no single cycle changes behavior sharply.
* **Sources:** Appendix A (M1.2 scope row).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `guard.step.max_fraction` (default 0.2 of the setting's range,
  limits 0.01 to 0.5).
* **Weight:** none (rule).
* **Tests:** a proposed change larger than the limit is cut to the limit; a
  smaller change passes unchanged.
* **Verified:** 2026-12-02.

### M1.3 Rollback

* **Origin:** design record (brief guardrails, ADR-0020).
* **What it does:** Rolls the settings back to the last good version when key
  measures drop, and on the owner's one-click request. M1 can also reverse a
  champion promotion (ADR-0020).
* **Sources:** the handoff brief (guardrails); ADR-0020.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `guard.rollback.drop_threshold` (default 0.05 relative drop in
  the main key measure, limits 0.01 to 0.3), `guard.rollback.window_days`
  (default 7, limits 1 to 30).
* **Weight:** none (rule).
* **Tests:** a drop past the threshold in the window triggers a rollback to
  the stored version; the owner button rolls back at any time; a rollback is
  recorded in M5.7.
* **Verified:** 2026-12-02.

### M1.4 Update window flagging

* **Origin:** design record (ADR-0018, ADR-0020).
* **What it does:** Flags data that falls inside a Google core or spam update
  window so lift estimates and training exclude it. It never pauses placement
  or tuning. It reads update dates from the Google Search Status incidents
  feed, with manual entry as the fallback.
* **Sources:** ADR-0018; ADR-0020.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `guard.update.feed_enabled` (default on, values on and off),
  `guard.update.padding_days` (default 3, limits 0 to 14; flagging runs until the final update analysis of ADR-0020 item 7 completes).
* **Weight:** none (rule).
* **Tests:** a data point inside a window plus padding is flagged and left
  out of the lift estimate; placement still runs; with the feed down, manual
  entries still work.
* **Verified:** 2026-12-02.

### M1.5 Spike filter

* **Origin:** paper-inspired.
* **What it does:** Ignores pages whose traffic spiked far beyond their normal
  range, so a viral day does not look like link lift.
* **Sources:** Frank R. Hampel, "The influence curve and its role in robust
  estimation", *Journal of the American Statistical Association* 69(346),
  1974, pages 383 to 393
  ([DOI](https://doi.org/10.1080/01621459.1974.10482962)).
* **Clean-room note:** The published idea is to flag values that lie far from
  the median in units of the median absolute deviation. Meanders uses its own
  window and cut-off.
* **Settings:** `guard.spike.window_days` (default 28, limits 7 to 90),
  `guard.spike.mad_multiple` (default 5, limits 3 to 10).
* **Weight:** none (rule).
* **Tests:** a day at more than the multiple is flagged; a steady page is not;
  flagged days are excluded from M2.4 and M2.5.
* **Verified:** 2026-12-02.

### M1.6 Large-change notice

* **Origin:** design record (ADR-0020).
* **What it does:** Records and announces any large change to the owner after
  it happens, with a one-click rollback. It never blocks a change.
* **Sources:** ADR-0020.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `guard.notice.large_fraction` (default 0.3 of a setting's
  range or of a weight, limits 0.1 to 0.8).
* **Weight:** none (rule).
* **Tests:** a change above the limit appears in the notices with a rollback
  link; the change is applied without waiting.
* **Verified:** 2026-12-02.

### M1.7 Policy veto

* **Origin:** design record (brief content policy).
* **What it does:** Blocks any change that breaks a policy rule, such as the
  content policy in step 4 of the pipeline, the placement safety rules of L10,
  or the privacy rule of ADR-0019.
* **Sources:** the handoff brief (business rules); L10; ADR-0019.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `guard.policy.rule_set` (default "all rules in force"; the
  rules themselves live in the families that own them).
* **Weight:** none (rule).
* **Tests:** a change that would let L10 safety rules be skipped is blocked
  with the rule named; a change inside the rules passes.
* **Verified:** 2026-12-02.

### M1.8 Resource guard

* **Origin:** design record (brief memory budget, ADR-0023).
* **What it does:** Blocks or delays jobs that would push memory past the
  memory cap (`resources.cap_gb`, part 34), and keeps the heaviest jobs from
  running together.
* **Sources:** the handoff brief (memory budget); ADR-0023.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** the memory cap is owned by part 34 as `resources.cap_gb` and
  is not restated here; `guard.resource.headroom_fraction` (default 0.1,
  limits 0.02 to 0.3).
* **Weight:** none (rule).
* **Tests:** a job whose estimate exceeds the free memory minus the headroom
  is delayed and logged; a smaller job starts.
* **Verified:** 2026-12-02.

### M1.9 Data freshness guard

* **Origin:** design record (C18.10, ADR-0018).
* **What it does:** Blocks or delays decisions that use data still inside the
  reporting lag window. The window is a setting per source, with the default 3 days for
  Search Console and 2 days for GA4 (confirmed by the owner in ADR-0041). The sources
  report data about 3 days back (Search Console) and 1 to 2 days back (GA4).
  Data inside the window is marked provisional.
* **Sources:** C18.10; ADR-0018.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `guard.fresh.gsc_lag_days` (owned by part 9) and
  `guard.fresh.ga4_lag_days` (owned by part 5), both indexed in part 27
  (ADR-0090).
* **Weight:** none (rule).
* **Tests:** a decision using yesterday's Search Console data is delayed; the
  same decision with data older than the lag passes; the Search Console lag
  cannot be set below 3.
* **Verified:** 2026-12-02.

### M1.10 Owner safety switch

* **Origin:** design record (ADR-0017).
* **What it does:** Lets only the owner switch off a method, a family or a
  meta-algorithm, and only for safety. The tuner and every agent can never
  switch anything off. A switched-off item shows in the dashboard and in M5.10
  until the owner switches it back on.
* **Sources:** ADR-0017; ADR-0020.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `guard.switch.require_reason` (default on, values on and off).
* **Weight:** none (rule).
* **Tests:** a request from an agent or from M3 or M4 to switch off is
  rejected and logged; an owner request is applied and shown; switching back
  on restores the previous weights.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m1.<number>` (for example
  `methods.m1.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed. M1.1 and
  M1.10 can be built first because every other meta-algorithm reads them.
* **Telemetry:** each method reports the number of checks, the duration (p50
  and p95), and the number of vetoes, clamps, rollbacks and notices raised.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Rollback threshold.** Is a relative drop of 5 percent in the main key
   measure over 7 days the right trigger? Recommendation: start there and let
   the owner change it.
2. **Large-change size.** Is 30 percent of a setting's range the right limit
   for a notice? Recommendation: start there, because a notice never blocks.
3. **Resource guard cap.** Should the cap follow the actual host memory?
   Recommendation: keep 13 GB as the default and let the owner raise it.
