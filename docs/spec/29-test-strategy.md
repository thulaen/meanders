# Test strategy

Status: Approved by the owner on 2026-12-03 (ADR-0049, ADR-0069, ADR-0079, ADR-0080)
Part: 29 of the Meanders specification
Related: [part 15](15-quality-gates.md), [part 16](16-release.md),
[part 23](23-aegis-and-quality-loop.md), [part 24](24-foresight-workflow.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 27](27-configuration-registry.md), [part 28](28-failure-analysis.md),
part 32 (planned), part 33 (planned),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0011](../adr/0011-testcontainers-and-seven-day-pruning.md),
[ADR-0032](../adr/0032-hundred-percent-pass-bar-and-waivers.md),
[ADR-0049](../adr/0049-mutation-testing-gate.md),
[ADR-0069](../adr/0069-ultra-quality-engineering-gates.md),
[ADR-0070](../adr/0070-evidence-bound-ganitevolve-foresight-workflow.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0079](../adr/0079-staged-weekend-suites-on-the-dell.md),
[ADR-0080](../adr/0080-weekend-run-window-on-demand-stages-and-priority.md)

## Purpose

This part owns the test pyramid, BDD Given/When/Then scenarios per vertical
slice, Testcontainers and WireMock rules, mutation and fuzz targets, the
definition of done at task, slice, phase, and release levels, and the mapping
of weekend suites to ADR-0079 and ADR-0080. Quality gate tiers and the mutation
score bar live in part 15, the weekend window lives in part 23, and memory
ceilings live in part 34.

## Test pyramid

| Layer | Scope | Runtime target | Tier | Tools |
|---|---|---|---|---|
| Unit and property | Pure domain records, value validation, state transitions, ranking math, upcasters | Under 2 minutes | 2 | JUnit 5, jqwik, AssertJ |
| Architecture and contract | Modulith boundaries, ArchUnit rules, OpenAPI diff, event schema compatibility, `reference/plugin` consumer contracts | Under 2 minutes | 2 | Spring Modulith, ArchUnit, Pact / OpenAPI diff |
| Integration (real backends) | Repositories, Flyway migrations, RLS, jOOQ queries, OpenSearch indexing/search, Kafka relay, Temporal replay | Under 10 minutes per stage | 2 / 3 | Testcontainers, WireMock |
| Mutation and fuzz | Changed classes (Tier 2), full critical modules (Tier 3 weekend), parsers and deserializers | Bounded per stage | 2 / 3 | PITest (ADR-0049), Jazzer |
| End-to-end, load, and chaos | Browser journeys (Playwright), Gatling load at 2x expected traffic, mid-batch worker kill, backup/restore drill | Staged weekend or Tier 4 | 3 / 4 | Playwright, Gatling, Resilience4j fault harness |

Anti-cheating rules (ADR-0069): `@Disabled`, `@Ignore`, empty `catch`,
`Thread.sleep` in tests, `// CHECKSTYLE:OFF`, unapproved `@SuppressWarnings`,
and mocking PostgreSQL, Flyway, or OpenSearch are banned and fail Tier 1/2
gates.

## BDD scenarios per vertical slice

Every vertical slice defines executable Given/When/Then scenarios before code
is written (ADR-0031).

| Slice | Given | When | Then |
|---|---|---|---|
| 1. Walking skeleton and settings | A valid configuration and fresh PostgreSQL container | The application starts | Migrations apply in layer order (part 25), readiness is green, and out-of-range settings fail fast (part 27) |
| 2. XenForo sync and idempotency | A WireMock forum with 50 threads and an injected HTTP 429 on page 2 | Incremental sync runs twice | All 50 threads commit once, watermark advances, and the second run creates zero duplicates (part 26, part 28) |
| 3. Retrieval and OpenSearch alias | An indexed corpus behind the active read alias | A reindex runs and swaps the alias atomically | Queries return updated results with zero downtime and the previous index remains for rollback (part 32) |
| 4. Ranking, methods, and search model | A sealed holdout set and pinned model version | The ranking pipeline executes | Output scores match deterministic golden baselines with zero regression (part 32) |
| 5. Ledger and planning | Search Console snapshots and policy rules in OPA | `ledger.start_run` and `ledger.approve_plan` run | Candidate pool, duplicate checks, and planned rows commit atomically; OPA denial blocks mutation |
| 6. Add-on bridge and feedback | A signed suggestion batch and WireMock add-on endpoint | Batch is pushed and retried after a timeout | Resend uses a fresh nonce, add-on deduplicates by suggestion id, and feedback acks cleanly (part 26) |
| 7. Dashboard, MCP, and operations | An authenticated operator session and active incident | Operator inspects health, snoozes alert, or triggers replay | Audit log records actor and reason; UI passes axe-core with zero violations |

## Testcontainers and WireMock rules

* **Real backends only.** PostgreSQL (with Flyway and RLS roles), OpenSearch,
  Kafka, Temporal, and OPA tests MUST run against real Testcontainers images
  pinned by digest (ADR-0011, ADR-0069). Mocking them is forbidden.
* **External HTTP APIs.** XenForo API, add-on channel, Google Search Console,
  Bing Webmaster, PageSpeed/CrUX, and the search status feed MUST be tested
  against WireMock stubs that replay recorded or synthetic fixtures, including
  rate-limit (429), auth failure (401/403), timeout, and malformed payloads
  (part 28).
* **Container hygiene.** Testcontainers reuse is disabled in CI/weekend stages
  so each stage starts clean and tears down every container before the next
  stage starts (ADR-0079). Unused images are pruned on the 7-day schedule
  (ADR-0011).
* **Deterministic clock and randomness.** Every test injects a fixed
  `java.time.Clock` and seeded random generator (part 25); no `Thread.sleep`
  (use Awaitility with bounded timeouts).

