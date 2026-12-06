# Module topology and drift control

Status: Approved by the owner on 2026-12-06 (ADR-0074, ADR-0075, ADR-0081, ADR-0088, ADR-0103, ADR-0105, ADR-0107)
Part: 25 of the Meanders specification
Related: [part 3](03-architecture.md), [part 15](15-quality-gates.md),
[part 22](22-operations-and-reliability.md), [part 34](34-operating-profile-and-resource-budget.md),
[ADR-0025](../adr/0025-enterprise-spring-apache-and-java-additions.md),
[ADR-0069](../adr/0069-ultra-quality-engineering-gates.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0075](../adr/0075-single-compose-project-and-queue-scope-rules.md),
[ADR-0077](../adr/0077-evolution-and-compatibility-policy.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0103](../adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md)

## Purpose

This part owns the module map, the allowed dependencies between modules, the
shared kernel, the package rules inside a module, data ownership, the event
rules and the checks that make a drifting architecture fail the build. Part 3
keeps the module list and the rationale for the grouping. This part owns the
numbered layers, the allowed dependencies and everything the build checks.
Framework versions are owned by part 33.

## Base package and repository layout

The canonical top-level repository layout is fixed by ADR-0088:

| Directory | Contents |
|---|---|
| `backend/` | Java 25 modular monolith (Gradle Kotlin DSL `build.gradle.kts`, `settings.gradle.kts`), source under `backend/src/main/java/org/meanders/`, tests under `backend/src/test/`, fuzz targets under `backend/src/fuzz/` |
| `frontend/` | Angular 22.3.2 + TypeScript + pnpm dashboard (`ADR-0103`) |
| `xenforo/` | PHP 8.5+ XenForo add-on |
| `pipeline/` | TypeScript Dagger CI and quality-gate functions (ADR-0033) |
| `compose/` | Single Docker Compose project and `heavy-jvm` / `heavy-native` overrides (ADR-0075, ADR-0087) |
| `contracts/` | OpenAPI specs (`api/`), event schemas and historical replay fixtures (`events/`, `events/fixtures/`), and XenForo add-on protocol contracts (`xenforo/`) |
| `tools/` | Git hooks, readiness checker, review-receipt CLI, AWS CodeBuild CI files (`tools/ci/buildspec.yml`, `tools/ci/aws-codebuild-stack.yml`, `tools/ci/Dockerfile.codebuild`, runner and prune scripts per `ADR-0107`), and weekend runner scripts |
| `docs/` | Specification parts 01–34, ADRs, method catalog, traceability, `ownership.md`, and `architecture/generated/` |

The base package is `org.meanders` (owner decision, 2026-12-02). A module is
a direct sub-package, `org.meanders.<module>`, and a Java package of that name
exists for each of the 24 modules plus the shared kernel.

| Package | Visibility | Holds |
|---|---|---|
| `org.meanders.<module>` | the module root | `package-info.java` with `@ApplicationModule` and nothing else public |
| `org.meanders.<module>.api` | named interface `api` | interfaces other modules call, request and result records, error types |
| `org.meanders.<module>.events` | named interface `events` | event records the module publishes |
| `org.meanders.<module>.internal` | private | implementation, repositories, jOOQ code, listeners |

No other package is public. A class outside `api` and `events` is not visible to
other modules. Event records carry a `schemaVersion` (ADR-0077). Event records live in the
`events` package, which replaces the part 3 wording "the module's `api`
package" for events.

## Layers and module map

A module may depend only on the `api` or `events` named interfaces of the
modules listed in its row. A listed module is in a lower layer, or in the same
layer when the table has no path back (the graph stays acyclic). This part
replaces the part 3 wording "only toward a lower layer" with this rule. The table is the single source for the
`allowedDependencies` annotations.

