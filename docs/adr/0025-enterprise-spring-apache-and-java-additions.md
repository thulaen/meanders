# ADR-0025: Enterprise Spring Boot, Apache, and Java 25 stack additions

Status: Accepted (memory cap superseded in part by ADR-0034 and ADR-0036)
Date: 2026-12-02
Decided by: Owner

## Context

The handoff brief (`docs/handoff-brief.md`) and ADR-0022 establish Java 25
LTS, Spring Boot, Spring Modulith, PostgreSQL 19 (with Row-Level Security
and one schema per module), OpenSearch, Kafka, Temporal, and a 12 GB RAM
cap, along with enterprise quality gates (fuzz testing of external parsers,
N+1 query checks, Parquet export, Google OAuth, and low-overhead
observability). Several foundational Spring Boot, Apache, and Java 25
libraries and mechanisms needed to wire those requirements cleanly were not
yet named in the brief or earlier ADRs.

## Decision

Meanders locks in and wires the following enterprise-grade Spring Boot,
Apache, and Java 25 components across the specification and build (all
runtime dependencies are GPL-3.0-or-later compatible and sized for the
12 GB RAM budget; test-only dependencies are noted where their licence
differs):

### Spring Boot and Spring ecosystem

* **Spring Data JDBC and jOOQ (open-source Apache-2.0 edition for
  PostgreSQL)** for persistence, instead of Hibernate/JPA, to avoid ORM
  memory overhead, lazy-loading bugs, and N+1 surprises while supporting
  one-schema-per-module and Row-Level Security.
* **RFC 9457 `ProblemDetail`** (built into Spring MVC) for standardized,
  machine-readable error responses feeding the dashboard Error Center and
  "copy diagnostics".
* **Spring `RestClient` with declarative `@HttpExchange` interfaces** backed
  by `java.net.http.HttpClient` for virtual-thread-friendly calls to external
  APIs (XenForo, Search Console, GA4, Bing Webmaster, PageSpeed Insights,
  CrUX, and the Google Search Status feed).
* **Spring Security OAuth2 Client** for Google OAuth token storage,
  automatic refresh, and revocation handling (gap 15).
* **Spring Boot `@ServiceConnection` (Testcontainers)** for Tier 2
  integration tests (ADR-0011, ADR-0023) and **Spring Boot graceful
  shutdown** with Actuator readiness/liveness probes to drain MCP calls,
  Kafka consumers, and Temporal workers cleanly during updates (gap 37).

### Apache ecosystem

* **Apache Parquet (`parquet-java`) and Apache Arrow** for typed, low-memory
  columnar import/export (gap 70) and feature-store snapshots (gap 61).
* **Apache Commons Statistics and Apache Commons Numbers** for statistical
  distributions, hypothesis tests, and numerical routines in meta-algorithm
  layer M2 (significance testing, difference-in-differences, multiple-testing
  control).
* **Apache Lucene Analyzers and ICU (`lucene-analysis-common`,
  `lucene-analysis-icu`)** for lightweight in-process tokenization, stemming,
  and Unicode normalization matching OpenSearch across C6, C7, C9, and C10.
* **Apache Tika** (`tika-core` plus only the specific HTML/text parsers
  needed, with strict parser resource limits) for safe text and metadata
  extraction and encoding detection on external pages submitted through MCP
  tools.

### Core Java 25 and JVM quality

* **`ScopedValue`** (finalized in Java 25) to replace `ThreadLocal` on
  virtual threads for propagating `site_id` (gap 67), RLS context, and trace
  IDs without memory leaks, alongside **`StructuredTaskScope`** (where
  preview is enabled or once finalized) for bounded fan-out concurrency.
* **Java Flight Recorder (JFR) and JFR Event Streaming** for continuous,
  sub-1% overhead CPU, allocation, and lock profiling inside the 12 GB RAM
  cap.
* **JSpecify (`@NullMarked` / `@Nullable`)** as the standard nullness
  annotation set wired into NullAway and Spring.
* **Jazzer** (Apache-2.0, JVM coverage-guided fuzzer) and **jqwik**
  (EPL-2.0, test-only dependency never linked into the distributed runtime
  artifact, property-based testing) to fulfill the fuzz-testing requirement
  for every parser of outside data (gap 81) and strengthen core-logic test
  suites.
* **HikariCP with PostgreSQL `SET LOCAL` RLS session binding** on every
  transaction, paired with **datasource-proxy** in Tier 2 tests to fail CI
  automatically on N+1 queries.

## Alternatives considered

* **Hibernate / Spring Data JPA.** Higher heap footprint, proxy/lazy-loading
  hazards, and harder to enforce strict per-module schema boundaries and N+1
  guarantees than Spring Data JDBC + jOOQ.
* **Spring WebFlux / Reactor `WebClient`.** Unnecessary reactive complexity
  now that Java 25 virtual threads handle blocking I/O cleanly with
  `RestClient`.
* **Hand-rolled statistical math, OAuth refresh, or fuzz harnesses.** Higher
  defect risk and maintenance burden than battle-tested Apache Commons,
  Spring Security OAuth2 Client, Jazzer, and jqwik.

## Consequences

* **Easier:** Persistence, OAuth, error diagnostics, Parquet exports,
  statistical testing, fuzzing, and N+1 enforcement have concrete, wired
  implementations with zero ambiguity for specification writers and build
  agents.
* **Harder:** Slightly larger Gradle version catalog; `jOOQ` code generation
  and `Jazzer` fuzz targets must be wired into Gradle tasks and Tier 2/3/4
  gates on `/srv/data`.
* **To revisit:** Re-verify exact Maven coordinates, versions, and licences
  (following ADR-0021) when the specification's build part is approved.
