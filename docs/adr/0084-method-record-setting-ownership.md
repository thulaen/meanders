# ADR-0084: Method record setting ownership

Status: Superseded by ADR-0090 (closed)
Date: 2026-12-03
Decided by: Owner, who answered the build agent's questions on
2026-12-03. Drafted by the build agent.

## Context

ADR-0083 kept the C6.9 and C19.9 retry, late-approval and plan-expiry names.
The same review found more method-record settings that approved parts also
own, with different names or ranges:

* C13.1 names `opportunity.window_days`, `opportunity.data_lag_days` and
  `opportunity.min_impressions`; part 9 and part 27 own `ledger.pull.days`,
  `guard.fresh.gsc_lag_days` (also M1.9) and `ledger.candidate.min_impressions`.
* C13.4 names the tier sweet spots, `opportunity.max_articles_per_run` and
  `opportunity.throttled_max_articles`; part 9 and part 27 own the same values
  as `ledger.tier.t1_pos`, `ledger.tier.t2_pos`, `ledger.tier.t4_pos`,
  `ledger.run.max_articles` and `ledger.throttle.max_articles`.
* C18.10 names `c18.lag_days_gsc`, which M1.9 and part 9 own as
  `guard.fresh.gsc_lag_days`, and `c18.lag_days_ga4`, which M1.9 and part 5
  own as `guard.fresh.ga4_lag_days`; its `c18.window_weeks` restates part 8's
  `evidence.did.window_weeks`.
* C19.2 names `planning.group_health_min_articles` and
  `planning.group_health_min_impression_share`, which duplicate part 9's
  `ledger.group.demote_min` and `ledger.group.demote_ratio`, and
  `planning.group_health_age_weeks`, which restates part 9's six-week prose.
* C19.3, C19.4, C19.6, C19.7 and C19.8 name `planning.support_spacing_days`,
  `planning.round1_max_supports`, `planning.hold_weeks`,
  `planning.graduate_max_pos`, `planning.advance_min_gain_places`,
  `planning.round2_max_supports`, `planning.not_found_expiry_days` (plus
  3-day min-age prose), `planning.ranking_recheck_days`,
  `planning.index_check_wait_days`, `planning.throttle_window_days` and
  `planning.throttle_not_indexed_share`, which duplicate part 9 and part 27's
  `ledger.support.*`, `ledger.publish.*`, `ledger.check.*` and
  `ledger.throttle.*` settings.
* C20.5 names `chunking.max_tokens`, which part 2 owns and part 27 registers.

Part 27 gives the part-owned names different ranges. ADR-0074 requires one
owner per setting, so the duplicate names and ranges cannot both stand before
code implements these methods.

## Decision

Keep the method records' names and limits for now. The part 9, part 2, part 5
and part 8 names stay as recorded until a later owner-approved record change,
or a part 9, part 2, part 5, part 8 and part 27 correction, aligns the
ownership.

This item is a narrow prerequisite for code that implements C6.9, C13.1, C13.4,
C18.10, C19.2, C19.3, C19.4, C19.6, C19.7, C19.8, C19.9 or C20.5. It supersedes
ADR-0031's consequence in part for this item only; other open items stay under
ADR-0031. It extends ADR-0083, which keeps its own decision text.

## Alternatives considered

* Adopt the part names and ranges now: widens or narrows the plugin rules
  without evidence.
* Rewrite part 9, part 2, part 5, part 8 and part 27 now: they own other
  module settings and need their own review.

## Consequences

* The named methods keep their records' names and limits for now.
* Part 18, CROSS-PART.md and each affected family's findings section name the
  conflict.
* ADR-0031 is superseded in part by this ADR for this one item.
* No code implementing these methods is written until the ownership is
  aligned.