| Layer | Module | Allowed dependencies |
|---|---|---|
| 0 Kernel | `kernel` | none |
| 1 Foundation | `security` | kernel |
| 1 Foundation | `observability` | kernel, security |
| 1 Foundation | `settings` | kernel, security, observability |
| 1 Foundation | `storage` | kernel, settings, observability |
| 1 Foundation | `jobs` | kernel, settings, security, observability, storage |
| 1 Foundation | `modelhub` | kernel, settings, observability, storage, jobs |
| 2 Data | `xenforo` | kernel, settings, security, observability, storage, jobs |
| 2 Data | `google` | kernel, settings, security, observability, storage, jobs |
| 2 Data | `nlp` | kernel, settings, observability, jobs, modelhub, xenforo |
| 2 Data | `embedding` | kernel, settings, observability, jobs, modelhub, nlp, xenforo |
| 3 Knowledge | `knowledge` | kernel, settings, observability, jobs, nlp, embedding, xenforo |
| 3 Knowledge | `linkgraph` | kernel, settings, observability, jobs, xenforo, knowledge |
| 3 Knowledge | `retrieval` | kernel, settings, observability, jobs, modelhub, nlp, embedding, knowledge, linkgraph, xenforo |
| 3 Knowledge | `searchmodel` | kernel, settings, observability, jobs, google, xenforo, nlp, knowledge, linkgraph, retrieval, policy |
| 3 Knowledge | `policy` | kernel, security, settings, observability |
| 4 Engines | `contentmethods` | kernel, settings, observability, nlp, embedding, knowledge, retrieval, xenforo, policy |
| 4 Engines | `linkmethods` | kernel, settings, observability, nlp, embedding, knowledge, linkgraph, retrieval, searchmodel, xenforo, policy |
| 5 Decision | `ranking` | kernel, settings, observability, jobs, modelhub, retrieval, knowledge, searchmodel, contentmethods, linkmethods, policy |
| 5 Decision | `meta` | kernel, settings, observability, jobs, modelhub, policy, searchmodel, contentmethods, linkmethods, ranking |
| 5 Decision | `ledger` | kernel, settings, security, observability, policy, contentmethods, retrieval, knowledge, ranking, xenforo, google |
| 5 Decision | `bridge` | kernel, settings, security, observability, policy, ledger, ranking, xenforo |
| 6 Top | `mcp` | kernel, security, settings, observability, jobs, modelhub, policy, retrieval, knowledge, linkgraph, searchmodel, ranking, meta, ledger, bridge, operations |
| 6 Top | `web` | kernel, security, settings, observability, jobs, modelhub, policy, retrieval, knowledge, linkgraph, searchmodel, ranking, meta, ledger, bridge, mcp, operations |
| 6 Top | `operations` | kernel, settings, security, observability, storage, jobs, modelhub, xenforo, embedding, knowledge, retrieval, ranking, bridge |

The graph has no cycle (ADR-0088, amended by ADR-0097 / Gap 238 and ADR-0105).
`bridge` delivers owner link decisions to `ranking.api` and `ranking` never
depends on `bridge`, breaking the latent `ranking -> bridge -> ledger ->
ranking` cycle. `observability` depends on `security` and `kernel` only, so
`settings` can use it, and `observability.api` exposes a pure push-reload SPI so
`settings` pushes hot updates for `logs.retention_days`,
`traces.sampling_rate_pct`, and `aegis.lessons_cache.ttl_minutes` without
introducing a reverse dependency. Adding the Layer 3 to Layer 4 edge
`searchmodel -> linkmethods` preserves a 100% acyclic DAG
(`retrieval/knowledge -> linkmethods -> ranking` and
`searchmodel -> linkmethods -> ranking`, with `searchmodel` depending only on
Layers 0–3 and never on `linkmethods`, `ranking`, or `meta`). `contentmethods`
and `linkmethods` stay pure and stateless by receiving immutable snapshot
records defined in `kernel` (populated by `ranking`, `meta`, `ledger`, or
`searchmodel`, including their scheduled worker jobs, from `google`,
`linkgraph`, and `modelhub`), and `linkmethods` receives immutable
`LinkAdaptationProfile` snapshot records derived from `searchmodel.api` /
`searchmodel.events` (`signal-weights.updated`, governed by
`search_model.link_adaptation.*`, part 21). `meta` depends on `modelhub` so
`M5.6` records tuned versions directly. `backend/src/test/java/org/meanders/Part25Topology.java`
(`ArchitectureTest.java`) and `linkmethods` `package-info.java` must be updated
together in the implementation PR (`ADR-0105`).
`operations` depends on `modelhub`, `xenforo`, `embedding`, `knowledge`,
`retrieval`, `ranking`, and `bridge` so Runbooks 4 and 6, the daily synthetic
canary, and ADR-0094 self-healing execute directly without cycles (only `mcp`
and `web` depend on `operations`). Other modules reach the audit trail and
`IncidentKey` incident grouping through the `observability` api. `modelhub` is
the sole owner of the PostgreSQL model registry (part 32). A change to this
table is a change to this part and to the annotations in the same commit. A top
module that needs another module's data gets a new row entry through that
change, never an exception in code. The migration order of part 3 is the layer
order of this table, 0 to 6.

