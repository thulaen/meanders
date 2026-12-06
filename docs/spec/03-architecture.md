# Architecture

Status: Approved by the owner on 2026-12-06 (amended by ADR-0075, ADR-0076, ADR-0081, ADR-0088, ADR-0103)
Part: 3 of the Meanders specification
Related: [part 2](02-domain-model-and-glossary.md),
[part 4](04-infrastructure.md), [part 22](22-operations-and-reliability.md),
[part 25](25-module-topology-and-drift-control.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 33](33-build-order-and-maintenance.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0009](../adr/0009-opensearch-only-for-vectors.md),
[ADR-0010](../adr/0010-apache-age-for-knowledge-graph.md),
[ADR-0018](../adr/0018-search-model-module.md),
[ADR-0021](../adr/0021-library-licences-and-versions.md),
[ADR-0022](../adr/0022-java-se-25-lts.md),
[ADR-0023](../adr/0023-docker-compose-deployment.md),
[ADR-0025](../adr/0025-enterprise-spring-apache-and-java-additions.md),
[ADR-0028](../adr/0028-feature-flags.md),
[ADR-0075](../adr/0075-single-compose-project-and-queue-scope-rules.md),
[ADR-0076](../adr/0076-single-balanced-profile-and-budget-decisions.md),
[ADR-0081](../adr/0081-owner-approval-of-parts-27-to-33-and-stack-versions.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md),
[ADR-0103](../adr/0103-angular-22-m3-expressive-bbc-gel-govuk-kraken.md),
[handoff brief](../handoff-brief.md)

## Context

Meanders is one Java application plus a few supporting services. The brief
asks for a strict modular monolith (Spring Modulith), one schema per module,
process isolation for native libraries, a compute-backend interface, rules
for Temporal, multi-machine workers and one settings source. This part turns
those decisions into module boundaries and contracts. It covers gaps 29 to 36,
84 to 86 and 89.

## Goals and non-goals

### Goals

1. Module boundaries that tools enforce, not conventions.
2. Each module has a purpose, a public contract, data it owns, events it
   publishes and consumes, settings, MCP tools and tests.
3. A native crash never takes down the application.
4. Heavy work sits behind a compute-backend interface, so a GPU worker can
   join later with no change to callers.
5. One settings source that generates defaults, profiles, validation, MCP
   tools and tooltips.

### Non-goals

* Splitting the application into microservices. The unit of deployment is one
  application image plus the supporting containers of part 4.
* Reactive programming. Virtual threads handle waiting (gap 83).

## Design

### Style and stack

| Concern | Decision |
|---|---|
| Language | Java SE 25 (ADR-0022), with `ScopedValue` for site, RLS and trace context (ADR-0025) |
| Framework | Spring Boot and Spring Modulith, locked in part 33 (ADR-0081, ADR-0021) |
| Persistence | Spring Data JDBC and jOOQ, never an object-relational mapper (ADR-0025) |
| Errors | RFC 9457 `ProblemDetail` on every HTTP error (ADR-0025) mapped from `org.meanders.kernel.DomainError` (part 28) |
| Outgoing calls | `RestClient` with `@HttpExchange` interfaces, each with a timeout, a retry class and a circuit breaker (Resilience4j, part 28) |
| Concurrency | Virtual threads for waits. Bounded `StructuredTaskScope` for fan-out where preview is enabled (ADR-0025). No unbounded executor |
| Events | Spring Modulith events in the dedicated `outbox` schema (part 25, ADR-0088) with a Kafka relay for `@Externalized` events (ADR-0075, part 26) |
| Workflows | Temporal for multi-step durable orchestration, lease table for claimable worker units (ADR-0075, part 26), and Spring Batch for chunked steps with restart |

### Modules

The brief lists 23 modules. The table keeps them and adds the search model
(ADR-0018, part 21) as module 24. Each module is a top-level Java package
with its own schema. Only its public API package and its published events
are visible to others.

