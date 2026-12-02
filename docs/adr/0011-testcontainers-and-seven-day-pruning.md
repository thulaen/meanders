# ADR-0011: Docker Engine with Testcontainers and seven-day pruning

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen); the scoping of pruning to labeled resources was proposed by an agent and is approved by the owner on 2026-12-02 (ADR-0029)

## Context

Integration tests need real Postgres, OpenSearch, Kafka and Temporal (open question 12). The owner does not want caches or test leftovers to pile up.

## Decision

Use Docker Engine on the Dell (not Docker Desktop) with Testcontainers, data on the second SSD. Build caches and labeled Testcontainers resources (containers, volumes and images) are pruned after seven days. Pruning never touches unlabeled volumes, so service data is safe. Docker's data root must be on the second SSD. The period is a setting.

## Alternatives considered

Embedded Postgres only (cannot test OpenSearch, Kafka or Temporal faithfully). Plain test services installed on the Dell (shared state, manual cleanup).

## Consequences

A scheduled prune job and a free-space alert are required. Test containers count against the RAM scheduler.
