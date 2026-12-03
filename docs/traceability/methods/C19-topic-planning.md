# Traceability: family C19, topic planning

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [C19](../../methods/C19-topic-planning.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-C19-001 | C19.1 assigns every candidate page to a fixed topic group and rotates groups across runs while enforcing `planning.max_articles_per_group_per_run`. | C19.1 Topic-group assignment and rotation | `Normal` group served 10 days ago ranks ahead of `Normal` group served more recently; per-group cap holds. | All groups were served on the same day, expect deterministic tie-break (derived). | none yet |
| REQ-C19-002 | C19.2 updates topic-group health statistics from the ledger, demotes a group with at least `planning.group_health_min_articles` published articles at least `planning.group_health_age_weeks` old to `Low` priority when its impression share falls below `planning.group_health_min_impression_share`, and returns a demoted group to `Normal` when that share reaches the threshold. | C19.2 Group health and priority demotion | Group with 5 published 6-week-old articles and 0 with impressions is demoted to `Low`; once 1 of 5 (20 percent) gets impressions it returns to `Normal`. | Group has fewer than `planning.group_health_min_articles` published articles old enough, expect not demoted yet (derived). | none yet |
| REQ-C19-003 | C19.3 enforces Support-tier spacing (`planning.support_spacing_days`), round caps, and holding periods for every supported page. | C19.3 Support rounds, spacing, and holding | Support article 10 days after previous one is blocked; article past spacing passes. | Page enters round 1 with zero prior support articles, expect spacing check passes (derived). | none yet |
| REQ-C19-004 | C19.4 transitions `Holding` pages after their hold completes to graduated (`planning.graduate_max_pos`), advanced to round 2, or retired based on ranking movement. | C19.4 Page-state transitions (graduate, advance, retire) | Page moving from position 12 to 6 graduates; page with sufficient improvement advances; stagnant page retires. | Page sits at exact `graduate_max_pos`, expect graduation (derived). | none yet |
| REQ-C19-005 | C19.5 looks for a Google core update announced within `planning.core_update_lookback_days` and postpones C19.4 graduations, advances, and retirements only when that update is still rolling out or finished fewer than `planning.core_update_settle_days` ago, while daily planning continues. | C19.5 Core-update postponement of page-state transitions | Active core update postpones a pending graduation while normal planning continues; fifteen days after the update finishes, transitions resume. | Core update finished 13 days ago, inside `planning.core_update_settle_days`, expect transitions still postponed (derived). | none yet |
| REQ-C19-006 | C19.6 matches `Written` ledger rows against newly ingested threads to mark them `Published`, and marks unmatched rows past `planning.not_found_expiry_days` as `Not found`. | C19.6 Publication check and Not-found expiry | `Written` row matching a new thread title becomes `Published`; unmatched row past expiry becomes `Not found`. | Multiple threads share similar title words, expect best exact/canonical match used (derived). | none yet |
| REQ-C19-007 | C19.7 refreshes ranking metrics and 30-day link counts for `Pages` rows whose `Last checked` date is empty or older than `planning.ranking_recheck_days`. | C19.7 Ranking check | Page last checked 15 days ago is refreshed and its 30-day link count updated. | Page checked yesterday, expect skipped cleanly (derived). | none yet |
| REQ-C19-008 | C19.8 checks `Published` rows at least `planning.index_check_wait_days` old for Search Console impressions, marking zero-impression rows `Not indexed` and activating the indexing throttle when triggered. | C19.8 Index check and indexing throttle | Published article with 0 impressions after wait window becomes `Not indexed`; throttle caps run slots when ratio exceeded. | Published article younger than `index_check_wait_days`, expect not checked yet (derived). | none yet |
| REQ-C19-009 | C19.9 marks `Planned` rows older than `planning.plan_expiry_hours` as `Expired plan`; a plan approved more than `planning.late_approval_recheck_hours` after creation triggers a re-read of the ledger and a re-check of link limits (L11) and duplicates (C6), dropping articles that no longer pass; younger lost plans continue on resume. | C19.9 Plan expiry and lost-plan continuation | 49-hour-old `Planned` row becomes `Expired plan`; 25-hour late approval triggers a full re-check; 10-hour-old `Planned` row is returned on resume. | `Planned` row at exact expiry boundary, expect deterministic expiry handling (derived). | none yet |
| REQ-C19-010 | C19.10 protects ledger integrity across concurrent agent runs by preventing duplicate reservations on the same page and preserving immutable history (fixed integrity rules). | C19.10 Ledger concurrency and immutability guard | Two concurrent runs targeting the same page cause the second to fail/skip cleanly without corrupting the first. | Attempt to overwrite an immutable completed ledger row, expect rejection (derived). | none yet |
| REQ-C19-011 | Each C19 method is gated by an OpenFeature flag `methods.c19.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-C19-012 | Each C19 method emits telemetry reporting call count, p50 and p95 duration, state transitions by type, throttle activations, and concurrency conflicts. | Feature flags and telemetry | Execute C19 planning cycle and verify call count, duration quantiles, state-transition-by-type, throttle-activation, and concurrency-conflict counters update (derived). | High-cardinality article titles excluded from metric tags (derived). | none yet |

## Findings

* C19.2 states `planning.group_health_min_articles` and
  `planning.group_health_min_impression_share`, which duplicate part 9's
  `ledger.group.demote_min` and `ledger.group.demote_ratio`, and
  `planning.group_health_age_weeks`, which restates part 9's six-week prose.
  C19.3, C19.4, C19.6, C19.7 and C19.8 state `planning.support_spacing_days`,
  `planning.round1_max_supports`, `planning.hold_weeks`,
  `planning.graduate_max_pos`, `planning.advance_min_gain_places`,
  `planning.round2_max_supports`, `planning.not_found_expiry_days` (plus
  3-day min-age prose), `planning.ranking_recheck_days`,
  `planning.index_check_wait_days`, `planning.throttle_window_days` and
  `planning.throttle_not_indexed_share`, which duplicate part 9 and part 27's
  `ledger.support.*`, `ledger.publish.*`, `ledger.check.*` and
  `ledger.throttle.*` settings. C19.9 states `planning.plan_expiry_hours` and
  `planning.late_approval_recheck_hours`, which overlap part 9's
  `ledger.plan.expiry_hours` and `ledger.plan.late_approval_hours`. ADR-0084
  keeps the C19 record's names and limits for now; the ownership must be
  aligned before code that implements C19.2–C19.4 or C19.6–C19.9.
