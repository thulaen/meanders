# ADR-0028: Feature flags with OpenFeature

Status: Accepted
Date: 2026-12-02
Decided by: Owner (approved all on 2026-12-02). Drafted by an agent.

## Context

ADR-0016 asked for a feature flag ADR when part 3 defines the first module. The
brief names OpenFeature. ADR-0017 makes method flags exist only while a method
is not built. Gap 69 asks for flags on methods, families and meta-algorithms.

## Decision

1. OpenFeature is the API. The provider reads flags from the settings module, so
   flags are versioned, audited and visible to agents through MCP.
2. Flags are named `module.feature`. Method flags are `methods.<family>.<number>`.
3. A flag has an owner, a purpose, a removal condition and a removal date. It defaults to off.
4. A flag exists only while its feature is unfinished. A build check fails if a
   flag outlives the feature that it hides, and if code reads a flag that is
   not declared.
5. Safety switches are not flags. An owner switch-off of a method, family or
   meta-algorithm is M1.10 and is shown on the dashboard.
6. Agents may turn an unfinished feature's flag on in a test environment only.
   In production, only the owner turns a flag on.

## Alternatives considered

* A hosted flag service: breaks the home-network telemetry rule and costs memory.
* Plain settings with no flag API: loses the standard interface and tooling.

## Consequences

* Each module declares its flags in its settings declarations (part 3).
* A flag that is left behind fails Tier 2, so cleanup is not optional.
