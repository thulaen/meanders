# ADR-0032: 100 percent pass bar and waivers

Status: Accepted (amended in part by ADR-0098 and ADR-0100: 90 percent mutation score bar, 100 percent retained on all other gates, and global zero-exception heavy-run blocking)
Date: 2026-12-02
Decided by: Owner (thulaen)

## Context

Part 15 set 100 percent coverage and mutation on core logic and lower
thresholds elsewhere. The owner wants every test and every quality gate to pass
at 100 percent, with no exceptions, unless 100 percent cannot be reached.

## Decision

1. Every test and every quality gate passes at 100 percent: unit, integration,
   end-to-end, smoke, mutation, coverage (line, branch and MC/DC where part 15
   applies it), fuzzing, property-based and contract tests. The 80 and 70
   percent thresholds of part 15 are replaced.
2. If an agent believes 100 percent is not realistically reachable for the
   objective, it must say so in Aegis with the objective and the evidence.
3. An agent must make at most 3 fix attempts before a waiver may be requested.
   Aegis counts the attempts.
4. Only the owner grants a waiver. It is recorded with the gate, the reason, an
   expiry date and the attempt history, and it counts in the weekend report.
5. A flaky test is a failure. A quarantine is a waiver and follows the same rules.
6. The weekend full run on the Dell must pass at 100 percent, or list its
   waivers.

## Alternatives considered

* Keeping thresholds below 100 percent outside core logic: the owner rejected it.
* Waivers by agents: the owner decides.

## Consequences

* Waivers and their expiry are visible in the dashboard and in Aegis.
* Part 15 is amended in the same change as this ADR.
