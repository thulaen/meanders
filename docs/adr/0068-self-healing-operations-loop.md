# ADR-0068: Self-healing operations loop with Temporal repair playbooks

Status: Accepted (amended in part by ADR-0087 — scheduled execution in `operations`; amended in part by ADR-0094 — autonomous execution with SMT and M1.10 guards)
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

## Context

Part 23 (`docs/spec/23-aegis-and-quality-loop.md`) defines Aegis defect
classification and the weekend quality run, while ADR-0044 adds startup
recovery and reconciliation. Recurring operational defect classes — such as
stale index shards, expired worker leases, or stuck checkpoint queues — still
require manual runbook execution. Connecting Aegis defect classes to
deterministic Temporal repair playbooks with owner approval gates and
post-repair verification closes the loop safely.

## Decision

Add a **self-healing operations loop** extending the weekend run of part 23
(`docs/spec/23-aegis-and-quality-loop.md`) and its traceability matrix
(`docs/traceability/23-aegis-and-quality-loop.md`, `REQ-23-076` and
`REQ-23-077`):

1. **Owning module and lane:** Owned by `aegis` (no new module), orchestrating
   repair workflows via Temporal in the **overnight / weekend** maintenance
   lane (never competing with real-time composer checks).
2. **Memory estimate (ADR-0034):** <= 128 MB incremental heap for Temporal
   playbook orchestration (reuses existing Temporal + PostgreSQL containers;
   zero new always-on containers; within the 13 GB host cap).
3. **Defect-class playbooks, approval gates, and post-repair verification:**
   - Each supported Aegis defect class maps to a versioned, idempotent Temporal
     repair playbook (e.g., index reconciliation, dead-letter replay, stale
     lease cleanup).
   - Playbooks classified as `Safe` and idempotent may run during the weekend
     maintenance window with full audit logging; any playbook that mutates
     data, restarts core services, or carries `Dangerous` classification
     requires an explicit **owner approval gate** via the dashboard or MCP
     before execution and passes SMT policy checks (ADR-0054).
   - Every executed playbook runs a mandatory **post-repair verification**
     activity and records the outcome (repaired, verified, or escalated) back
     into Aegis episodic memory (ADR-0066). Failed verification triggers
     automatic rollback and alerts the owner.
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `aegis.self_healing_loop` (ADR-0028, off by default); once shipped, the
   permanent kill switch lives in dashboard M1.10 (ADR-0028). Disabling it
   halts automatic playbook dispatch immediately while preserving manual
   runbook execution; Temporal checkpoints allow step-level rollback.
5. **Evaluation evidence plan:** Tested in Tier 4 fault-injection drills
   (ADR-0044 `REQ-14-075`), verifying automated detection, approval gating,
   repair, and post-repair verification.
6. **Data stored and retention:** Playbook execution logs, approval records,
   and verification reports stored in the `aegis` schema in PostgreSQL,
   retained for 365 days (`aegis.healing.audit_retention_days`, default `365`).
7. **Licence check (ADR-0021):** Uses existing approved Temporal (MIT) and
   Java 25 stack; no new third-party runtime dependency or licence required.

## Alternatives considered

* **Unattended autonomous restarts without approval gates:** Risks masking
  root causes or causing restart loops on a single-host deployment.
* **Manual-only runbooks forever:** Leaves routine, idempotent operational
  drift unaddressed between manual checks.

## Consequences

* Extends part 23's weekend loop into an auditable, approval-gated self-healing
  operations loop with mandatory post-repair verification.
* Amends `docs/spec/23-aegis-and-quality-loop.md` and
  `docs/traceability/23-aegis-and-quality-loop.md`.
* Approval policy (`Safe` idempotent playbooks auto-run on weekend; all
  state-mutating or service-restarting playbooks require explicit owner
  approval) confirmed by owner on 2026-12-02. Open questions: none.
