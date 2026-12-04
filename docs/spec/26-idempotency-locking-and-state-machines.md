# Idempotency, locking and state machines

Status: Approved by the owner on 2026-12-03 (ADR-0074, ADR-0075, ADR-0081, ADR-0088, ADR-0096)
Part: 26 of the Meanders specification
Related: [part 3](03-architecture.md), [part 22](22-operations-and-reliability.md),
[part 25](25-module-topology-and-drift-control.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0075](../adr/0075-single-compose-project-and-queue-scope-rules.md),
[ADR-0077](../adr/0077-evolution-and-compatibility-policy.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md)

## Purpose

Every operation that can run twice, run late or stop half way has one key, one
database constraint that enforces it, a defined answer to a duplicate and a
defined way to resume after a crash. This part owns that matrix, the locking
forms, the queue scope rules, the sealed state machines and the pagination
rule. The derivation key and fencing are owned by part 22 (items 1 and 2), and
this part cites them and does not restate them.

## Rules

* **Key and constraint.** A repeatable operation names its key. A unique
  constraint, a compare-and-set or a workflow id enforces it in the database or
  in Temporal, never only in Java memory.
* **Duplicate means same result.** A duplicate returns the first result or a
  typed `Duplicate` outcome. It never creates a second output, a second side
  effect or an error for a retry.
* **Commit before complete.** An attempt is marked complete only after its
  output commits (part 22 item 2).
* **Crash resume.** After a crash the operation either restarts from a stored
  checkpoint or restarts from its beginning, and the table says which.
* **Closed states.** Each lifecycle is a sealed interface of record states with
  an exhaustive `switch` (ADR-0069). An illegal transition returns a typed
  error and writes an audit entry. It never throws an unchecked exception.

## Path matrix

| Path | Key | Enforced by | Duplicate | Crash resume |
|---|---|---|---|---|
| XenForo incremental sync | XenForo item id and revision | unique `(item id, revision)` | skipped, counted | from the stored watermark |
| XenForo backfill | XenForo item id and revision | unique `(item id, revision)`, page checkpoint | skipped | from the page checkpoint |
| XenForo catch-up | XenForo item id and revision | same unique key | skipped | restart, safe by the key |
| Search Console, Bing, PageSpeed, CrUX pull | source, page, date, device | unique on those four | upsert, same values | from the last stored date |
| GA4 Data API pull | site, page, date, event name | unique on those four | upsert, same values | from the last stored date |
| Own-forum headless crawl (`crawl`) | site, canonical URL, fetch hash | unique `(site, url, fetch_hash)` | skipped, timestamp updated | from crawl queue watermark |
| Search status feed poll | feed entry id | unique entry id | skipped | restart |
| Claude Sheet ledger import | sheet row id and content hash | unique `(sheet_row_id)` | skipped or reconciled | from last imported row id |
| Suggestion batch to the add-on | suggestion id (part 10) | add-on unique suggestion id | add-on keeps the first copy and returns its result | resend with a fresh nonce and timestamp (a reused nonce is a replay and is rejected) |
| Feedback poll and acknowledge | decision id | unique decision id, ack by id | skipped, ack repeated | re-poll, unacked items return |
| MCP write tool | client idempotency key and tool name | unique `(key, tool)` record | first result returned | key record shows the outcome |
| Dashboard REST write | `Idempotency-Key` header | same key record | first result returned | same |
| Modulith listener | `DerivationKey` digest | unique digest on the output | ignored | each JVM role's resubmission job (`outbox.event_publication_app` / `outbox.event_publication_worker`) redelivers its own incomplete rows via `FOR UPDATE SKIP LOCKED` (part 25, Gap 239) |
| Kafka consumer | `event_id` (or `DerivationKey` digest, never `(event_id, schemaVersion)`) | unique processed-event record on `event_id` | ignored (even if replayed after upcasting) | offset commit after output commit |
| OpenSearch generation-stamped bulk write | `(index_generation, doc_id, source_revision)` | generation check + doc version | stale generation rejected; same revision no-op | re-queue failed bulk item ids |
| Apache AGE bitemporal edge upsert/close | `(site_id, src_id, edge_type, dst_id, valid_from)` | idempotent Cypher `MERGE` + `valid_to` close check | skipped if already closed/merged | replay from source revision |
| Privacy deletion tombstone replay | `(site_id, entity_type, entity_id)` | unique tombstone record | idempotent delete across PG, OpenSearch, AGE | re-apply pending tombstones on startup/restore |
| Lease job | job id | unique job id, lease fencing token | one lease holder | lease expiry requeues |
| Temporal workflow | key-derived workflow id (+ `episode_id` on new retry episodes) | `ALLOW_DUPLICATE_FAILED_ONLY` + PostgreSQL `DerivationKey` uniqueness (part 22, Gap 250) | running duplicate rejected; failed/terminated retryable | Temporal replay |
| Output promotion | key and revision | compare-and-set on `revision` | `STALE` or `SUPERSEDED` | retry with a fresh revision |
| Backup run | backup label | one running backup lock | second start refused | pgBackRest resume or restart |
| Weekend test-stage checkpoint | `(weekend_run_id, stage, unit_id)` | unique checkpoint row | skipped on resume | resume from last completed unit after agent yield |
| Aegis Kafka replay after restart | `event_id` | unique Aegis processed-event record | ignored | Kafka offset commit after DB commit |
| Model download | model id, version, digest | unique digest in the model registry | skipped | resumable download, digest check |
| Window transition | transition id | one transition row in state | second request joins the first | state row says the next step |

