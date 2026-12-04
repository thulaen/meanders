# Family M5: governance

Status: Approved by the owner on 2026-12-03 (ADR-0029, ADR-0073, ADR-0091)
Part of: [method catalog](README.md),
[Appendix A](../spec/appendix-a-patent-research.md)
Verified: 2026-12-03

## Purpose

M5 orders and times the other meta-algorithms: priorities, cooldowns,
conflicts and reporting. It gates the timing and order of actions from M2 to
M4 and extended families M6 to M20. It can pause an action or report one
(conflict records, balance reports), but it never changes the content or
direction of a decision. M1 actions are exempt from M5 cooldowns and
scheduling, so a rollback or the owner safety switch never waits (Appendix A).

Under ADR-0091, while weighted methods in M2 to M4 and all extended families
M6 to M20 carry bounded autopilot weights, M5 remains strictly a pure timing
and audit rule family with no weight table (`none (rule)`): no weight can ever
bypass cooldowns, conflict records, or reproducibility logging. All ten
methods are design records. They come from Appendix A, the brief and ADR-0020
(fully automatic, no owner approval gate, no freezes), so no paper is cited
and no clean-room rule applies.

## What M5 may not do

* M5 never changes what a decision says. It only decides when it runs, in
  what order, and what is reported.
* M5 never waits for an answer from the owner (ADR-0020). A conflict is
  recorded and settled by M5.9 on its own.
* M5 never switches a method, a family or a meta-algorithm off. Only the owner
  can, for safety, through M1.10 (ADR-0017).
* M5 cannot delay an M1 action.

## Methods

### M5.1 Priority arbitration

* **Origin:** design record (Appendix A).
* **What it does:** Orders meta-algorithms by layer, priority, and a strict
  intra-cycle DAG spanning all 20 meta families (`M1`–`M20`) across Part 7's
  five typed Java SPI roles (`DiagnosticGuard`, `EvidenceEvaluator`,
  `SolverSubroutine`, `ProposalGenerator`, `AllocationPolicy`; Gap 244 /
  ADR-0097):
  1. `M1` hard guardrails (`DiagnosticGuard`, always first, un-overridable).
  2. Data-hygiene & spectral preprocessing (`M12`, `M13`, `M14`, `M15`, `M19`
     via `DiagnosticGuard` / `SolverSubroutine`: drift, changepoints, survival,
     tail-risk, covariance shrinkage, and `M19.6` correlation clusters).
  3. Statistical & causal evidence (`M2`, `M6`, `M8`, `M9`, `M10`:
     `EvidenceEvaluator` ensemble).
  4. Constrained optimization & proposals (`M3`, `M11`, `M16`, `M17`, `M20`
     using `SolverSubroutine` + `ProposalGenerator`) and traffic allocation
     (`M4`, `M7`, `M18` via `AllocationPolicy`) as peers arbitrated by
     `gov.priority.tie_rule`.
  5. `M5` conflict resolution, reporting, and reproducibility recording.
* **Sources:** Appendix A (M5.1 scope row); the layer table of Appendix A;
  Part 7 (`ADR-0091`, `ADR-0097` Gap 244).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.priority.order` (default
  "M1,M12-M15+M19,M2+M6+M8-M10,M3+M11+M16-M17+M20=M4+M7+M18,M5"; M1 may not be
  moved from first place), `gov.priority.tie_rule` (default "oldest first",
  values "oldest first" and "smallest change first").
* **Weight:** none (rule).
* **Tests:** with work from every layer and extended family (`M6`–`M20`), the
  intra-cycle DAG runs strictly in topological order; M1 is always first; equal
  peers run oldest first.
* **Verified:** 2026-12-04.

### M5.2 Cooldown manager

* **Origin:** design record (Appendix A).
* **What it does:** Enforces a minimum time between changes to the same
  setting and between runs of the same meta-algorithm, so one change can show
  its effect before the next. M1 actions are exempt.
* **Sources:** Appendix A (M5.2 scope row).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.cooldown.setting_days` (default 7, limits 1 to 60),
  `gov.cooldown.meta_hours` (default 24, limits 1 to 336).
* **Weight:** none (rule).
* **Tests:** a second change to the same setting inside the cooldown is
  delayed; an M1 rollback inside the cooldown is not delayed.
* **Verified:** 2026-12-02.

### M5.3 Conflict detector

* **Origin:** design record (Appendix A).
* **What it does:** Finds two proposed changes that target the same setting
  or the same configuration in one cycle, and sends them to M5.9.
* **Sources:** Appendix A (M5.3 scope row).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.conflict.scope` (default "same setting or same
  configuration", values "same setting" and "same setting or same
  configuration").
* **Weight:** none (rule).
* **Tests:** two proposals for one setting are flagged; two for different
  settings pass; a flagged pair is passed to M5.9.
* **Verified:** 2026-12-02.

### M5.4 Change scheduler

* **Origin:** design record (Appendix A, brief).
* **What it does:** Schedules the cycles (offline tuning weekly by default) and
  avoids busy hours, using the resource view of M1.8, and enforces per-family
  nightly `Heavy-JVM` CPU/wall-clock budgets (`gov.schedule.family_budget_sec`)
  across `L21`–`L30` and `M6`–`M20` so no heavy matrix or graph job can starve
  subsequent families inside the quiet window (Gap 260 / ADR-0097). The
  scheduling uses the workflow engine named in ADR-0023.
* **Sources:** Appendix A (M5.4 scope row); the handoff brief (autotuner);
  ADR-0023; ADR-0097 (Gap 260).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.schedule.tuning_cron` (default weekly, owner-local night
  hours), `gov.schedule.busy_hours` (default taken from observed load, limits:
  at most 12 hours a day), `gov.schedule.family_budget_sec` (default 300,
  limits 30 to 1800).
