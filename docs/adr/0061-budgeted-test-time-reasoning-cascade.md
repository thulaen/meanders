# ADR-0061: Budgeted test-time reasoning cascade

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), confirmed on 2026-12-02.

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
2. **Memory and context sizing (ADR-0034):** Peak ephemeral worker budget
   <= 3.0 GB for a small quantized local reasoning model (within the 13 GB host
   cap; zero always-on RAM; scheduled sequentially with other heavy overnight
   models). Context window `n_ctx` is sized explicitly (`6144` or `8192`) with
   `Q8_0` KV-cache quantization in `llama.cpp` to hold bounded thread excerpts
   plus full thinking trace and verdict without overflow while staying strictly
   <= 3.0 GB.
3. **Completion-first token budget, soft-landing, and GBNF finalizer:**
   - Only hard-tail items (multi-label conformal sets from ADR-0046 or scores
     within the configured ambiguity band) are routed to the reasoning model.
   - Instead of a hard mid-thought cutoff, the per-item budget splits into
     `ranking.cascade.max_thinking_tokens` (default `2048`, tunable up to
     `4096`) and `ranking.cascade.verdict_reserve_tokens` (default `512`,
     reserved exclusively for the structured verdict and concise rationale).
   - `llama.cpp` uses native `--reasoning-budget` / `--reasoning-budget-message`
     and repetition/DRY loop guards so approaching the thinking cap cleanly
     closes `</think>` and transitions into the verdict.
   - Final verdicts are constrained by `llama.cpp` GBNF / JSON Schema grammar.
     If thinking still exhausts `max_thinking_tokens` before a complete
     verdict, an immediate deterministic **Finalizer Pass** (thinking disabled,
     GBNF JSON Schema enforced) runs over the accumulated trace to emit a
     complete, valid verdict. Fallback to the base calibrated ranker is
     reserved strictly for unrecoverable worker/process crashes after bounded
     retries — never for normal reasoning-length exhaustion.
   - Run limits (`ranking.cascade.max_items_per_run`, default `100`, plus the
     overnight wall-clock budget) are checked strictly **before** starting the
     next item; once started, an item always runs to a finished verdict, while
     remaining queued items persist in PostgreSQL for the next run.
   - Every trace logs routing decision, reason, token counts, latency, and
     completion mode (`natural_finish`, `soft_landing_verdict`, or
     `finalizer_pass`), tracking natural completion rate (target >= 95%).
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
* Completion-first split budget (`max_thinking_tokens = 2048`,
  `verdict_reserve_tokens = 512`), GBNF finalizer pass, `Q8_0` KV-cache
  context sizing, between-item run boundaries (`max_items_per_run = 100`), and
  completion-mode telemetry confirmed by owner on 2026-12-02. Open questions:
  none.
