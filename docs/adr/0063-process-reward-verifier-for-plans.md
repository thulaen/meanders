# ADR-0063: Process reward verifier for multi-step plans

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

ADR-0054 proves hard symbolic invariants (acyclicity, budgets, and policy
compliance) over multi-step plans using Z3, while ADR-0058 adds MCTS planning.
However, a plan can be symbolically valid yet still contain a semantically poor
intermediate step (e.g., an awkward anchor choice or a premature thread merge)
that the owner would reject. A learned process reward verifier (PRV) scoring
each individual plan step and hybridized with the SMT policy layer catches bad
steps mid-plan before Temporal executes them.

## Decision

Add a **process reward verifier (PRV) for plans** to part 11
(`docs/spec/11-mcp-toolkit-and-policy.md`) and its traceability matrix
(`docs/traceability/11-mcp-toolkit-and-policy.md`, `REQ-11-074` and
`REQ-11-075`):

1. **Owning module and lane:** Owned by `policy` (no new module). Training runs
   in the **overnight** (or optional GPU worker) lane inside the ephemeral
   worker; step-level scoring runs **online** during plan validation before
   Temporal scheduling.
2. **Memory estimate (ADR-0034):** Overnight training <= 1.0 GB ephemeral RAM
   in the isolated worker; online step scoring <= 80 MB incremental heap inside
   the core JVM using pure-Java tree evaluation and Hipparchus calibration (no
   native JNI loaded into the core JVM).
3. **Hybrid verification with SMT (ADR-0054):**
   - Hard symbolic invariants remain strictly owned by Z3 (ADR-0054); the PRV
     never overrides an `UNSAT` or `UNKNOWN` SMT verdict.
   - For symbolically valid plans, the PRV scores each step `t` in `[0, 1]`
     using accepted/rejected plan history. Any step scoring below
     `policy.prv.min_step_score` (default `0.40`) halts plan admission and
     surfaces the flagged step and feature explanation to the owner.
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `policy.process_reward_verifier` (ADR-0028, off by default); once
   shipped, the permanent kill switch lives in dashboard M1.10 (ADR-0028).
   Disabling it reverts plan validation to pure SMT + imperative policy checks;
   previous PRV weights remain pinned in the model registry for instant
   rollback.
5. **Evaluation evidence plan:** Trained on historical accepted and rejected
   plan steps; enabled only when PRV catches rejected steps on a held-out
   temporal split with paired bootstrap lift in owner-acceptance precision.
6. **Data stored and retention:** Step-level scores, feature explanations, and
   training labels stored in the `policy` schema in PostgreSQL, retained for
   365 days.
7. **Licence check (ADR-0021):** Training uses verified Apache-2.0 XGBoost4J
   strictly inside the isolated overnight worker (never in-JVM JNI per
   ADR-0021); online scoring uses pure-Java tree evaluation and verified
   Apache-2.0 Hipparchus (ADR-0021, ADR-0025). No new third-party runtime
   licence required.

## Alternatives considered

* **Outcome-only plan scoring:** Cannot localize which intermediate step caused
  a plan failure.
* **Replacing SMT with a learned verifier:** Rejected; learned models cannot
  provide hard mathematical guarantees for budgets or acyclicity.

## Consequences

* Hybridizes symbolic Z3 proofs with learned step-level quality verification to
  catch bad steps mid-plan before Temporal scheduling.
* Amends `docs/spec/11-mcp-toolkit-and-policy.md` and
  `docs/traceability/11-mcp-toolkit-and-policy.md`.
* Open question: Should the default step-rejection threshold be `0.40`
  (`policy.prv.min_step_score = 0.40`) (proposed: yes, `0.40` to flag clearly
  weak steps without over-blocking novel valid plans; owner to confirm on ADR
  acceptance)?
