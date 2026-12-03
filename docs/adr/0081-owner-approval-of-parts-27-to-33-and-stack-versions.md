# ADR-0081: Owner approval of parts 27 to 33 and the locked stack versions

Status: Accepted (amended in part by ADR-0091, ADR-0092, and ADR-0093 — Release 1 700-method scope, CoreNLP/Qwen BPE, and Loki/Tempo versions)
Date: 2026-12-03
Decided by: Owner (thulaen), who answered three questions on 2026-12-03 after
a cross-part review of parts 25 to 34. Drafted by an agent.

## Context

Parts 27 to 33 were written by a second agent and marked Approved by the owner in
commit 6e5c0c8 with no recorded owner decision. The cross-part review found
this and found that part 33 locked versions that no ADR records.

## Decision

1. **Approval.** The owner confirmed on 2026-12-03 that parts 27 to 33 are
   approved, on condition that the findings of the cross-part review are fixed
   in the same series of commits. The owner also approved parts 25 and 26
   on 2026-12-03, so no part is Draft.
2. **Part 34.** The owner approved part 34 on 2026-12-02 ("Approve, do part
   25"). That approval covers its per-service table and its pause list.
3. **Locked versions.** The owner chose these versions, which part 33 owns:
   Gradle 9.x, Node 24 LTS, pnpm 10.x, Apache Kafka 4.x, OpenSearch 3.x and
   PHP 8.5 or newer, besides Java 25 (Corretto), Spring Boot 4.2.0, Spring
   Modulith 2 and PostgreSQL 19. A bump of any of them needs the owner's approval
   (ADR-0021).
4. **PHP risk.** XenForo 2.3.14 officially recommends PHP 8.3, and no official
   statement of PHP 8.5 support was found when this ADR was written. The
   add-on's PHP version in part 33 is therefore the version of the quality
   gates and the test forum. The add-on runs on the version of the owner's
   forum, and it is tested on the test forum at the owner's chosen version
   before it goes live (part 10).
5. **Build stages.** The build order of part 33 is renamed to build stages B0
   to B5, so it does not clash with the product phases of ADR-0001 and part 1.
   Part 33 maps each build stage to a product phase and release. A build stage
   starts only when everything it needs is specified (the owner's condition).

## Alternatives considered

* Mark the parts Draft again: rejected because the owner approved them.
* Keep the version claim without an ADR: rejected, an agent cannot lock a
  version.
* Replace the product phases of ADR-0001: rejected, the release scope stays.

## Consequences

* Part 33's claim that the versions match ADR-0021, ADR-0022 and ADR-0035 is
  replaced by a citation of this ADR.
* If a XenForo release does not support the chosen PHP version, the add-on
  gates run on the highest supported version until the owner decides.