| # | Module | Package | Schema |
|---|---|---|---|
| 1 | Web dashboard | `web` (serves the built Angular `22.3.2` frontend, ADR-0103) | none |
| 2 | Settings and profiles | `settings` | `settings` |
| 3 | Model hub | `modelhub` | `modelhub` |
| 4 | Storage and drives | `storage` | `storage` |
| 5 | Ingestion: XenForo | `xenforo` | `xenforo` |
| 6 | Ingestion: Google, Bing and status feeds | `google` | `google` |
| 7 | Text processing and NLP | `nlp` | `nlp` |
| 8 | Embedding and indexing | `embedding` | `embedding` |
| 9 | Retrieval | `retrieval` | none (OpenSearch) |
| 10 | Knowledge graph | `knowledge` | `knowledge` |
| 11 | Link graph | `linkgraph` | `linkgraph` |
| 12 | Content methods engine | `contentmethods` | `contentmethods` |
| 13 | Internal-linking methods engine | `linkmethods` | `linkmethods` |
| 14 | Meta-algorithms and autotuning | `meta` | `meta` |
| 15 | Ranking and learning | `ranking` | `ranking` |
| 16 | Ledger and planning | `ledger` | `ledger` |
| 17 | Policy engine | `policy` | `policy` |
| 18 | XenForo bridge | `bridge` | `bridge` |
| 19 | MCP toolkit | `mcp` | `mcp` |
| 20 | Jobs, workflows and scheduling | `jobs` | `jobs` |
| 21 | Observability and audit | `observability` | `audit` |
| 22 | Backup, restore and release | `operations` | `operations` |
| 23 | Security and secrets | `security` | `security` |
| 24 | Search model | `searchmodel` | `search_model` |

The module count of 24 is accepted (ADR-0029). The brief marked the list
"open: refine in the specification," and any change after approval needs an
ADR. A module with schema "none" owns no tables (the web module serves a built
frontend, and retrieval keeps its data in OpenSearch). The "data owned" item of
the contract template then reads "none" for that module.

### Dependency rules

* **Direction.** The graph has seven layers (0 to 6) owned by [part 25](25-module-topology-and-drift-control.md)
  (ADR-0088): shared `kernel` (layer 0), foundation (`security`, `observability`,
  `settings`, `storage`, `jobs`, `modelhub`), data (`xenforo`, `google`, `nlp`,
  `embedding`), knowledge (`knowledge`, `linkgraph`, `retrieval`, `searchmodel`,
  `policy`), engines (`contentmethods`, `linkmethods`), decision (`ranking`,
  `meta`, `ledger`, `bridge`), and top (`mcp`, `web`, `operations`). Each module
  may call only the named `api` or `events` interfaces listed in its part 25 row.
* **No cycles.** Spring Modulith verification and ArchUnit fail the build on a
  cycle.
* **Events over calls.** A module that reacts to another's data listens to
  its events. A direct call is allowed only along the dependency table of part 25.
* **No shared tables.** A module never reads another module's schema. It
  calls the public API or reads a published read model. An RLS test and a
  database role per schema enforce this. The role per module is required
  (ADR-0029). The application keeps one connection pool and switches to the
  module's role with `SET LOCAL ROLE` at the start of each transaction, so
  the roles add no connections to the budget of part 4.
* **Documentation.** Spring Modulith generates the module diagrams. They are
  committed as generated docs and checked in Tier 2 (gap 29).

### Feature store placement

Part 21 asks where the search-model features live. The search model keeps its
own page-day and page-query-day features in the `search_model` schema, because
it owns their retention and backfill (ADR-0020). The ranking module owns the
feature store for ranking and link features, with training and serving parity
(gap 61). The two stores meet only through public APIs: the search model
publishes signal weights and forecasts, and ranking reads them as features.
Neither reads the other's tables.

### Per-module contract template

Each module's own spec section lists these seven items:
purpose, public contract (Java interfaces and events), data owned, events
published and consumed, settings (keys, defaults, limits), MCP tools, and
tests. A module without all seven fails the documentation gate. The section is in
the part that covers the module's area: parts 4 to 14, 16, 21 and 22 (for
example storage in part 4, security in part 13, observability in part 14, jobs
and operations in parts 4, 16 and 22).

### Migration order (gap 31)

