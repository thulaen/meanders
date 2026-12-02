# ADR-0075: One Compose project, no on-demand agents, and queue scope rules

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered the Phase 0 questions on 2026-12-02:
one Compose project, keep the long-lived worker, no on-demand agents, and keep
Kafka, Temporal and the job lease. Drafted by an agent.

## Context

The audit compared the owner's lane model (core JVM, ephemeral workers, CLI
broker) with the approved Compose design (ADR-0023, parts 3, 4 and 22), and
found three overlapping mechanisms for background work.

## Decision

1. **Packaging.** The whole stack is one Docker Compose project. One compose
   file, one environment file and one data root. `docker compose up` starts it.
   A documented move procedure (part 31, planned) copies the data root and the
   environment file to another host and runs `up`. Each service stays its own container,
   so the per-service limits, restart isolation and native-library isolation of
   ADR-0034 and part 3 keep working.
2. **No agents in the product.** Meanders has no CLI broker and starts no
   subscription agent (claude, codex, agy) on demand. Agents stay developer
   tools outside the product.
3. **Worker.** The long-lived `worker` service (same image as `app`, worker
   role) stays. Heavy jobs run one at a time on it under the lease of
   item 4 (the brief's "jobs are leased" rule and part 3, compute backend and
   workers).
4. **Queue scope rules.** Each mechanism has one job and no overlap:
   * **Outbox with Kafka relay:** domain events between modules and to
     consumers. Never used to hand out work to a worker.
   * **Job lease (PostgreSQL `FOR UPDATE SKIP LOCKED`, lease expiry and the
     fencing token of part 22 item 2, extended to the lease table):** claimable units of work for the worker.
   * **Temporal:** multi-step workflows that must survive restarts. A workflow
     calls activities, and an activity may enqueue a lease job.
   Part 26 (planned) states the matrix with keys and tests.

## Alternatives considered

* One literal container for everything: loses per-service limits and isolation.
* Ephemeral worker JVMs and a CLI broker: more moving parts, rejected by the
  owner.
* Drop Kafka or Temporal: rejected by the owner. Both stay inside the budget of
  part 34.

## Consequences

* Parts 3, 4 and 22 keep their worker text and gain the scope rules by citation.
* ADR-0023 gets the move procedure through part 31.
* This ADR amends the non-goal of part 22 ("a custom job table with SKIP LOCKED
  polling"), and part 22 is edited to say so. Temporal keeps durable
  multi-step execution, and the lease table holds only claimable worker units.
