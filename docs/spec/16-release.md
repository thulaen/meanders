# Release

Status: Approved by the owner on 2026-12-02 (amended parts reviewed and approved 2026-12-02)
Part: 16 of the Meanders specification
Related: [part 4](04-infrastructure.md), [part 8](08-ranking-learning-evaluation.md),
[part 13](13-security-and-privacy.md), [part 15](15-quality-gates.md),
[ADR-0001](../adr/0001-first-release-scope.md),
[ADR-0002](../adr/0002-release-gates-six-and-seven.md),
[ADR-0008](../adr/0008-mcp-remote-bridge.md),
[ADR-0026](../adr/0026-infrastructure-decisions.md),
[ADR-0003](../adr/0003-interim-ranking-gate-and-agent-labeling.md),
[ADR-0019](../adr/0019-license-and-site-privacy.md),
[ADR-0022](../adr/0022-java-se-25-lts.md),
[ADR-0027](../adr/0027-release-engineering-decisions.md),
[handoff brief](../handoff-brief.md)

## Context

Releases ship with no manual quality assurance. Seven automated gates decide
whether a release may be tagged and published. The owner chose gate 6 as
performance and gate 7 as security (ADR-0002) and set an interim ranking gate
(ADR-0003). This part specifies the release pipeline, signing, SBOMs,
provenance, versioning, the vendor build of Java 25 and the first release. It
covers gaps 37 (release side), 38, 41, 77, 79, 82 and 92.

## Goals and non-goals

### Goals

1. A release that is reproducible, signed and traceable to a commit.
2. Seven named gates, all hard.
3. An update path that an owner can run without a developer.
4. A clear choice of the Java 25 vendor build.

### Non-goals

* Publishing to a public package registry. Releases are GitHub release assets
  and pinned images for the owner's own use, and the source is public.
* Manual sign-off. The owner approves the specification and settings, and the
  pipeline approves releases.

## Design

Every gate is a Dagger function in TypeScript (ADR-0033). The release pipeline
calls the same functions as the commit, push and trunk tiers.

### Versioning and changelog

* **Conventional commits** drive the version. JReleaser computes the next
  version by semantic versioning from commit types, generates the changelog and
  creates the release.
* **Versions** apply to the application, the add-on and the bridge (if built).
  Settings, API and event schemas have their own compatibility rules (part 3).
* **Release phases** follow ADR-0001: release 1 is phase 1, then phases 2 and 3.
  Pre-release tags mark release candidates.

### The seven gates

| # | Gate | Check | Where it runs |
|---|---|---|---|
| 1 | Every feature proven to work | Full automated suites pass: unit, integration, contract, end-to-end, mutation, fuzz | Tier 4 |
| 2 | Ranking quality | nDCG@10 of at least 0.95 on top-10 order, once the labeled set has its minimum size. Before that, no worse than the champion and above the baseline floor (ADR-0003) | Tier 4, evaluation on the Dell runner |
| 3 | Precision@6 | Matches or beats the champion, with the floor from the first baseline | Tier 4 |
| 4 | Safety rules intact | The rule suites for placement safety (L10), content safety (C17), cannibalization (C6) and M1 guardrails pass | Tier 4 |
| 5 | Digital signatures | Artifacts and images are signed, and the signatures verify | Release pipeline |
| 6 | Performance | No p50 or p95 regression beyond the limits, and the 13 GB cap holds under load | Tier 3 and 4 |
| 7 | Security | No known vulnerability above the set severity, an SBOM exists, and signed provenance verifies | Tier 4 |

Gates 2 and 3 do not apply to a release that contains no ranking model
(release 1, part 1). The pipeline records "not applicable" with the reason and
checks that no ranker is included. A release that ships any ranker, or changes
its inputs, runs them.

GPU checks run after a GPU worker exists (gap 41).

### Release pipeline

1. A tag is requested only from a green `main`. Tags are protected, and the
   pipeline refuses to tag, sign or publish unless every Tier 4 gate passes.
2. The pipeline builds from a clean checkout on the self-hosted runner with
   caches and workspace on the second SSD (part 4).
3. It builds the application image with buildpacks (ADR-0026), the add-on archive
   with Composer, and the front-end bundle inside the Gradle build.
