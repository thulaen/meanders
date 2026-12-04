# Release

Status: Approved by the owner on 2026-12-04 (ADR-0002, ADR-0003, ADR-0027, ADR-0035, ADR-0091, ADR-0100)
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
[ADR-0035](../adr/0035-java-vendor-signing-and-sibling-links.md),
[ADR-0100](../adr/0100-global-heavy-run-failure-and-fault-blocking.md),
[handoff brief](../handoff-brief.md)

## Context

Releases ship with no manual quality assurance. Seven automated gates decide
whether a release may be tagged and published. The owner chose gate 6 as
performance and gate 7 as security (ADR-0002) and set an interim ranking gate
(ADR-0003). This part specifies the release pipeline, signing, SBOMs,
provenance, versioning, the vendor build of Java 25 and the first release. It
covers gaps 37 (release side), 38, 41, 77 to 79, 82 and 92.

## Goals and non-goals

### Goals

1. A release that is reproducible, signed and traceable to a commit.
2. Seven named gates, all hard.
3. An update path that an owner can run without a developer.
4. A clear choice of the Java 25 vendor build.

### Non-goals

* Publishing to a public package registry. Releases are GitHub release assets
  and pinned images for the owner's own use, and the source is public.
* Manual sign-off inside the pipeline. The owner approves the specification and
  settings, and approves each release once, before the pipeline starts. After
  that the pipeline needs no manual step: the gates decide, and the pipeline
  signs and publishes.

## Design

Every gate is a Dagger function in TypeScript (ADR-0033). The release pipeline
calls the same functions as the commit, push and trunk tiers.

### Versioning and changelog

* **Conventional commits** drive the version. JReleaser computes the next
  version by semantic versioning from commit types, generates the changelog and
  creates the release.
* **Versions** apply to the application, the add-on and the bridge (if built).
  Settings, API and event schemas have their own compatibility rules (part 3).
* **Release cadence** follows ADR-0091 (amending ADR-0001): Release 1
  consolidates Phases 1–3 across build stages `B0`–`B5` (part 33), followed by
  `v2`–`v4` evolution (part 32). Pre-release tags mark release candidates, with
  patch releases as needed (ADR-0029, ADR-0091).

### The seven gates

| # | Gate | Check | Where it runs |
|---|---|---|---|
| 1 | Every feature proven to work | Full automated suites pass: unit, integration, contract, end-to-end, mutation, fuzz | Tier 4 |
| 2 | Ranking quality | nDCG@10 of at least 0.95 on top-10 order, once the labeled set has its minimum size. Before that, no worse than the champion and above the baseline floor (ADR-0003) | Tier 4, evaluation on the Dell runner |
| 3 | Precision@6 | Matches or beats the champion, with the floor from the first baseline | Tier 4 |
| 4 | Safety rules intact | The rule suites for placement safety (L10), content safety (C17), cannibalization (C6) and M1 guardrails pass | Tier 4 |
| 5 | Digital signatures | Artifacts and images are signed, and the signatures verify | Release job, after signing and before the tag is published |
| 6 | Performance | No p50 or p95 regression beyond the limits, and the memory cap (`resources.cap_gb`, part 34) holds under load | Tier 4 result counts for the release. Tier 3 runs the same checks earlier |
| 7 | Security | No known vulnerability above the set severity, an SBOM exists, and signed provenance verifies | Vulnerabilities and SBOM in Tier 4. Provenance in the release job, after signing and before the tag is published |

Because Release 1 ships the learned ranker and all 700 methods active
(ADR-0091, part 1), **all seven gates (including gates 2 and 3) apply to
Release 1**. Gates 2 and 3 may be recorded as `"not applicable"` (with reason
and automated verification that no ranker is included) only on a future
specialized release that contains no ranking model and changes none of its
inputs. Any release that ships a ranker or changes its inputs runs gates 2 and 3.

GPU checks run after a GPU worker exists (gap 41).

### Release pipeline

Order of events: the owner approves the release, then the pipeline starts, then
the pre-sign gates pass, then the release job builds, signs, writes provenance
and verifies, and only then the tag and the release are published.

0. **Owner approval.** The owner approves the release once, for a named
   commit and version, before the pipeline starts. An agent then starts the
   pipeline (ADR-0035). The pipeline refuses to start without that approval.
   There is no manual step after it.
