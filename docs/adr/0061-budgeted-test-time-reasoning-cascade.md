# ADR-0061: Budgeted test-time reasoning cascade

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 8 (`docs/spec/08-ranking-learning-evaluation.md`) scores link suggestions,
duplicate verdicts, and cannibalization pairs using fast first-pass rankers and
conformal prediction sets (ADR-0046). Most items are resolved with high
confidence, but the hard tail — ambiguous multi-label conformal sets,
borderline cannibalization pairs, and contested link choices — benefits from
deeper step-by-step reasoning that would be too slow to run on every item.

## Decision

Add a **budgeted test-time reasoning cascade** to part 8
(`docs/spec/08-ranking-learning-evaluation.md`) and its traceability matrix
(`docs/traceability/08-ranking-learning-evaluation.md`, `REQ-08-075` and
`REQ-08-076`):

1. **Owning module and lane:** Owned by `ranking` (no new module). Confidence
   routing executes in the **overnight** (or optional GPU worker) batch lane
   inside the isolated model/worker container — never blocking real-time
   composer duplicate checks or running inside the core Spring Boot web JVM.
2. **Memory estimate (ADR-0034):** Peak ephemeral worker budget <= 3.0 GB for
   a small quantized local reasoning model (within the 13 GB host cap; zero
   always-on RAM; scheduled sequentially with other heavy overnight models).
3. **Confidence routing and compute budget:** Only hard-tail items (multi-label
   conformal sets from ADR-0046 or scores within the configured ambiguity band)
   are routed to the local reasoning model. Each routed item is bounded by a
   strict per-item token/latency compute budget
   (`ranking.cascade.max_tokens_per_item`, default `512`;
   `ranking.cascade.max_items_per_run`, default `100`). Every routing decision,
   reason, token count, and latency is logged for audit and cost-benefit
   tracking.
4. **Flag, kill switch, and rollback:** Gated during rollout by OpenFeature
   flag `ranking.reasoning_cascade` (ADR-0028, off by default); once shipped,
   the permanent kill switch lives in dashboard M1.10 (ADR-0028). Disabling it
   routes 100% of items through the standard calibrated ranker with zero schema
   disruption.
5. **Evaluation evidence plan:** Evaluated on the hard-tail slice of the
   labeled evaluation set; enabled only when paired bootstrap gain over the
   base ranker is statistically significant within the compute budget.
6. **Data stored and retention:** Routing decision logs and reasoning traces
   stored in the `ranking` schema in PostgreSQL, retained for 90 days
   (`ranking.cascade.trace_retention_days`, default `90`).
7. **Licence check (ADR-0021):** Uses an Apache-2.0 / MIT small local reasoning
   model (e.g., Qwen3 / DeepSeek-R1-Distill Apache-2.0/MIT weights via
   llama.cpp MIT) verified from primary sources before first use per ADR-0021.

## Alternatives considered

* **Running the reasoning model on every candidate:** Exceeds overnight time
  and memory budgets with negligible gain on easy items.
* **Calling a hosted cloud reasoning API:** Violates the home-network privacy
  rule (part 13, ADR-0019).

## Consequences

* Concentrates local reasoning compute strictly on ambiguous hard-tail items
  with full routing auditability and hard per-item caps.
* Amends `docs/spec/08-ranking-learning-evaluation.md` and
  `docs/traceability/08-ranking-learning-evaluation.md`.
* Open question: Should the default per-item reasoning budget be `512` tokens
  and `100` items per overnight run (`ranking.cascade.max_tokens_per_item = 512`,
  `ranking.cascade.max_items_per_run = 100`) (proposed: yes, to cap overnight
  compute deterministically; owner to confirm on ADR acceptance)?
