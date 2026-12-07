# ADR-0076: One balanced profile, the 0.6-billion-parameter reranker only, and the app heap rule

Status: Accepted (heavy worker modes and expanded-host scaling amended in part by ADR-0087; LGTM budget reallocation amended by ADR-0093)
Date: 2026-12-02
Decided by: Owner (thulaen), who answered the Phase 0 questions on 2026-12-02.
Drafted by an agent.

## Context

The brief and part 4 define an overnight 4-billion-parameter reranker (3.0 GB) and other Compose
profiles. The always-on limits sum to 12.75 GB of the 13 GB cap, so a heavy job
cannot fit beside them. Three accepted ADRs (0060, 0063, 0066) add about
294 MB of online heap inside the 1.0 GB app heap (150, 80 and 64 MB), and no
document sums them. ADR-0064 adds 64 MB of overhead in the model container, not
in the app.

## Decision

1. **One resource profile, `balanced`.** There is no Ultra or Safe resource
   profile. `balanced` is built so the stack never runs out of memory and never
   crashes: ADR-0055's degradation ladder (L0 to L4) runs inside it, the budget
   is proven by arithmetic (part 34), and the JVM flags of ADR-0044 stay. The
   word "Ultra" in part 8 means a tuning preset and is renamed `max search
   budget` there. OpenEvolve's "Ultra" (ADR-0111) is a different term.
2. **Strict arithmetic.** The sum of always-on limits, the largest allowed job
   and the headroom is at most 13 GB, proven in part 34. Always-on limits are
   cut by about 1.5 GB (the day job ceiling of 1.5 GB and a headroom of 0.25 GB,
   see ADR-0078). Part 34 proposes which services give it up, and the
   owner approves the table.
3. **The 4-billion-parameter reranker is removed.** `rerank-4b`, the `overnight` profile, the
   brief's 4-billion-parameter item and technique 27 of part 6 (distillation, GPU only) are removed.
   Qwen3 0.6-billion-parameter reranker is the reranker. A future GPU worker would need a new
   ADR.
4. **App heap rule.** The app heap stays 1.0 GB for web, MCP, scheduling and
   caches. GraphRAG (ADR-0060), the plan verifier (ADR-0063) and episodic lookups
   (ADR-0066) run on the worker behind a small
   interface. This amends the "inside the app" wording of those three ADRs. LoRA serving
   (ADR-0064) stays in the model container and is not changed.

## Alternatives considered

* Keep Ultra and Safe profiles: rejected by the owner.
* Raise the app limit: needs more cuts elsewhere, rejected by the owner.

## Consequences

* Parts 4, 6, 8 and 23 and the brief lose the 4-billion-parameter and overnight references.
  The brief's "Ultra profile" wording is renamed the same way as in part 8.
* ADR-0023 (item 2, optional profiles), ADR-0055 and ADR-0060, 0063 and 0066
  get "Superseded in part by ADR-0076" status notes (ADR-0074 item 5). Their
  text stays.
* Part 34 (planned) holds the table and the proof. Other parts cite it.