Each module has its own Flyway location and history table in its own schema. A
fixed module order, derived from the dependency layers above, runs the
migrations at start-up: foundation modules first, then data, knowledge, engines
and the top layers. A module may not migrate another module's schema. The
`knowledge` module creates the Apache AGE extension and its graph in a
migration that runs under the owner role, and AGE objects obey the same
schema and RLS rules (ADR-0010). A Tier 2 test applies all migrations to a
fresh database in that order.

### Events and schemas (gaps 85 and 86)

* Event types are records in the module's `events` package (part 25). Each has a version.
* Kafka topics carry JSON with a schema stored in `contracts/events/`. A
  compatibility check in Tier 2 allows only backward-compatible changes within
  a major version.
* The outbox is the Spring Modulith event publication registry in the dedicated
  `outbox` schema (part 25, ADR-0088). A publication stays until the relay
  confirms delivery. A relay failure retries with the retry classes of part 22
  item 3. A dead letter is a visible incident.
* Consumers are idempotent. They key work by `DerivationKey` (part 22
  item 1).

### Method plug-in format (gap 30)

The methods engines (parts 7 and 12) load methods that implement one
interface per kind: a scoring method, a rule, or a meta-algorithm.

* A method has an identifier (for example `L9.3`), a version, a settings
  schema, a declared set of inputs and a pure function from inputs to a
  result with a reason code.
* Methods are discovered at build time through the Java `ServiceLoader`
  mechanism, inside the application. Release 1 has no third-party method
  loading.
* **Live loading** means changing a built method's settings, or its owner
  switch-off state (M1.10), with no restart. Feature flags apply only to
  unfinished methods (ADR-0028). It does not mean loading new code
  into a running JVM. New code ships with an update (part 4).
* A method never performs input or output. The engine passes it data and
  collects results. This keeps methods testable and deterministic.
* A method version change that alters output needs a new version number and a
  migration note in its record.

### Settings source (gap 36)

* Each setting is declared once in a Java record in its module: key, type,
  default, minimum, maximum, unit, tooltip (what it does, pros and cons,
  recommended value), tier (read, tune or owner), and whether M1 guards it.
* The settings module generates from these declarations: validation, the
  dashboard form, the tooltip text, the MCP tools to read and change the
  setting, the OpenAPI schema, and the documentation page.
* Values are stored versioned in `settings`. Every change records who, why, the
  old value and the new value, and can be rolled back (gap 9).
* A build check fails if a setting has no tooltip or no limits, or if a
  numeric literal in code duplicates a setting (the hardcoding rule).
* Secrets are not settings. They live in encrypted files (part 13).

### Feature flags (gap 69 and 89)

OpenFeature is the API (ADR-0028). The provider reads flags from `settings`. A
flag exists only while a feature is unfinished, is named `module.feature`
(ADR-0016), and defaults to off. Method flags are the one exception to that
pattern: they are named `methods.<family>.<number>` (part 7).

### Process isolation (gap 32)

Native libraries run outside the application JVM.

| Component | Where it runs | Interface |
|---|---|---|
| llama.cpp embedding and reranker servers | own containers | HTTP on an internal network |
| GLiNER and classifiers (ONNX Runtime) | own container | HTTP, batch and single |
| XGBoost4J training and scoring | own worker process | job lease |
| Online scoring lookups (GraphRAG, PRV, episodic memory) | `worker` container (ADR-0076, part 34) | internal HTTP/RPC interface |

A crash in one of these ends only that container. The application sees a failed
call, applies its retry class and circuit breaker, and the incident center
shows it. The application never loads a native model library into its own JVM,
and online scoring lookups stay on `worker` so `app` heap remains within part 34's
limit (ADR-0076). Where XGBoost4J needs a native library, it runs in the worker
process.

### Compute backend (gap 33)

* An interface `ComputeBackend` accepts a job description (kind, inputs,
  memory estimate, deadline, capability needs such as `cpu`, `avx2` or
  `gpu:6gb`) and returns a result handle.
* The CPU backend runs jobs in the worker containers. A GPU backend
  registers later as a remote worker.
