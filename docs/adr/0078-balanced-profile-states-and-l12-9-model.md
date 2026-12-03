# ADR-0078: Balanced profile states and the L12.9 model

Status: Accepted (job ceiling corrected to 3.0 GB and weekend suites in ADR-0079; heavy worker modes amended in part by ADR-0087; 24/7 Loki/Tempo amended by ADR-0093)
Date: 2026-12-02
Decided by: Owner (thulaen), who answered the Phase 0 questions on 2026-12-02:
heavy-window pause, keep the weekend run's reduced mode as a named state, and
use the ADR-0061 model for L12.9. Drafted by an agent.

## Context

ADR-0076 sets one `balanced` profile with a strict memory proof. The owner then set
the day job ceiling to 1.5 GB (answer of 2026-12-02), with a headroom of 0.25 GB. Accepted ADRs give overnight jobs more than that: GraphRAG summaries
2.5 GB (ADR-0060), synthetic cold start 2.5 GB (ADR-0065), the reasoning cascade
3.0 GB (ADR-0061), LoRA training 3.5 GB (ADR-0064) and MCTS 1.2 GB (ADR-0058).
Part 23 defines a "reduced product mode" for the weekend run with its own
numbers (essential services 8.0 GB, tests 5.0 GB). Method L12.9 was designed for
a local 4B model that ADR-0076 removed.

## Decision

1. **Two states of one profile.** `balanced` has a **day** state and a **heavy
   window** state. They are states of one profile, not two profiles.
   * **Day.** All always-on services run. The proof (part 34, planned) is
     always-on limits + a job ceiling of 1.5 GB + 0.25 GB headroom <= 13 GB.
   * **Heavy window.** Inside the quiet hours of part 4, the scheduler stops
     named non-essential services (set in part 34) and raises the worker limit
     to a proven value so jobs up to 3.0 GB run one at a time (part 34 computes the ceiling). The proof is
     essential services + the largest job + headroom <= 13 GB.
   Entering and leaving the window is a defined transition with a drain step
   (part 26, planned). A job whose estimate exceeds the current state's ceiling
   waits for the next window and the dashboard says why.
2. **Weekend run.** The "reduced product mode" of part 23 is the heavy-window
   state. Part 34 owns its numbers. Part 23 cites them and drops its own.
3. **L12.9.** Listwise reranking runs its sliding-window prompts on the local
   reasoning model of ADR-0061, in the heavy window only. Its weights and
   limits stay. L12.10 and the L12 notes no longer name a 4B model.
4. **Supersession notes.** ADR-0023 (item 2), ADR-0055, ADR-0060, ADR-0063 and
   ADR-0066 get "Superseded in part by ADR-0076" or "by ADR-0078" notes on their
   status lines. Their text stays (ADR-0074 item 5).

## Alternatives considered

* Cap every job at the 1.5 GB day ceiling: rewrites five ADRs and weakens the models.
* Cut always-on limits to 9.25 GB: slows search and indexing all day.

## Consequences

* Part 34 holds two proof tables, day and heavy window, and a Tier 3 test per
  state.
* The pause list needs the owner's review in part 34.