## Shared kernel

`org.meanders.kernel` is an open module. It holds only:

* immutable Java 25 value records with validation in the constructor
  (`ThreadId`, `PostId`, `RunId`, `CorrelationId`, `Score`, `DerivationKey`,
  `SchemaVersion`);
* closed result and error types (`sealed interface DomainError`, `Result`);
* no Spring bean, no annotation of Spring, no input or output, no clock and no
  business logic.

A kernel record changes only through ADR-0077 rules (additive, with a version).
An ArchUnit rule fails any kernel class that imports `org.springframework`,
`java.io`, `java.net` or `java.nio.file`.

## Data ownership

* Each module with a schema owns that schema and its Flyway location (part 3).
  One database role per module owns its schema, and the application switches to
  it with `SET LOCAL ROLE` at the start of each transaction.
* Another module never reads or joins a foreign schema, never calls a foreign
  repository and never holds a foreign table's jOOQ code. jOOQ code is generated
  per schema and lives in the module's `internal` package.
* A synchronous read of another module's data goes through its `api` interface
  (a query facade) and returns records, not rows. A reaction to a change uses an
  event.
* Retrieval keeps its data in OpenSearch and owns no table.

## Events

* All events go through the Spring Modulith event publication registry, stored
  in dedicated role-isolated outbox tables (`outbox.event_publication_app` and
  `outbox.event_publication_worker` inside the PostgreSQL `outbox` schema;
  ADR-0088, amended by ADR-0097 / Gap 239). Cross-process `app <-> worker`
  reactions always travel via `@Externalized` Kafka topics (never cross-JVM
  `@ApplicationModuleListener` rows), and each JVM's scheduled resubmission job
  polls only its own table using `FOR UPDATE SKIP LOCKED` after
  `events.resubmit_after_seconds` (default 60) so slow worker listeners never
  double-execute or run inside `app`'s heap. A publication is written in the
  same transaction as the state change while the 22 module domain schemas
  retain strict per-module roles and `SET LOCAL ROLE` isolation.
* A listener is annotated `@ApplicationModuleListener` and is idempotent by
  `DerivationKey` (part 26).
* Only an event annotated `@Externalized` in a module's `events` package is
  relayed to Kafka (owner decision, 2026-12-02). Each has a schema in
  `contracts/events/` and a Kafka key equal to its aggregate id, which gives
  ordering per aggregate. No ordering holds across aggregates or in-process
  listeners, so consumers tolerate reordering.
* Completed publications are kept, and a janitor deletes those older than
  `events.completed_retention_days` (default 30).
* Automatic republish on restart stays off; each JVM role (`app` and `worker`)
  resubmits only its own incomplete rows via `FOR UPDATE SKIP LOCKED`.
* After the retry limit of its retry class (part 22 item 3) a publication is
  failed, becomes a dead letter and raises an incident. A failed publication is
  resubmitted only by an MCP tool call with a reason.
* A module never publishes or listens to a topic directly, except the relay.

## Wiring rules

* Constructor injection only. Field injection and setter injection are banned.
  `spring.main.allow-circular-references` is `false`.
* Every bean belongs to exactly one module and is created in its `internal`
  package or its configuration class.
* Start-up order is the migration order of part 3 (layers 0 to 6). A module is
  ready only when its migration and its own health checks pass (part 4 probes).
* Shutdown is graceful: `server.shutdown=graceful`, a per-phase timeout
  `lifecycle.shutdown_timeout_seconds` (default 30), and a worker finishes or
  checkpoints its current item before it stops (part 22).
* Time comes only from an injected `java.time.Clock`. The application root
  configuration (`org.meanders`, outside every module) provides the `Clock`
  bean and a factory for seeded random sources, so every module, including `security` and `observability`, injects them with no module
  dependency. The `settings` module may supply the zone. Random values come
  only from a seeded source created from the run id. Direct `Instant.now()`, `LocalDateTime.now()`, `System.currentTimeMillis()`,
  `Math.random()` and `new Random()` are banned outside tests.

