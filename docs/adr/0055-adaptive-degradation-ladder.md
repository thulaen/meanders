# ADR-0055: Adaptive degradation ladder under the 13 GB memory cap

Status: Accepted (profile wording superseded in part by ADR-0076 and ADR-0078; trigger aligned by ADR-0087)
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

## Context

ADR-0034 fixes the primary host memory ceiling at 13 GB, and ADR-0044 adds
anti-OOM JVM flags and cgroup v2 `oom_score_adj` tiers. However, reacting only
when the kernel OOM-killer fires is abrupt and opaque. Meanders needs an
explicit, ordered degradation ladder that sheds non-critical quality stages
proactively under memory pressure while showing the active step and its reason
on the dashboard.

## Decision

Add an **adaptive degradation ladder** to part 14
(`docs/spec/14-reliability-and-operations.md`) and its traceability matrix
(`docs/traceability/14-reliability-and-operations.md`, `REQ-14-078` and
`REQ-14-079`):

1. **Five explicit quality steps (L0–L4):** Driven by cgroup memory utilization
   with the 10-minute recovery hysteresis window from ADR-0044:
   - `L0_FULL` (< 75% of 13 GB): all scheduled lanes and optional rerankers
     active.
   - `L1_DEFER_OVERNIGHT` (>= 75%): pause overnight batch discovery, KG
     embeddings, and offline rerankers; real-time composer checks unaffected.
   - `L2_REDUCE_CANDIDATES` (>= 82%): halve candidate retrieval fan-out and
     skip optional asymmetric sparse/rerank passes; doc-only sparse + dense
     remains active.
   - `L3_READ_ONLY_CORE` (>= 88%): pause all non-essential background jobs;
     serve only composer duplicate checks and dashboard reads.
   - `L4_EMERGENCY_SHED` (>= 93%): shed all ephemeral workers immediately and
     hold PostgreSQL + core web JVM alive until memory drops below 75% for the
     hysteresis window.
2. **Dashboard and MCP visibility:** The current ladder step (`L0`–`L4`),
   triggering metric, timestamp, and reason are displayed prominently in the
   dashboard health banner and exposed via the health MCP tool, with every
   transition recorded as an audit event.
3. **Module ownership:** Owned by the `scheduler` / operations reliability loop
   (no new module); thresholds are configurable settings
   (`reliability.degradation.thresholds_pct`).

## Alternatives considered

* **Relying solely on kernel OOM-killer:** Causes abrupt worker deaths without
  graceful checkpoint flushing or operator visibility.
* **Static hard-disabled features:** Wastes available capacity during normal
  operation.

## Consequences

* Prevents OOM-killer churn under the 13 GB cap while keeping composer-time
  checks responsive and giving the owner transparent status on the dashboard.
* Amends `docs/spec/14-reliability-and-operations.md` and
  `docs/traceability/14-reliability-and-operations.md`.
* Default step-up thresholds are `reliability.degradation.thresholds_pct = [75, 82, 88, 93]`
  (confirmed by owner on 2026-12-02). Open questions: none.
