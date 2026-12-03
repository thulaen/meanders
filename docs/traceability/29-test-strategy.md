# Traceability: part 29, Test strategy

Status: Approved with its part (ADR-0049, ADR-0069, ADR-0079, ADR-0080) (format: [README](README.md))
Part: [29](../spec/29-test-strategy.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-29-001 | The test suite follows the five-layer test pyramid and enforces all ADR-0069 anti-cheating bans (`@Disabled`, `@Ignore`, empty `catch`, `Thread.sleep`, unapproved suppressions, and mocking real backends). | Test pyramid | Test case 1. | A test uses `Thread.sleep` inside a helper utility, expect the anti-cheating gate to fail. | none yet |
| REQ-29-002 | Every vertical slice defines and passes executable Given/When/Then BDD scenarios before completion. | BDD scenarios per vertical slice | Test case 3. | A slice PR/commit adds behavior without a BDD scenario, expect slice DoD check to fail. | none yet |
| REQ-29-003 | PostgreSQL, OpenSearch, Kafka, Temporal, and OPA tests use pinned Testcontainers; external HTTP APIs use WireMock; container reuse is disabled in CI/weekend stages and tests inject deterministic `Clock` and seeded randomness. | Testcontainers and WireMock rules | Test case 2. | Image pull fails offline and image is absent from `/srv/data` cache, expect fail-closed error with zero skipped tests. | none yet |
| REQ-29-004 | PITest mutation testing enforces `gates.mutation.min_score` (part 15) and Jazzer fuzz targets cover all six untrusted input boundaries with minimized crash reproducers. | Mutation and fuzz targets | Test cases 4 and 5. | A fuzz crash occurs during a weekend run, expect reproducer saved to `/srv/data` and an Aegis P1 issue opened. | none yet |
| REQ-29-005 | Definition of done criteria are enforced at task, vertical slice, phase, and release levels with 100 percent pass bar (ADR-0032). | Definition of done | Test case 3. | An open P1 issue exists in a slice, expect slice DoD check to block completion. | none yet |
| REQ-29-006 | Weekend suites execute in six checkpointed stages (S1–S6) under `resources.test_stage_ceiling_gb` (part 34) until `weekend.window_end` (part 23), yielding to agent jobs by tearing down containers and resuming from checkpoints (ADR-0079, ADR-0080). | Weekend suite stage mapping (ADR-0079 and ADR-0080) | Test cases 6, 7 and 8. | A stage exceeds `resources.test_stage_ceiling_gb` even after splitting, expect infeasible report under ADR-0032. | none yet |
