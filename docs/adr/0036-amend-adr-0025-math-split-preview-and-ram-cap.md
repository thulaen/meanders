# ADR-0036: Amend ADR-0025 for 13 GB cap, math library split, and Java 25 preview

Status: Accepted
Date: 2026-12-02
Decided by: Owner

## Context

Accepted ADR-0025 locked in enterprise Spring Boot, Apache, and Java 25
additions, leaving three tensions with later and earlier decisions:

1. ADR-0034 raised the Dell RAM cap from 12 GB to 13 GB, while ADR-0025
   still cites 12 GB.
2. ADR-0021 approved Hipparchus (Apache-2.0) for math/statistics, while
   ADR-0025 also added Apache Commons Statistics and Apache Commons Numbers,
   leaving their boundary unstated.
3. ADR-0025 included `StructuredTaskScope` (preview in Java 25, JEP 505)
   without deciding whether `--enable-preview` is turned on.

Per `docs/adr/README.md`, accepted ADRs are never edited in place; this ADR
amends ADR-0025.

## Decision

1. **RAM budget:** Every reference to the 12 GB RAM cap in ADR-0025 is
   superseded by the 13 GB RAM cap from ADR-0034.
2. **Math and statistics library boundary:** Keep both libraries with a
   single, non-overlapping split: **Hipparchus** (ADR-0021) owns linear
   algebra and matrix operations (such as L4.9 EASE), while **Apache Commons
   Statistics and Apache Commons Numbers** (ADR-0025) own meta-algorithm
   layer M2 statistical distributions and hypothesis tests.
3. **Java 25 preview features:** Enable `--enable-preview` on Java 25 so
   `StructuredTaskScope` (JEP 505) is used for bounded fan-out concurrency
   alongside finalized `ScopedValue` (JEP 506), and configure Error Prone,
   SpotBugs, and AOT cache generation around `--enable-preview`.

## Alternatives considered

* **Drop Apache Commons Statistics/Numbers and use Hipparchus everywhere.**
  Rejected; the owner chose to keep Apache Commons Statistics/Numbers for M2
  hypothesis testing while keeping Hipparchus for linear algebra.
* **Defer `StructuredTaskScope` until finalized.** Rejected; the owner chose
  to enable `--enable-preview` on Java 25 and configure the toolchain around
  it.

## Consequences

* **Easier:** Zero ambiguity between ADR-0021, ADR-0025, and ADR-0034; build
  agents have an explicit math-library split and clear Java 25 compiler/JVM
  flag direction.
* **Harder:** Enabling `--enable-preview` requires passing `--enable-preview`
  consistently across `javac`, runtime JVM flags, AOT cache generation, and
  static analysis configuration (Error Prone, SpotBugs).
* **To revisit:** Drop `--enable-preview` once `StructuredTaskScope` is
  finalized in a future Java LTS.