## Mutation and fuzz targets

* **Mutation testing (ADR-0049).** PITest runs on every changed class in Tier 2
  and across all critical domain, policy, locking, state-machine, and ranking
  modules in the Tier 3 weekend stage. The minimum score is governed by
  `gates.mutation.min_score` (part 15).
* **Fuzz targets (Jazzer).** Continuous and weekend fuzzing targets every
  untrusted input boundary:
  1. XenForo BBCode AST parser and round-trip serializer.
  2. HTML/text sanitizer and tokenizer.
  3. HMAC/nonce verifier and add-on payload parser.
  4. MCP JSON-RPC argument parser and idempotency key canonicalizer.
  5. Event upcaster chain and `schemaVersion` deserializer.
  6. OPA policy input serializer and redaction filter.
* Every fuzz crash produces a minimized regression input committed to the
  unit test suite.

## Definition of done

| Level | Required evidence before marking done |
|---|---|
| Task | Spec requirement ID cited (`Spec: REQ-...`), code and test annotations present (R7–R10), all Tier 1 and Tier 2 gates pass at 100 percent (ADR-0032), `GanitEvolve` recorded for code (ADR-0040), all 9 core + applicable domain reviews passed (including fresh-subagent adversarial review) |
| Vertical slice | All BDD scenarios for the slice pass against real Testcontainers/WireMock, mutation gate passes, module diagrams regenerated if topology changed (part 25), zero open P0/P1 issues in the slice |
| Phase | All slices in the phase complete, phase exit gate in part 33 (planned) passes, Tier 3 weekend stages green, Aegis lessons updated |
| Release | All seven release gates (part 16) pass, golden regression suite passes with zero regressions (part 32 planned), Tier 4 restore drill and load test pass, SBOM and provenance signed |

## Weekend suite stage mapping (ADR-0079 and ADR-0080)

The weekend full run executes in the heavy-window state with the worker in its
day setting (part 34), one stage at a time, inside a parent cgroup capped at
`resources.test_stage_ceiling_gb` (part 34). It runs until `weekend.window_end`
(part 23).

| Stage | Suite | Containers started | Checkpoint boundary | Weekday on-demand allowed? |
|---|---|---|---|---|
| S1 | PostgreSQL, Flyway, RLS, jOOQ, and locking integration | `postgres` | Per module test class | Yes (fits `resources.day_job_ceiling_gb`, part 34) |
| S2 | OpenSearch indexing, alias swap, and retrieval integration | `opensearch` | Per index fixture | No (waits for weekend) |
| S3 | Kafka outbox relay, dead-letter, and Temporal replay | `postgres`, `kafka`, `temporal` | Per workflow/event suite | No (waits for weekend) |
| S4 | Full PITest mutation run on critical modules | none (JVM only) | Per module | Yes (one module at a time within `resources.day_job_ceiling_gb`) |
| S5 | Jazzer fuzz corpus and time-bounded fuzzing | none (JVM only) | Per fuzz target | Yes (one target at a time) |
| S6 | Gatling load, Playwright journeys, and fault/chaos injection | target subset per test | Per scenario | No (waits for weekend) |

Priority and resume rules (ADR-0080):
* If an agent starts a build or test during a weekend stage, the stage stops at
  its next checkpoint boundary, tears down all stage containers (never pauses
  them), yields to the agent job, and resumes from the checkpoint when the
  agent job completes.
* Any stage still unfinished at `weekend.window_end` is flagged overdue in the
  weekend report and runs first on the next weekend or on-demand trigger.

## Test cases

1. Run Tier 2 checks with a `@Disabled` annotation or `Thread.sleep` in a test
   file; expect the anti-cheating gate to fail (REQ-29-001).
2. Run a repository test that attempts to mock PostgreSQL instead of using
   Testcontainers; expect the architecture/anti-cheating check to fail
   (REQ-29-003).
3. Execute all 7 vertical slice BDD scenarios against Testcontainers and
   WireMock; expect 100 percent pass (REQ-29-002).
4. Introduce a surviving mutant in a state-machine transition method; expect
   PITest to fail below `gates.mutation.min_score` (REQ-29-004).
5. Feed a malformed nested BBCode corpus to the Jazzer fuzz target; expect
   bounded memory and zero uncaught exceptions (REQ-29-004).
6. Start an agent build while weekend stage S2 is running; expect S2 to stop
   at its checkpoint, tear down `opensearch`, yield to the agent build, and
   resume from its checkpoint afterward (REQ-29-006).
7. Reach `weekend.window_end` while stage S6 is unfinished; expect the report
   to be written and S6 flagged overdue (REQ-29-006).
8. Request an on-demand run of stage S3 on a weekday; expect rejection/queuing
   for the weekend because it exceeds `resources.day_job_ceiling_gb`
   (REQ-29-006).

## Edge cases

* A Testcontainers image pull fails due to offline network: pinned local cache
  on `/srv/data` serves the image; if missing, the stage fails closed and
  reports an infrastructure failure (never silently skips tests).
* A stage exceeds `resources.test_stage_ceiling_gb` (part 34) during a run:
  the stage is split into smaller stages; if it still cannot fit after
  splitting, it is reported as not feasible under ADR-0032.
* A fuzz target discovers a crash during a weekend run: the reproducer artifact
  is saved to `/srv/data`, an Aegis P1 issue is opened, and the stage marks
  failed.

## Module contract

No runtime module owns test code; each module owns its unit, contract,
integration, and BDD tests under `src/test/` and its fuzz targets under
`src/fuzz/`. The `operations` module owns the weekend stage runner and
checkpoint state.

## Open questions

None. All memory ceilings cite part 34, the weekend window cites part 23, and
the mutation score bar cites part 15.
