# ADR-0020: Search-model decisions: phasing, full automation and no freezes

Status: Accepted
Date: 2026-12-02
Decided by: Owner (thulaen)

## Context

Part 21 (search-model) ended with open questions. The owner answered them.
Some answers change decisions in the brief or in earlier ADRs.

## Decision

1. **Phasing.** Steps A to D are approved, so history starts recording in
   release 1. This supersedes ADR-0001's Phase 1 scope: Steps A (ingestion,
   snapshots, forum crawl, update timeline, backfill) and B (features and
   outcome labels) join release 1.
2. **Feeding the ranking system.** The search-model's signal weights feed the
   ranking system. The autotuner manages them so they stay stable, and good
   quality gates prevent regressions.
3. **Fully automatic.** No owner approval gate applies to the whole
   autotuner, not only to the search-model weights. This overrides the
   brief's "Owner approval for large changes". Safety comes from floors,
   ceilings, step limits, automatic rollback, one-click rollback, the release
   gates and the owner safety switch.
4. **No freezes.** Core and spam updates never pause link placement or
   tuning. Update windows only flag data so lift estimates and training
   exclude it. This overrides the brief's "Freeze during Google core
   updates" and the owner's earlier module notes.
5. **Retention.** All data is compressed. Search Console, GA4, Bing history
   and computed features are kept forever. Full crawled page text is kept
   for 90 days, then only a text hash and diffs when a page changed.
6. **Forecasting.** Start with a seasonal naive baseline. Use another method
   only if it beats the baseline on forward-in-time tests.
7. **Update analysis timing.** A preliminary run 14 days after an update
   ends, and a final run once the full after-window has settled. Only the
   final run trains models.
8. **GPL version.** GPL-3.0-or-later (see ADR-0019).
9. **Library check.** Verify the libraries now (see ADR-0021).
10. **Hook fixes.** The owner approved a second one-time change to the hook
    files (newline as a command separator, nested substitutions, more
    heredoc forms, quoted command words). The gate version becomes 0.3.0.

## Alternatives considered

* Keeping the approval gate and freezes the brief decided. Rejected by the
  owner for the whole autotuner and for placement.
* Deleting data after 90 days. Rejected: the models need history across
  several updates.
* Keeping history only in a later phase. Rejected: the models can't learn
  from data that was never recorded.

## Consequences

* Meta-algorithms M1.4 (update window flagging), M1.6 (large-change notice),
  M4.7 (automatic promotion) and M5.9 (conflict handler) change in
  Appendix A. Nothing waits for the owner any more.
* **Risk.** With no approval gate and no freezes, a bad weight can reach
  production before the owner sees it. The guardrails carry the whole
  burden, so their tests (part 15) are release blockers.
* The brief's autotuner section is superseded in two places (see the ADR
  index).