* A worker advertises capabilities and free memory. The scheduler leases a job
  to a worker that meets the needs. A job whose needs no worker meets is
  deferred or runs in a reduced CPU form, as the brief states.
* A GPU worker joins only after a compatibility check: driver, runtime and
  model format match, and a small test job passes (gap 33).

### Workers and multiple machines (gap 35)

* **Identity.** Each worker has a certificate issued by the primary host and
  an identifier. Traffic is encrypted with mutual TLS (part 13).
* **Discovery.** A worker registers with the primary host's address, which is a
  setting. There is no automatic broadcast on the network.
* **Version skew.** A worker states its version. The primary accepts a worker
  within one minor version and rejects others with a clear reason.
* **Clock sync.** A worker's clock must stay within the setting `worker.clock_skew_max_seconds` (default two
  seconds) of the primary host. Larger drift pauses leasing for that worker.
* **Leases.** A lease has a deadline and a fencing token (part 22 item 2). A
  lost worker's job returns to the queue, and the checkpoint keeps work done.

### Temporal rules (gap 34)

* Workflows hold only orchestration. All input and output happens in
  activities.
* Workflow code is deterministic: no clock, random value or network access.
  A replay test runs on every workflow change (Tier 2).
* Payloads are small. Large data stays in Postgres or files, and the workflow
  holds a reference.
* Storage: Temporal uses its own databases (default and visibility) on the same
  Postgres server, counted in the connection budget of part 4, with a
  retention setting (`temporal.closed_workflow_retention_days`, default 14 days
  for closed workflows; part 27) so it stays small inside the memory cap
  (`resources.cap_gb`, part 34, REQ-34-001).
* Workflow ids come from the `DerivationKey` (part 22 item 1).
* Versioning of changed workflows uses the Temporal patch mechanism, with a
  note in the change record.

### Caching

Caffeine caches live in each module and are keyed by `site_id`. A cache that
holds permission-aware data includes the permission scope in its key. Every
cache has a size limit, a time-to-live and an invalidation event (gap list:
cache correctness).

### API conventions (gap 84)

* OpenAPI first. The contract lives in `contracts/api/`, the build generates
  the server interfaces and the typed Angular `HttpClient` frontend client from
  it, and a compatibility check runs in Tier 2.
* Versioning follows the Spring Framework API versioning support. A breaking
  change gets a new major path version, and the old one stays for one release.
* Every list endpoint is paginated with a bounded page size.

### Java start-up and memory (gap 82)

The application image ships with the ahead-of-time cache and class-data
sharing archive that Java 25 supports. [Part 34](34-operating-profile-and-resource-budget.md)
sets the heap and container limits, and part 4 verifies the start-up effect
with a benchmark in Tier 3.

### WebAssembly (WASM) ban (ADR-0067)

* WebAssembly (WASM), Wasmtime, and runtime plugin loading are permanently
  forbidden. All methods are compiled in Java 25 at build time and verified by
  Tier 2/3 gates (ADR-0032, ADR-0049, ADR-0050).

## Alternatives considered

* **Microservices.** Rejected: more memory and more failure modes on one
  machine.
* **Hibernate.** Rejected by ADR-0025.
* **Load method code at run time from plug-in files.** Rejected for release 1:
  it adds a supply chain risk and needs signing of plug-ins. Settings and the M1.10
  switch give the same owner-visible control.
* **Native libraries in the application JVM.** Rejected: a native crash would
  end the application.

## Cross-cutting concerns

* **Security.** Each schema has its own database role. The application uses a
  role per module through `SET LOCAL ROLE` on one pool, and RLS applies to all
  of them (part 13).
* **Privacy.** Modules that hold personal data are named in the record of
  processing (part 13).
* **Testing.** Modulith verification, ArchUnit, contract tests and replay
  tests run in Tier 2 (part 15).
* **Observability.** Each module exports metrics with a module tag and logs
  with `site_id` and trace id (part 14).
* **Rollout.** Modules ship behind flags until built.

## Open questions

Open questions: none. Resolved by ADR-0029. The Java 25 vendor build is Amazon
Corretto 25, with key signing by the pipeline (ADR-0035, part 16).