The mutating REST and MCP key record keeps its outcome for
`idempotency.record_retention_days` (default 30). A reuse of a key with a
different body returns a typed `KeyConflict` error and changes nothing.

## Queue scope rules

ADR-0075 decides the three mechanisms. This part adds the keys and the tests.

| Mechanism | Used for | Never used for | Key |
|---|---|---|---|
| Event registry with the Kafka relay | domain events (part 25) | handing work to the worker | event id |
| Lease table | claimable units of worker work | events, multi-step flows | job id and fencing token |
| Temporal | multi-step flows that survive restarts | single claimable units | key-derived workflow id |

An activity may enqueue a lease job. A lease job never starts a workflow
directly, and an event listener never writes to the lease table of another
module.

## Locking forms

* **Claim.** `SELECT ... FOR UPDATE SKIP LOCKED` on the lease table claims at
  most `lease.claim_batch` rows (default 1), in priority order, and sets an
  expiry of `lease.duration_seconds` (default 60) and a fencing token.
* **Heartbeat.** The holder extends its lease every `lease.heartbeat_seconds`
  (default 20). A write that carries a stale token is rejected.
* **Optimistic.** A row that people or agents edit has a `version` column and
  uses compare-and-set (`@Version`). A lost update returns `VersionConflict`
  and the caller reloads.
* **Pessimistic.** Used only for the claim above and for the single-row state
  rows of backup and window transitions. No transaction holds a lock across a
  network call.
* **Order.** A transaction locks rows in ascending key order, so two
  transactions cannot deadlock on the same set.
