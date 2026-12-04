# ADR-0030: Aegis, the defect and lessons system

Status: Accepted (amended in part by ADR-0100: global zero-exception commit, push, and release blocking on heavy-run failures and flagged findings)
Date: 2026-12-02
Decided by: Owner (thulaen). The design details were drafted by an agent.

## Context

The owner wants every defect found by a quality gate, a review, a scan, an
alert or an error to be recorded, fixed and learned from, so agents do not
repeat mistakes. The owner named the system Aegis (inspired by Google's
internal issue tracker, not a copy of it). It must be powered by Kafka and
OpenSearch, hard-block faulty work, and act as the agents' coding harness.

## Decision

1. **Name and role.** Aegis is the system of record for defects, failures,
   review findings, fixes and lessons learned. Part 23 specifies it.
2. **Runs on the Dell.** It reuses the Dell's Kafka and OpenSearch with its own
   topics and indexes, plus a small Spring service. It is development tooling,
   separate from the Meanders product modules, so a product outage does not
   stop agents from reading lessons.
3. **Outside the repository.** Aegis data stays out of the public repository
   (ADR-0019). Anything copied to GitHub Issues (ADR-0016) passes a redaction
   step first. Aegis is the system of record and GitHub Issues is a redacted
   mirror.
4. **Hard block, with an escape.** Open P0 and P1 issues in the area being
   changed block commit, push and release. P2 and lower never block. The owner
   can override a block, and every override is logged with a reason. If Aegis is
   unreachable, hooks use a local cache and block only for known open P0 issues.
5. **Sources.** Quality gates, the nine reviews, SpotBugs and other scanners,
   Grafana alerts, OpenTelemetry errors, vulnerability feeds and agent reports.
6. **Lessons.** Fixed defects store the reason, the fix and the lesson. Agents
   query Aegis before work. Recurring lessons are promoted into mechanical
   rules (ArchUnit, lint, tests).

## Alternatives considered

* GitHub Issues only: public, no structured retrieval, and it cannot hold
  private details.
* A Python tracker such as GlitchTip: rejected (no Python, ADR-0034).
* Running Aegis inside the Meanders application: couples the harness to the
  product it checks.

## Consequences

* The Dell's Kafka and OpenSearch carry extra load (ADR-0034 adjusts the budget).
* Hooks need a small change to call Aegis. Hook edits need the owner's approval
  and follow ADR-0031.