## Drift checks

| Check | Tier | Fails when |
|---|---|---|
| `ApplicationModules.of(Application.class).verify()` | 2 | a cycle, access to an `internal` package, or a dependency not in the table |
| Table-to-annotation test | 2 | the `allowedDependencies` of any `package-info.java` differs from the table in this part |
| `Documenter` output | 2 | the committed module diagrams and canvases under `docs/architecture/generated` differ from a fresh run |
| ArchUnit: layers and `api` rules | 2 | a class outside `api` and `events` is used by another module |
| ArchUnit: kernel rules | 2 | a kernel class imports a banned package |
| ArchUnit: wiring rules | 2 | field or setter injection, or a banned time or random call |
| ArchUnit: data rules | 2 | a class outside a module touches its schema's jOOQ code |
| `@ApplicationModuleTest` per module | 2 | the module cannot start alone with its listed dependencies |
| Event schema check | 2 | a schema in `contracts/events/` changes incompatibly (part 3) |
| Migration order test | 2 | migrations on a fresh database fail in layer order (part 3) |

## Test cases

1. Add a call from `retrieval` to `ranking`, expect `verify()` to fail (REQ-25-004).
2. Change an `allowedDependencies` list without changing the table, expect the
   table test to fail (REQ-25-004).
3. Import a class from `ledger.internal` in `ranking`, expect the build to fail
   (REQ-25-005).
4. Add `org.springframework.stereotype.Component` to a kernel class, expect the
   ArchUnit rule to fail (REQ-25-006).
5. Add `@Autowired` on a field, expect the wiring rule to fail (REQ-25-012).
6. Call `Instant.now()` in `ranking`, expect the clock rule to fail (REQ-25-013).
7. Join `ledger.entries` from a `ranking` query, expect the data rule to fail
   (REQ-25-007).
8. Publish an event and roll the transaction back, expect no publication
   (REQ-25-008).
9. Kill the app after commit and before delivery, expect the job to resubmit
   once and the idempotent listener to apply it once (REQ-25-009).
10. An `@Externalized` event without a schema file, expect the Tier 2 check to
    fail (REQ-25-010).
11. A listener fails past its retry limit, expect a failed publication, an
    incident and no automatic resubmit (REQ-25-011).
12. Regenerate the module diagrams after a module change, expect a diff and a
    failing check until the files are committed (REQ-25-014).
13. Verify `searchmodel -> linkmethods -> ranking` passes `Part25Topology.java`
    (`ArchitectureTest.java`) and `ApplicationModules.verify()` with
    `searchmodel` declared in `linkmethods` `package-info.java`, and verify
    adding a reverse edge from `searchmodel` to `linkmethods`, `ranking`, or
    `meta` fails cycle detection (REQ-25-018).

## Edge cases

* A module with no `package-info.java`: `verify()` and the table test fail.
* A module that needs a type from a lower module that is not in its `api`:
  the type moves to `api` through a change to that module's part.
* Two modules need each other: one of them publishes an event, and the other
  listens (no cycle in the table).
* The same event delivered twice after a restart: the listener ignores the
  second by `DerivationKey`.
* The app and the worker both start while publications are incomplete: each JVM
  role (`app` and `worker`) polls and resubmits only its own role-isolated
  outbox table (`outbox.event_publication_app` or
  `outbox.event_publication_worker`) using `FOR UPDATE SKIP LOCKED`, with zero
  cross-JVM listener execution (Gap 239 / ADR-0097).
* A published event with an unknown `schemaVersion`: the consumer rejects it to
  the dead letter with a typed error and never guesses (ADR-0077).
* A kernel record needs a new field: it is added as an optional field with a
  version, never by changing an existing one.
* A test needs the time: it injects a fixed `Clock`.

## Module contract

The shared kernel and the annotations are the only code this part implies. The
settings it adds are `events.completed_retention_days` (30),
`events.resubmit_after_seconds` (60) and `lifecycle.shutdown_timeout_seconds`
(30). The configuration registry (part 27) lists their ranges.

## Open questions

None. The table is the specification. The walking skeleton runs `verify()` over
real packages, and any correction it needs is a change to this part.