1. **Request and pre-sign gates.** A release is requested only from a green
   `main` with a green heavy-run gate (`tools/hooks/check-heavy-gate.sh` with
   `MEANDERS_HEAVY_REQUIRE_STATE=1`, zero failed heavy runs, zero open faults,
   and zero unreviewed heavy-run findings per part 23 and ADR-0100). Tags are
   protected. The pipeline refuses to sign or publish unless gates 1 to 4 and 6,
   and the vulnerability and SBOM checks of gate 7, pass in Tier 4. No tag
   exists yet.
2. The pipeline builds from a clean checkout on the self-hosted runner with
   caches and workspace on the second SSD (part 4).
3. It builds the application image with buildpacks (ADR-0026), the add-on archive
   with Composer, and the front-end bundle inside the Gradle build. It then
   builds the application jar, the add-on archive and the front-end bundle a
   second time from the same commit and pinned inputs, and the checksums must
   match (see Reproducible builds below).
4. It produces CycloneDX SBOMs for each artifact.
5. It signs artifacts and images with Sigstore tooling and the stored key
   (ADR-0035), and writes signed SLSA provenance that records the commit, the
   builder, the inputs and the digests. The signature and the provenance are
   produced by the pipeline as part of the release job. No person signs.
6. It verifies its own signatures and provenance. This produces the results of
   gate 5 and of the provenance part of gate 7. It then runs the update drill
   on a scratch copy (part 4). All seven gates must now pass.
7. Only then does it publish the tag, the release assets, the changelog and the
   image digests. If any step from 2 to 6 fails, no tag is published.
8. It writes the release record: version, commit, image digests, SBOM hashes,
   gate results and the settings schema version.

### Reproducible builds

Reproducible means that two builds of the same commit with the same pinned
inputs give byte-identical outputs. The build uses fixed timestamps and sorted
archive entries. The release job compares the checksums of the application
jar, the add-on archive and the front-end bundle from its two builds, and
refuses to sign if they differ. Image digests are recorded in the release
record. The comparison covers the three files by default (proposed, owner to
confirm).

The GitHub repository settings allow direct pushes to `main`, block force pushes
and deletion, and protect tags (brief).

### Signing and verification (gaps 38 and 79)

* **Keyless signing** with Sigstore uses a short-lived certificate tied to the
  CI identity and a transparency log. Because the runner is self-hosted on a
  home network, keyless identity needs an OpenID Connect provider, which it
  lacks, so keyless signing is not used now (ADR-0035). The release is signed with a
  key held in the encrypted settings with a documented rotation: the release pipeline signs with it as part of the release job, after the
  pre-sign gates pass and before the tag is published. The owner's approval
  comes earlier, before the pipeline starts, so signing needs no further
  manual step. Agents start the pipeline and never read the key.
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

ADR-0035 chooses Amazon Corretto 25, a free
OpenJDK build with long-term updates, delivered inside the
application image by the buildpack and as a Gradle toolchain on the runner. The
toolchain is stored under `{DATA_ROOT}` (ADR-0013). The build verifies the
vendor's checksum. The exact version is pinned in the repository's toolchain declaration by the
commit that provisions the toolchain in Stage B0.5 (part 33, ADR-0089). Later changes to the pinned version
are reviewed commits, and the release record names the version.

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

Release 1 consolidates Phases 1–3 across `B0`–`B5` (ADR-0091, amending
ADR-0001). Because Release 1 ships the learned ranker and all 700 methods
active, **all seven gates apply** (including gates 2 and 3), and the release
record records every gate result.

## Alternatives considered

* **Manual sign-off inside the pipeline.** Contradicts the brief. The owner's
  single approval comes before the pipeline starts.
* **Publishing images to a public registry.** Not needed for one owner and adds
  an attack surface.
* **Keyless signing.** Gives short-lived identities but needs an identity provider the runner lacks. A later ADR may add it.

## Cross-cutting concerns

* **Security.** The pipeline signing key lives only in the encrypted settings and is never read by agents (ADR-0035). Release secrets live in encrypted settings.
* **Privacy.** Release assets contain no private details (ADR-0019), checked by
  the blocklist scan before publishing.
* **Testing.** The release pipeline itself is tested on a pre-release tag.
* **Observability.** The release record and gate durations are stored and shown.
* **Rollout.** The release pipeline is built after the quality gates and before
  the first feature release.

## Open questions

Open questions: none. Resolved by ADR-0029.
