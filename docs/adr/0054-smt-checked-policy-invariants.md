# ADR-0054: SMT-checked policy invariants in the policy engine

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 11 (`docs/spec/11-mcp-toolkit-and-policy.md`) defines the policy engine
that gates actions before Temporal schedules them. Imperative per-rule checks
can miss cross-action interactions — such as cyclic link chains, cumulative
budget overruns across a batch plan, or conflicting site-policy constraints.
Formal SMT verification before scheduling proves global plan invariants.

## Decision

Add **SMT-checked policy invariants** to the `policy` engine in part 11
(`docs/spec/11-mcp-toolkit-and-policy.md`) and its traceability matrix
(`docs/traceability/11-mcp-toolkit-and-policy.md`, `REQ-11-070` and
`REQ-11-071`):

1. **Solver choice and licence (ADR-0021):** Use **Z3** (MIT license,
   GPL-3.0-or-later compatible per ADR-0019/ADR-0021), invoked via an isolated
   worker process (never loading native C++ JNI libraries into the core Spring
   Boot web JVM, preserving part 3 process isolation and ADR-0034's 13 GB cap).
2. **Proved invariants before Temporal scheduling:** Every multi-step execution
   plan submitted to Temporal must be formally proved:
   - *Acyclic:* no circular link or dependency cycles.
   - *Within budget:* cumulative API quota, crawl, and edit counts stay within
     configured site and global ceilings.
   - *Policy-compliant:* no action violates active site rules, quiet windows, or
     forbidden target constraints.
3. **Fail-closed timeout:** Verification runs with a strict per-plan timeout
   (`policy.smt.timeout_ms`, default `2000`). If the solver returns `UNSAT` or
   times out (`UNKNOWN`), the plan is rejected with a minimal unsat-core
   explanation and never scheduled in Temporal.
4. **Module ownership and feature flag:** Owned by the `policy` module (no new
   module); gated by OpenFeature flag `policy.smt_invariants` (ADR-0028), off
   by default until phase 2.

## Alternatives considered

* **Hand-written imperative validators only:** Hard to prove global
  cross-action invariants as policy rules grow.
* **Loading Z3 native JNI directly in the core web JVM:** Rejected; a native
  segfault would crash the core application (part 3).

## Consequences

* Guarantees every scheduled plan is acyclic, within budget, and compliant,
  with human-readable unsat-core diagnostics on rejection.
* Amends `docs/spec/11-mcp-toolkit-and-policy.md` and
  `docs/traceability/11-mcp-toolkit-and-policy.md`.
* Open question: Should the default per-plan SMT verification timeout be
  `2000` ms (`policy.smt.timeout_ms = 2000`) with fail-closed rejection on
  timeout (proposed: yes, `2000` ms fail-closed; owner to confirm on ADR
  acceptance)?
