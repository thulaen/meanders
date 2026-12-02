# ADR-0027: Release engineering decisions

Status: Accepted (items 2 and 3 superseded by ADR-0035)
Date: 2026-12-02
Decided by: Owner (approved all on 2026-12-02). Drafted by an agent.

## Context

ADR-0022 left the vendor build of Java 25 open and asked part 3 or part 16 to
decide it. ADR-0002 and the brief fix the seven release gates and the use of
JReleaser, conventional commits and SLSA provenance with Sigstore. Part 16 of
the specification gives the detail. This ADR records the choices the owner has
not yet made.

## Decision

1. **Versioning.** Conventional commits drive semantic versions through
   JReleaser. Releases follow the phases of ADR-0001.
2. **Signing (superseded by ADR-0035).** Try keyless Sigstore signing on the self-hosted runner first. If
   it cannot work there, sign with a key held in the encrypted settings, with a
   documented rotation. The update procedure refuses any unverified artifact.
3. **Java vendor build (superseded by ADR-0035).** Use an OpenJDK build from a widely used open
   distributor that publishes free long-term updates for Java 25. The owner
   picks the vendor when the build starts. The build verifies its checksum and
   stores it under the data root.
4. **Not-applicable gates.** Gates 2 and 3 are recorded as "not applicable" for a
   release that contains no ranking model. They apply to any release that
   ships or changes a ranker.
5. **Distribution.** Release assets are GitHub release files and pinned images
   for the owner's own use. No public image registry.

## Alternatives considered

* Manual sign-off: contradicts the brief.
* A public registry: not needed for one owner, and adds attack surface.
* Key signing only: simpler, but keyless identities are short lived.

## Consequences

* The pipeline needs an OpenID Connect identity on the self-hosted runner for
  keyless signing, or a key to protect.
* A release that skips gates 2 and 3 must show that it ships no ranker.