* **Temporal `ContinueAsNew`, encrypted `PayloadCodec`, and high-churn table
  hygiene (Gaps 150, 157–158 / #54, #61–#62):**
  * Long-running backfill, CoreNLP enrichment, and re-embedding workflows MUST
    call Temporal `ContinueAsNew` every `temporal.continue_as_new_batch` items
    (default 500) so workflow history never approaches Temporal's 50,000-event
    / 50 MB ceiling.
  * Every Temporal client/worker wraps activity inputs, outputs, and failure
    details in an encrypted and redacted `PayloadCodec` so post snippets or
    deleted user text never persist in plaintext inside Temporal's PostgreSQL
    `executions` / `history_node` tables.
  * High-churn `jobs` lease tables, `outbox` publication tables, and Temporal's
    `executions`, `history_node`, `transfer_tasks`, `timer_tasks`, and
    `executions_visibility` tables configure `fillfactor = 80` and aggressive
    fixed-tuple per-table autovacuum settings (Gap 150, Gap 250 / ADR-0097) so
    20-second lease heartbeats, Temporal transitions, and outbox completions
    never cause dead-tuple table bloat.
  * Every pooled PostgreSQL connection checkout/return resets `ROLE` and
    `search_path` cleanly (including Apache AGE `ag_catalog`, Gap 153 / #57)
    even after uncaught exceptions.
* **Deadlock.** A deadlock error retries the whole transaction once. This is a
  database retry, not a Resilience4j retry, and it does not count against the
  retry budget. A second failure is a transient failure of part 22 item 3.

## State machines

Part 22 item 3 owns the retry classes, and parts 9, 10 and 21 own their domain
states. This part owns the rule that each lifecycle below is sealed, has a
transition table in code and a test that tries every illegal pair.

| Lifecycle | States | Owner |
|---|---|---|
| Lease job | `QUEUED`, `LEASED`, `PAUSING`, `PAUSED`, `SUCCEEDED`, `FAILED`, `BLOCKED`, `DEAD` | `jobs` (this part, ADR-0044) |
| Event publication | `PUBLISHED`, `PROCESSING`, `COMPLETED`, `FAILED` | Spring Modulith `outbox` schema (read-only sealed view, part 25) |
| Suggestion | `PROPOSED`, `PUSHED`, `ACCEPTED`, `REJECTED`, `EXPIRED`, `STALE`, `APPLIED`, `REVERTED` | `bridge` (this part; parts 9 and 10 own actions) |
| Window transition | `IDLE`, `DRAINING`, `ENTERING`, `ACTIVE`, `SWITCHING_HEAVY`, `LEAVING`, `FAILED` | `jobs` (this part; part 34 owns steps, Gap 252) |
| Backup run | `IDLE`, `RUNNING`, `VERIFYING`, `DONE`, `FAILED` | `operations` (this part) |
| Ledger article | `PLANNED`, `WRITTEN`, `PUBLISHED`, `NOT_FOUND`, `NOT_INDEXED`, `EXPIRED_PLAN` | `ledger` (part 9) |
| Ledger page state | `ACTIVE`, `HOLDING`, `GRADUATED`, `RETIRED` | `ledger` (part 9) |
| Ledger reservation | `ACTIVE`, `RENEWED`, `RELEASED`, `EXPIRED`, `CONSUMED` | `ledger` (part 9, part 11) |
| MCP dangerous approval | `PENDING`, `APPROVED`, `REJECTED`, `EXPIRED`, `STALE`, `SUPERSEDED`, `FAILED`, `EXECUTED` | `mcp` (part 11, Gap 248) |
| Model registry entry | `STAGED`, `SHADOW`, `ACTIVE`, `RETIRED` | `modelhub` (part 32, ADR-0088) |
| Search Status update | `PRE_ANNOUNCED`, `ROLLING_OUT`, `COMPLETE`, `UNCONFIRMED` | `searchmodel` (part 21) |

Lease job transitions:

| From | To | When |
|---|---|---|
| `QUEUED` | `LEASED` | a worker claims it |
| `LEASED` | `PAUSING` | operator or degradation ladder requests a safe pause (ADR-0044) |
| `PAUSING` | `PAUSED` | worker reaches a safe stopping boundary and commits checkpoint |
| `PAUSING` | `QUEUED` | lease expired or checkpoint timeout before boundary with retry budget left |
| `PAUSING` | `DEAD` | lease expired or retryable failure while pausing with retry budget spent |
| `PAUSING` | `FAILED` | non-retryable failure while pausing (an incident opens) |
| `PAUSING` | `SUCCEEDED` | output committed before worker observed the pause request |
| `PAUSED` | `QUEUED` | operator resumes or 10-minute hysteresis window completes |
| `LEASED` | `SUCCEEDED` | output committed |
| `LEASED` | `QUEUED` | lease expired, or a transient failure with budget left. Each expiry counts as an attempt |
| `LEASED` | `FAILED` | a non-retryable failure class (an incident opens) |
| `LEASED` | `DEAD` | a retryable failure or a lease expiry, and the retry budget is spent (part 22 item 3) |
| `LEASED` | `BLOCKED` | a named prerequisite is missing |
| `BLOCKED` | `QUEUED` | the prerequisite is met |
| `BLOCKED` | `FAILED` | the escalation deadline passes (an incident opens) |

`SUCCEEDED`, `FAILED` and `DEAD` are terminal for their episode. `FAILED` and
`DEAD` both appear in the dead-letter list. A new episode creates a new job that
links to the old one, and the old record is never changed (part 22 item 3).

Suggestion transitions: `PROPOSED` to `PUSHED` (batch accepted by the add-on),
to `STALE` (post changed before push), or to `EXPIRED` (expiry passes first).
`PUSHED` to `ACCEPTED`, `REJECTED`, `STALE` (add-on refuses due to changed post
SHA-256 or quote/code/signature/duplicate guard, part 10), or `EXPIRED`.
`ACCEPTED` to `APPLIED` (reversible edit written), to `STALE` (post revision or
hash changed before apply), or to `EXPIRED`. `APPLIED` to `REVERTED` (Revert
action). Because feedback is polled on an interval (part 10), the add-on returns
an ordered transition log per suggestion so batched multi-step actions (for
example `PUSHED -> ACCEPTED -> APPLIED -> REVERTED` between two polls) replay
sequentially through the sealed state machine without rejecting valid steps.
`REJECTED`, `EXPIRED`, `STALE` and `REVERTED` are terminal. A stale or expired
suggestion is replaced by a new suggestion with a new id, never revived.

Window transition transitions: `IDLE` to `DRAINING` (a request), `DRAINING` to
`ENTERING` (steps 1 to 3 of the enter sequence of part 34 are done), `ENTERING`
to `ACTIVE` (steps 4 and 5 are done), `ACTIVE` to `SWITCHING_HEAVY` to `ACTIVE`
(direct `Heavy-JVM <-> Heavy-Native-AI` worker swap without rebooting
`aegis`/`prometheus`/`grafana`, Gap 252 / ADR-0097), `ACTIVE` to `LEAVING` (a
leave request or the end of the window), `LEAVING` to `IDLE` (the leave
sequence of part 34 is done). `DRAINING`, `ENTERING`, `SWITCHING_HEAVY`, or
`LEAVING` to `FAILED` when a step fails past its retry budget (an incident
opens, and the scheduler stays in the last safe state). Recovery from `FAILED`
goes through `FAILED` to `LEAVING` (which reconciles container states, restarts
`worker` in day mode, and brings back `aegis`, `prometheus`, and `grafana`) and
then `LEAVING` to `IDLE`, preventing split-brain between the transition row and
running containers. One row holds the state, a transition id and the target
(`heavy_jvm`, `heavy_native`, `weekday_heavy_test`, `weekend_state`, or
`weekend_stage`). After a daemon restart the transition resumes at the first
incomplete step.

Backup run transitions: `IDLE` to `RUNNING`, `RUNNING` to `VERIFYING` to `DONE`,
`RUNNING` or `VERIFYING` to `FAILED`, `DONE` or `FAILED` to `IDLE`.

Domain lifecycles owned by other modules (all sealed with exhaustive `switch`
and illegal-transition tests):
* **Ledger article (`ledger`):** `PLANNED -> WRITTEN | EXPIRED_PLAN`,
  `WRITTEN -> PUBLISHED | NOT_FOUND`, `PUBLISHED -> NOT_INDEXED | PUBLISHED`,
  `NOT_INDEXED -> PUBLISHED`; `EXPIRED_PLAN` and `NOT_FOUND` are terminal.
* **Ledger page state (`ledger`):** `ACTIVE -> HOLDING | RETIRED`,
  `HOLDING -> GRADUATED | ACTIVE | RETIRED`, `GRADUATED -> ACTIVE | RETIRED`,
  `RETIRED -> ACTIVE` (both `GRADUATED -> ACTIVE` and `RETIRED -> ACTIVE`
  require explicit owner action per part 9; no automated transition exits
  `RETIRED`).
* **Ledger reservation (`ledger`):** `ACTIVE -> RENEWED | CONSUMED | RELEASED |
  EXPIRED`, `RENEWED -> RENEWED | CONSUMED | RELEASED | EXPIRED`; `CONSUMED`,
  `RELEASED`, and `EXPIRED` are terminal.
* **MCP dangerous approval (`mcp`, Gap 248 / ADR-0097):** `PENDING -> APPROVED |
  REJECTED | EXPIRED | STALE | SUPERSEDED`, `APPROVED -> EXECUTED | EXPIRED |
  STALE | FAILED`; `REJECTED`, `EXPIRED`, `STALE`, `SUPERSEDED`, `FAILED`, and
  `EXECUTED` are terminal (bound to exact request hash).
* **Model registry (`modelhub`):** `STAGED -> SHADOW | RETIRED`,
  `SHADOW -> ACTIVE | RETIRED`, `ACTIVE -> RETIRED`; `RETIRED` is terminal
  (rollback re-activates a previous immutable version via a new promotion record
  or pointer swap audited in `audit_log`).
* **Search Status update (`searchmodel`):** `PRE_ANNOUNCED -> ROLLING_OUT |
  COMPLETE | UNCONFIRMED` (a cancelled pre-announcement lands in `UNCONFIRMED`,
  part 21), `ROLLING_OUT -> COMPLETE`, `UNCONFIRMED -> PRE_ANNOUNCED |
  ROLLING_OUT | COMPLETE`; `COMPLETE` is terminal.

## Window transitions and drain

A transition into the heavy window or a weekend stage follows the step order of
part 34 (stop admitting, wait for extra containers, drain the worker, stop
services, start the worker). During `DRAINING` no new lease is granted, and a
running job finishes or reaches its checkpoint within
`lifecycle.shutdown_timeout_seconds` (part 25). A job that cannot checkpoint in
time is requeued, and its fencing token is revoked, so a late write is
rejected. The transition row makes a repeated request join the running one.

## Pagination

* Lists use keyset pagination on a stable ordered key, never offset. A page
  returns the next key.
* Part 3 requires a bounded page size, and this part sets it:
  `pagination.default_size` is 100 and `pagination.max_size` is 1000. A larger
  request is capped and the response says so.
* A walk over a changing table tolerates inserts and deletes. It never returns
  an item twice within one walk and may skip an item added behind the key.

## Test cases

1. Run the same incremental sync page twice, expect one row per `(item, revision)`.
2. Send the same MCP write key twice, expect one effect and the first result.
3. Send the same key with a different body, expect `KeyConflict` and no change.
4. Deliver the same Kafka event twice, expect one output.
5. Two workers claim one job, expect one lease holder.
6. Kill a worker mid-job, expect requeue after lease expiry and one committed output.
7. A late write with a revoked fencing token, expect rejection.
8. Two edits of one row with the same `version`, expect one `VersionConflict`.
9. Two transactions lock the same rows, expect no deadlock (ascending order).
10. Try every illegal pair of each lifecycle, expect a typed error and an audit entry.
11. Request a window transition twice, expect one transition.
12. Request a transition with a job that cannot checkpoint, expect requeue and a revoked token.
13. Walk a list while rows are inserted and deleted, expect no duplicates.
14. Ask for a page above the maximum, expect a capped page and a notice.
15. Resend a suggestion batch with a fresh nonce, expect one stored suggestion per id.
16. Block a job past its escalation deadline, expect `FAILED` and an incident.
17. Walk every transition of all 10 mutable lifecycles (lease job including
    `PAUSING/PAUSED`, suggestion including ordered multi-step poll replay,
    window transition including `FAILED -> LEAVING -> IDLE`, backup run, ledger
    article, page state, reservation, MCP dangerous approval, model registry,
    and Search Status update), expect each legal pair to pass and each illegal
    pair to fail.
18. Replay a `v1` Kafka event already processed as `event_id` after upcasting
    to `v2`, expect the consumer to ignore it with zero duplicate output.

## Edge cases

* The clock moves back: leases use database time, not worker time.
* A heartbeat arrives after expiry: it is rejected and the worker stops.
* A key record is purged and the key is reused: the operation runs again, and
  the output constraint still prevents a second output.
* The database fails over mid-transaction: the transaction rolls back and the
  caller retries by key.
* The same key arrives at the app and the worker together: the unique record
  lets one win.
* Two Temporal workflows and a lease job touch one output: promotion by
  compare-and-set decides, the loser gets `STALE`.
* A poison job fails on every attempt, or kills its worker each time: it reaches
  `DEAD` and shows in the dead-letter list, because each lease expiry counts as
  an attempt.

## Module contract

The `jobs` module owns the lease table, the lease job lifecycle and the
idempotency key record, and exposes them through its `api`. The settings it
adds are `idempotency.record_retention_days` (30), `lease.claim_batch` (1),
`lease.duration_seconds` (60), `lease.heartbeat_seconds` (20),
`pagination.default_size` (100), `pagination.max_size` (1000), and
`temporal.continue_as_new_batch` (500). Part 27 lists their ranges. All values
are initial estimates to measure in the walking skeleton.

## Open questions

None.