4. It produces CycloneDX SBOMs for each artifact.
5. It signs artifacts and images with Sigstore, and writes signed SLSA provenance
   that records the commit, the builder, the inputs and the digests.
6. It verifies its own signatures and provenance, runs the update drill on a
   scratch copy (part 4), and then publishes the release assets, the changelog
   and the image digests.
7. It writes the release record: version, commit, image digests, SBOM hashes,
   gate results and the settings schema version.

The GitHub repository settings allow direct pushes to `main`, block force pushes
and deletion, and protect tags (brief).

### Signing and verification (gaps 38 and 79)

* **Keyless signing** with Sigstore uses a short-lived certificate tied to the
  CI identity and a transparency log. Because the runner is self-hosted on a
  home network, keyless identity needs an OpenID Connect provider. If keyless
  signing cannot be made to work on the self-hosted runner, the fallback is a
  signing key held in the encrypted settings with a documented rotation. The
  decision is in ADR-0027.
* **Verification at update.** The update procedure (part 4) verifies the image
  signature and provenance against the expected identity before it starts any
  new container. An unverified artifact is refused.
* **The add-on archive** is signed and shows its checksum, so the owner can
  verify it before installing.
* **The Windows bridge.** If a dedicated bridge is built, it is signed with the
  same pipeline. The `mcp-remote` bridge is pinned by version and checksum
  (ADR-0008).

### SBOM, scans and licences (gaps 77 and 78)

CycloneDX SBOMs are generated per artifact. OWASP Dependency-Check runs against
a cached database, and the build fails on a finding above the set severity.
Licences are checked against ADR-0021 and the GPL-3.0-or-later licence of the
project (ADR-0019). Locked dependencies are verified against the lock files.

### Java 25 vendor build (ADR-0022)

ADR-0022 left the vendor build open. Proposal: use an OpenJDK build from a
widely used open distributor that publishes long-term updates for Java 25, under
a licence that allows free use and redistribution, delivered inside the
application image by the buildpack and as a Gradle toolchain on the runner. The
toolchain is stored under `{DATA_ROOT}` (ADR-0013). The build verifies the
vendor's checksum. The vendor and exact version are pinned when the specification
is approved and the build starts, and ADR-0027 records the choice.

### Start-up and size (gap 82)

The image includes the ahead-of-time cache and class-data sharing archive that
Java 25 supports. A start-up benchmark in Tier 3 fails on a regression. Native
images are used only for small tools.

### Upgrade path (gap 37)

Tier 4 migrates a copy of the previous release's data, runs the backward
compatibility suite for APIs, events and settings, and runs the update drill
with a failing version to prove automatic rollback (part 14).

### Documentation and accessibility at release

A release needs no stale docs, every setting with a tooltip, a generated
changelog, current ADRs, an accessibility statement and the Service Standard
checklist (part 12).

### First release

Release 1 is phase 1 (ADR-0001). Its gates 2 and 3 are "not applicable", and
the other five apply. The release record names this.

## Alternatives considered

* **Manual sign-off.** Contradicts the brief.
* **Publishing images to a public registry.** Not needed for one owner and adds
  an attack surface.
* **Keys only.** Simpler, but keyless signing gives short-lived identities when
  it can be made to work.

## Cross-cutting concerns

* **Security.** The pipeline holds no long-lived credentials where keyless
  signing works. Release secrets live in encrypted settings.
* **Privacy.** Release assets contain no private details (ADR-0019), checked by
  the blocklist scan before publishing.
* **Testing.** The release pipeline itself is tested on a pre-release tag.
* **Observability.** The release record and gate durations are stored and shown.
* **Rollout.** The release pipeline is built after the quality gates and before
  the first feature release.

## Open questions

1. **Java vendor build.** Which vendor do you prefer?
   Recommendation: choose when the build starts, from the vendors that publish
   free long-term builds of Java 25.
2. **Keyless or key signing.** Should the first release use a signing key?
   Recommendation: try keyless on the runner first, and fall back to a key.
3. **Release cadence.** Do you want releases tied to phases only?
   Recommendation: yes, with patch releases as needed.
