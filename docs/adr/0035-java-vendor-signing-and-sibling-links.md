# ADR-0035: Java vendor, release signing and sibling-link rule

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen)

## Context

Part 18 listed three decisions that block code under ADR-0031: the Java 25
vendor build (row Z, ADR-0027), keyless or key signing (row AA, ADR-0027), and
the L16 sibling-link question. The owner answered all three.

## Decision

1. **Java vendor build.** Amazon Corretto 25, the free OpenJDK build with
   long-term updates. The buildpack image and the Gradle toolchain on the runner
   pin its exact version and verify its published checksum. The toolchain is
   stored under `{DATA_ROOT}` (ADR-0013).
2. **Release signing.** The owner wants agents to sign releases on their behalf.
   The release pipeline (ADR-0033) signs automatically with a signing key held
   in the encrypted settings (ADR-0019), after the release gates pass and the
   owner has approved the release. Agents start the pipeline. They never read,
   print or copy the key, and the key is never in the repository, a log or an
   image. The key has a documented rotation. Keyless signing is not used now,
   because it needs an identity provider that the home-network runner lacks. A
   later ADR may add it.
3. **Sibling-link rule.** The optional plugin rule "link a published article in
   the same topic group so none is left unlinked" is a setting of L16.10, not a
   new method, because it is a rule about required links and not a score.

## Consequences

* Part 16 and part 18 close rows Z and AA. ADR-0027 items 2 and 3 are superseded
  as far as they left these choices open.
* The L16 method record gains the setting `cluster.sibling.required_links`
  (default 0, limits 0 to 1), and open question 4 of L16 is closed.
* Signing by the pipeline is attested by the key, not by the person who
  started the run, so the owner's release approval stays the control.

Clarification: the phrase "after the release gates pass and the owner has
approved the release" does not set an order between the two. The owner approves
the release first, once, for a named commit and version, before the pipeline
starts. Then the pipeline signs inside the release job, after the pre-sign gates
pass (part 16, Release pipeline).
