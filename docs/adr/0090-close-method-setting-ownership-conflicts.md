# ADR-0090: Close all twelve method-record setting ownership conflicts

Status: Accepted
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the specification completion and
pipeline hardening plan on 2026-12-03. Drafted by an agent.

## Context

ADR-0083 and ADR-0084 deferred 12 method records (`C6.9`, `C13.1`, `C13.4`,
`C18.10`, `C19.2`, `C19.3`, `C19.4`, `C19.6`, `C19.7`, `C19.8`, `C19.9`, and
`C20.5`) whose setting names or ranges duplicated settings owned by Parts 2, 5,
8, 9, and 27. Keeping that open exception left one unresolved conflict in Part
18 and `docs/traceability/CROSS-PART.md`.

## Decision

This ADR closes ADR-0083 and ADR-0084 permanently so zero open setting
conflicts remain anywhere in the specification.

1. **Single canonical setting name per rule (ADR-0074):** Each of the 12 method
   records drops its duplicate local setting name and cites the single
   canonical setting owned by Parts 2, 5, 8, 9, and indexed in Part 27:
   * `C6.9`: `retry.max_tries` -> `ledger.dup.max_tries` (Part 9);
     `retry.late_approval_hours` -> `ledger.plan.late_approval_hours` (Part 9).
   * `C13.1`: `opportunity.window_days` -> `ledger.pull.days` (Part 9);
     `opportunity.data_lag_days` -> `guard.fresh.gsc_lag_days` (Part 9 / M1.9);
     `opportunity.min_impressions` -> `ledger.candidate.min_impressions` (Part 9).
   * `C13.4`: tier sweet spots -> `ledger.tier.t1_pos`, `ledger.tier.t2_pos`,
     `ledger.tier.t4_pos` (Part 9); `opportunity.max_articles_per_run` ->
     `ledger.run.max_articles` (Part 9); `opportunity.throttled_max_articles`
     -> `ledger.throttle.max_articles` (Part 9).
   * `C18.10`: `c18.lag_days_gsc` -> `guard.fresh.gsc_lag_days` (Part 9);
     `c18.lag_days_ga4` -> `guard.fresh.ga4_lag_days` (Part 5);
     `c18.window_weeks` -> `evidence.did.window_weeks` (Part 8).
   * `C19.2`: `planning.group_health_min_articles` -> `ledger.group.demote_min`
     (Part 9); `planning.group_health_min_impression_share` ->
     `ledger.group.demote_ratio` (Part 9); `planning.group_health_age_weeks` ->
     new canonical Part 9 setting `ledger.group.demote_age_weeks` (default `6`,
     range `6 to 12` weeks, `approved (ADR-0090)`), keeping Part 8's
     `evidence.did.window_weeks` (`4 to 8` weeks) solely for DiD evaluation.
   * `C19.3`, `C19.4`, `C19.6`, `C19.7`, `C19.8`, `C19.9`:
     `planning.support_spacing_days` -> `ledger.support.spacing_days`;
     `planning.round1_max_supports` -> `ledger.support.round1_max`;
     `planning.hold_weeks` -> `ledger.support.hold_weeks`;
     `planning.graduate_max_pos` -> `ledger.support.graduate_position`;
     `planning.advance_min_gain_places` -> `ledger.support.improve_places`;
     `planning.round2_max_supports` -> `ledger.support.round2_max`;
     `planning.not_found_expiry_days` -> `ledger.publish.not_found_days` (and
     min age -> `ledger.publish.min_age_days`);
     `planning.ranking_recheck_days` -> `ledger.check.rank_age_days`;
     `planning.index_check_wait_days` -> `ledger.check.index_days`;
     `planning.throttle_window_days` -> `ledger.throttle.window_days`;
     `planning.throttle_not_indexed_share` -> `ledger.throttle.ratio`;
     `planning.late_approval_recheck_hours` -> `ledger.plan.late_approval_hours`;
     `planning.plan_expiry_hours` -> `ledger.plan.expiry_hours` (all Part 9).
   * `C20.5`: `chunking.max_tokens` stays owned by Part 2 and indexed in Part
     27; C20.5 cites Part 2 without restating a conflicting default or range.
2. **Preserve stricter plugin-tested safety limits:** Where a method record
   carried a narrower, plugin-tested safe range than Part 27's initial
   `proposed` range, Part 27 tightens its allowed range to the intersection
   containing the approved default and sets Range status to `approved`
   (ADR-0090), so no safety rule widens without evidence.

## Alternatives considered

* **Keep duplicate names in the method records:** Rejected; violates ADR-0074
  SSOT and would fail readiness rule R14.
* **Adopt Part 27's wider proposed ranges blindly:** Rejected; could loosen
  proven plugin guardrails before live measurement.

## Consequences

* `docs/spec/18-open-questions.md`, `docs/traceability/CROSS-PART.md`,
  `docs/spec/09-ledger-and-planning.md`, `docs/spec/27-configuration-registry.md`,
  the 12 method records, and the `## Findings` sections of `C6`, `C13`, `C18`,
  `C19`, and `C20` are updated in the follow-up specification commit to record
  **zero open conflicts**; code for the 12 methods remains gated until those
  files are updated.
* Once those follow-up updates land, ADR-0031's strict specification-first rule
  returns to 100% enforcement with zero exceptions.
