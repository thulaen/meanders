# ADR-0056: Owner preference model for per-site policy defaults

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 11 (`docs/spec/11-mcp-toolkit-and-policy.md`) enforces per-site policy
defaults, while the owner repeatedly accepts or rejects proposed actions via
the dashboard and MCP tools. Without a preference model over that decision
history, the policy engine continues proposing action classes that the owner
consistently rejects for a given site, creating review fatigue.

## Decision

Add an **owner preference model** to the `policy` module in part 11
(`docs/spec/11-mcp-toolkit-and-policy.md`) and its traceability matrix
(`docs/traceability/11-mcp-toolkit-and-policy.md`, `REQ-11-072` and
`REQ-11-073`):

1. **Decision history as preference labels:** Every accept, reject (with reason
   code), and edit recorded from the dashboard and MCP becomes a labeled
   preference example per site and action class, stored in PostgreSQL with
   timestamps and policy version.
2. **Per-site policy default proposals (never silent override of safety):**
   Once a site/action pair reaches a minimum decision count
   (`policy.preference.min_decisions`, default `20`), the `policy` module
   proposes updated per-site policy defaults (e.g., tighter confidence floors
   or quieter cadence) surfaced in the dashboard for one-click owner approval.
   Hard safety invariants (ADR-0054 SMT checks, privacy redaction, and
   `Dangerous` action gates) can never be weakened by the preference model.
3. **Module ownership and feature flag:** Owned by the `policy` module (no new
   module); gated by OpenFeature flag `policy.owner_preference_model`
   (ADR-0028), off by default until phase 3.

## Alternatives considered

* **Silently mutating policy defaults without owner confirmation:** Risks
  unexpected policy drift; explicit proposal + versioned approval keeps the
  owner in control.
* **Static per-site configuration only:** Forces manual tuning as site habits
  evolve.

## Consequences

* Reduces repetitive review noise by learning per-site defaults from real owner
  accept/reject history while keeping all hard safety boundaries immutable.
* Amends `docs/spec/11-mcp-toolkit-and-policy.md` and
  `docs/traceability/11-mcp-toolkit-and-policy.md`.
* Open question: Should the minimum decision count before proposing a per-site
  default update be `20` (`policy.preference.min_decisions = 20`) (proposed:
  yes, `20` decisions to avoid reacting to small-sample noise; owner to confirm
  on ADR acceptance)?