* **Weight:** none (rule).
* **Tests:** a cycle due in a busy hour starts at the next quiet hour; a
  missed run is run once, not repeated; a family exceeding
  `gov.schedule.family_budget_sec` checkpoints cleanly without starving other
  families.
* **Verified:** 2026-12-04.

### M5.5 Explanation writer

* **Origin:** design record (Appendix A).
* **What it does:** Produces a plain-language "why this changed" note for
  every tuned version, listing the settings that moved, the evidence (M2), the
  limits that applied (M1) and the expected effect. It follows the same
  truthfulness rule as L20.10, and never contains private details (ADR-0019).
* **Sources:** Appendix A (M5.5 scope row); L20.10; ADR-0019.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.explain.detail` (default "summary", values "summary" and
  "full"), `gov.explain.language` (default taken from the dashboard locale).
* **Weight:** none (rule).
* **Tests:** every tuned version has a note; each listed change matches the
  recorded change; a note never contains a blocklisted name.
* **Verified:** 2026-12-02.

### M5.6 Registry recorder

* **Origin:** design record (Appendix A, brief model registry).
* **What it does:** Writes every tuned version to the model registry with its
  settings, its scores and its ranking-policy version, and records the policy
  version in effect for every list shown, so L18.8 can use it later.
* **Sources:** Appendix A (M5.6 scope row); the handoff brief (model
  registry); L18.8.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.registry.keep_versions` (default 50, limits 5 to 1,000).
* **Weight:** none (rule).
* **Tests:** a tuned version appears in the registry with its score and policy
  version; a shown list carries the policy version; old versions beyond the
  keep limit are archived, not lost.
* **Verified:** 2026-12-02.

### M5.7 Reproducibility recorder

* **Origin:** design record (Appendix A).
* **What it does:** Stores the seeds, data snapshots and settings versions
  needed to repeat any tuning run, so a result can be reproduced later. M5.6
  records the tuned version and M5.7 records what is needed to reproduce it.
* **Sources:** Appendix A (M5.7 scope row).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** none of its own. Snapshots follow the retention rule of ADR-0020
  item 5: computed features and history are kept forever, and full crawled
  page text is kept for 90 days, then reduced to a hash and diffs.
* **Weight:** none (rule).
* **Tests:** a stored run replays to the same result with the same seed;
  page text older than 90 days is reduced to a hash and diffs, and nothing else expires.
* **Verified:** 2026-12-02.

### M5.8 Impact reporter

* **Origin:** design record (Appendix A).
* **What it does:** Reports the effects of changes on the owner's key
  measures after the measurement window, using the estimates from M2 and the
  measures from C18. The report says "provisional" while data is inside the
  lag window (M1.9).
* **Sources:** Appendix A (M5.8 scope row); C18; M2.
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.report.cadence` (default weekly, values weekly and
  monthly), `gov.report.measures` (default "clicks,impressions,accept rate").
* **Weight:** none (rule).
* **Tests:** a report lists each change with its estimate and interval;
  data inside the lag window is marked provisional.
* **Verified:** 2026-12-02.

### M5.9 Conflict handler

* **Origin:** design record (ADR-0020).
* **What it does:** When evidence conflicts, keeps the current champion and
  settings, records the conflict and tells the owner. It never waits for an
  answer.
* **Sources:** ADR-0020; Appendix A (M5.9 scope row).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.conflict.retry_cycles` (default 2, limits 1 to 10).
* **Weight:** none (rule).
* **Tests:** a conflict leaves the champion unchanged, writes a record and
  sends a notice; the conflict is retried after the set number of cycles.
* **Verified:** 2026-12-02.

### M5.10 Balance monitor

* **Origin:** design record (ADR-0017).
* **What it does:** Reports every method weight against its floor, ceiling and
  share cap, and flags weights that sit at a limit for a long time. It never
  switches a method off.
* **Sources:** ADR-0017; Appendix A (M5.10 scope row).
* **Clean-room note:** Not applicable. This is the owner's own design.
* **Settings:** `gov.balance.stuck_cycles` (default 4, limits 2 to 52).
* **Weight:** none (rule).
* **Tests:** a weight at its ceiling for the set number of cycles is flagged;
  a flagged weight is reported and left as it is.
* **Verified:** 2026-12-02.

## Feature flags and telemetry

Every method has a feature flag and telemetry. They are the same for all
methods in the family, so they are stated once here.

* **Feature flag:** named `methods.m5.<number>` (for example
  `methods.m5.1`). It exists only while the method is not built, and it
  defaults to off. After the method is built, the flag is removed.
* **Telemetry:** each method reports the number of runs, the duration (p50 and
  p95), the number of delayed actions, conflicts and reports, and the age of
  the last report.

## Decisions on the open questions

Closed by ADR-0073 on 2026-12-02: the owner accepted every recommendation
below. Items marked as closed keep their earlier ADR.

1. **Cooldowns.** Are seven days per setting and 24 hours per meta-algorithm
   the right defaults? Recommendation: start there, because a weekly search
   (M3.1) needs at least a week to show an effect.
2. **Report cadence.** Is a weekly impact report enough? Recommendation: yes,
   with a monthly summary of weights from M5.10.
3. **Policy version per list.** Is recording the policy version for every
   list shown acceptable for storage? Recommendation: yes, it is a small
   identifier per list and L18.8 needs it.
