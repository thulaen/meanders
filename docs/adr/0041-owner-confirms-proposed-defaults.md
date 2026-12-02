# ADR-0041: Owner confirms the proposed defaults of the closing pass

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen), who answered "approve all" to the batch in
`docs/traceability/OWNER-DECISIONS.md`.

## Context

The closing pass of ADR-0031 (traceability files for parts 1 to 23) fixed
contradictions and open questions, and wrote proposed defaults for settings
that the specification had left without a value. Each was marked "proposed,
owner to confirm" and listed in `docs/traceability/OWNER-DECISIONS.md`.

## Decision

1. Every row of `docs/traceability/OWNER-DECISIONS.md` is approved as written,
   including the proposed defaults, the design statements, the clarification of
   ADR-0035 (owner approval comes first, then the pipeline signs inside the
   release job) and the Dagger rootless-sandbox pass condition.
2. The "proposed, owner to confirm" markers in the specification are replaced
   by "confirmed by the owner in ADR-0041". The values stay settings with
   limits (ADR-0017, ADR-0020), so the owner or the autotuner can change them
   later inside their bands.

## Consequences

* The findings of the closing pass are closed. Part 18 lists what is still
  open before code: the readiness-check specification and its hook changes, the
  Dagger rootless-sandbox test, and the Corretto 25 install.
* `docs/traceability/CLOSING-RULES.md` is removed because the pass is over.
