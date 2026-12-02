# ADR-0022: Use Java SE 25 LTS

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen)

## Context

The brief says "Java (current LTS at spec time)". The owner has named the
version: Java SE 25 LTS. An agent checked two primary sources on 2026-12-02:
the OpenJDK JDK 25 project page (General Availability on 2025-09-16, a
long-term support release from most vendors) and Oracle's Java SE support
roadmap (JDK 25 under a free-use licence for all users).

The Dell currently has OpenJDK 21 installed from the operating system's
packages, on the OS drive.

## Decision

The backend targets Java SE 25 (LTS). Gradle builds with a Java 25 toolchain,
and the Spring Boot version chosen at spec time must support it.

## Alternatives considered

* Staying on Java 21, the previous LTS and the version now installed. Rejected
  by the owner.
* A newer non-LTS release. Rejected: the brief asks for an LTS release.

## Consequences

* **Libraries.** Every library in ADR-0021 must support Java 25. This check
  is still open and is a release blocker for the pinned versions.
* **Install location.** The Java 25 toolchain must live on the second SSD, not
  on the OS drive (ADR-0013). Gradle's toolchain download must target the
  cache folder under `/srv/data`. Installing it is build work and waits for
  the owner's approval of the specification.
* **Distribution.** The vendor build of Java 25 (for example an OpenJDK
  build) is not chosen yet. Part 3 or part 16 must decide it, together with
  signing and the licence terms of that build.
* **Start-up.** Java 25 includes the ahead-of-time cache improvements that
  the brief's start-up goal (gap 82) relies on. The details are verified when
  part 4 specifies the memory and start-up budget.
* The brief's wording "current LTS" is superseded by this ADR.
