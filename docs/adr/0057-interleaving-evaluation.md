# ADR-0057: Interleaving evaluation for live link suggestions through the add-on

Status: Proposed
Date: 2026-12-02
Decided by: Agent (needs owner approval)

## Context

Part 8 (`docs/spec/08-ranking-learning-evaluation.md`) evaluates ranker
challengers offline, while part 10 (`docs/spec/10-xenforo-add-on.md`) surfaces
link suggestion batches to the owner in the XenForo admin panel (ACP) review
queue. Because Meanders serves a single owner rather than high-volume A/B
traffic, traditional split tests lack statistical power. Team-draft
interleaving compares champion and challenger rankers on the exact same ACP
review session with far higher sensitivity and zero disruption.

## Decision

Add **team-draft interleaving evaluation** for live link suggestions through
the XenForo add-on in parts 8 and 10 (`REQ-10-055` and `REQ-10-056`):

1. **Team-draft interleaving in the `ranking` module:** When a challenger
   ranker passes offline gates, the `ranking` module constructs a single
   deduplicated interleaved suggestion list from the champion and challenger
   using team-draft interleaving (randomizing first-pick coin flip per session)
   and records opaque team-assignment metadata server-side (never exposing
   which model produced each item to the ACP UI so owner judgment stays blind).
2. **Pull-based add-on telemetry and credit attribution (ADR-0004):** The
   XenForo add-on (part 10) renders the interleaved list identically to normal
   suggestions in the ACP review queue, stores `interleaving_session_id`
   alongside each accept/reject decision record, and returns it in the polled
   feedback endpoint response when Meanders polls the add-on (zero inbound
   connections to the primary host). The `ranking` module attributes accepted
   links to the winning team and computes a paired sign-test / preference score
   over the evaluation window (`ranking.interleaving.min_sessions`, default
   `50`).
3. **Module ownership and feature flag:** Owned by `ranking` (interleaving
   logic and attribution) and `xenforo-addon` (session ID storage and polled
   feedback pass-through; no new module); gated by OpenFeature flag
   `ranking.interleaving_eval` (ADR-0028), off by default until phase 3.

## Alternatives considered

* **Session-level A/B split testing:** Requires an order of magnitude more
  owner sessions to reach significance.
* **Offline evaluation only:** Cannot capture subtle ACP review preferences
  that appear only during real suggestion review.

## Consequences

* Gives Meanders high-sensitivity, blind online challenger evaluation for a
  single owner without exposing live forum visitors to experiments.
* Amends `docs/spec/08-ranking-learning-evaluation.md`,
  `docs/spec/10-xenforo-add-on.md`, and
  `docs/traceability/10-xenforo-add-on.md`.
* Open question: Should the minimum number of paired interleaving sessions
  before declaring a challenger winner be `50` (`ranking.interleaving.min_sessions = 50`)
  (proposed: yes, `50` sessions for reliable paired sign-test power; owner to
  confirm on ADR acceptance)?
