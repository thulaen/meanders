# ADR-0079: Staged weekend suites on the Dell

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "yes" on 2026-12-02 to running the
weekend suites staged on the Dell. Drafted by an agent.

## Context

Part 23 reserved 5.0 GB for tests beside a reduced product at 8.0 GB, and ADR-0034
kept heavy tests on the Dell. Under ADR-0076 and ADR-0078 the product is never
degraded, so the reduced mode is gone and the 5.0 GB test block no longer fits.
The owner asked whether removing the weekend suites would lower quality
(it would: integration, chaos and full mutation runs need real services) and
whether suites can run one after another instead of all at once.

## Decision

1. **Staged suites.** The weekend full run executes in stages, one stage at a
   time. A stage starts only the containers it needs, runs its tests and tears
   them down before the next stage starts. The memory need is the largest
   stage, not the sum.
2. **Budget.** A stage may use at most `resources.test_stage_ceiling_gb` (2.4)
   in total, including the build and test JVMs. The figure comes from part 34:
   13.0 - 0.25 headroom - 10.35 (heavy-window services with the worker in its
   day setting). A stage that needs more is split.
3. **State.** Stages run in the heavy-window state with the worker in its day
   setting, so no heavy worker job and a test stage never run together.
4. **ADR-0034 item 4 stays.** Heavy tests stay on the Dell. The second machine
   is not used for tests, and its role in ADR-0034 is unchanged.
5. **Part 23.** The "reduced product mode" and the 8.0 GB and 5.0 GB figures are
   removed from part 23, which cites part 34.

## Alternatives considered

* Remove the weekend suites: lowers the quality bar, rejected.
* Move heavy tests to the second machine: its capacity could not be checked.

## Consequences

* The weekend run takes longer because stages are smaller. The first run
  measures whether it finishes inside the window.
* A stage that cannot fit 2.4 GB after splitting is reported as not feasible,
  and the waiver rule of ADR-0032 applies.
