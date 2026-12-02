# Idempotency, locking and state machines

Status: Draft for owner review (ADR-0074, ADR-0075)
Part: 26 of the Meanders specification
Related: [part 3](03-architecture.md), [part 22](22-operations-and-reliability.md),
[part 25](25-module-topology-and-drift-control.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0075](../adr/0075-single-compose-project-and-queue-scope-rules.md),
[ADR-0077](../adr/0077-evolution-and-compatibility-policy.md)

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
| Search status feed poll | feed entry id | unique entry id | skipped | restart |
| Suggestion batch to the add-on | suggestion id (part 10) | add-on unique suggestion id | add-on keeps the first copy and returns its result | resend with a fresh nonce and timestamp (a reused nonce is a replay and is rejected) |
| Feedback poll and acknowledge | decision id | unique decision id, ack by id | skipped, ack repeated | re-poll, unacked items return |
| MCP write tool | client idempotency key and tool name | unique `(key, tool)` record | first result returned | key record shows the outcome |
| Dashboard REST write | `Idempotency-Key` header | same key record | first result returned | same |
| Modulith listener | `DerivationKey` digest | unique digest on the output | ignored | the app's resubmission job redelivers incomplete publications (part 25) |
| Kafka consumer | event id and `schemaVersion` | unique processed-event record | ignored | offset commit after output commit |
| Lease job | job id | unique job id, lease fencing token | one lease holder | lease expiry requeues |
| Temporal workflow | key-derived workflow id | `REJECT_DUPLICATE` (part 22) | start rejected | Temporal replay |
| Output promotion | key and revision | compare-and-set on `revision` | `STALE` or `SUPERSEDED` | retry with a fresh revision |
| Backup run | backup label | one running backup lock | second start refused | pgBackRest resume or restart |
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
* **Deadlock.** A deadlock error retries the whole transaction once. This is a
  database retry, not a Resilience4j retry, and it does not count against the
  retry budget. A second failure is a transient failure of part 22 item 3.

## State machines

Part 22 item 3 owns the retry classes, and parts 9, 10 and 21 own their domain
states. This part owns the rule that each lifecycle below is sealed, has a
transition table in code and a test that tries every illegal pair.

| Lifecycle | States | Owner |
|---|---|---|
| Lease job | `QUEUED`, `LEASED`, `SUCCEEDED`, `FAILED`, `BLOCKED`, `DEAD` | this part |
| Event publication | `PUBLISHED`, `PROCESSING`, `COMPLETED`, `FAILED` | the Spring Modulith registry owns the table. This part only maps it to a read-only sealed view, with no illegal-transition rule of its own |
| Suggestion | `PROPOSED`, `PUSHED`, `ACCEPTED`, `REJECTED`, `EXPIRED`, `STALE`, `APPLIED`, `REVERTED` | this part (parts 9 and 10 own the actions that cause them) |
| Window transition | `IDLE`, `DRAINING`, `ENTERING`, `ACTIVE`, `LEAVING`, `FAILED` | this part (part 34 owns the steps) |
| Backup run | `IDLE`, `RUNNING`, `VERIFYING`, `DONE`, `FAILED` | this part |

Lease job transitions:

| From | To | When |
|---|---|---|
| `QUEUED` | `LEASED` | a worker claims it |
| `LEASED` | `SUCCEEDED` | output committed |
| `LEASED` | `QUEUED` | lease expired, or a transient failure with budget left. Each expiry counts as an attempt |
| `LEASED` | `DEAD` | a lease expired and the retry budget is spent |
| `LEASED` | `FAILED` | a non-retryable failure class (an incident opens) |
| `LEASED` | `DEAD` | a retryable failure and the retry budget is spent (part 22 item 3) |
| `LEASED` | `BLOCKED` | a named prerequisite is missing |
| `BLOCKED` | `QUEUED` | the prerequisite is met |
| `BLOCKED` | `FAILED` | the escalation deadline passes (an incident opens) |

`SUCCEEDED`, `FAILED` and `DEAD` are terminal for their episode. `FAILED` and
`DEAD` both appear in the dead-letter list. A new episode creates a new job that
links to the old one, and the old record is never changed (part 22 item 3).

Suggestion transitions: `PROPOSED` to `PUSHED` (batch accepted by the add-on)
or to `EXPIRED` (the expiry passes first). `PUSHED` to `ACCEPTED`, `REJECTED`
or `EXPIRED` (the decision or the batch expiry). `ACCEPTED` to `APPLIED` (the
reversible edit is written), to `STALE` (the add-on refuses it because the post
revision or text hash changed, part 10) or to `EXPIRED` (the batch expires
before the apply). `APPLIED` to `REVERTED` (the Revert action). `REJECTED`,
`EXPIRED`, `STALE` and `REVERTED` are terminal. A stale or expired suggestion
is replaced by a new suggestion with a new id, never revived.

Window transition transitions: `IDLE` to `DRAINING` (a request), `DRAINING` to
`ENTERING` (steps 1 to 3 of the enter sequence of part 34 are done), `ENTERING`
to `ACTIVE` (steps 4 and 5 are done), `ACTIVE` to `LEAVING` (a leave request or
the end of the window), `LEAVING` to `IDLE` (the leave sequence of part 34 is
done). `DRAINING`, `ENTERING` or `LEAVING` to `FAILED` when a step fails past its
retry budget (an incident opens, and the scheduler stays in the last safe
state). `FAILED` to `IDLE` by an owner action. One row holds the state, a
transition id and the target (heavy window, weekend state or weekend stage).
After a daemon restart the transition resumes at the first incomplete step.

Backup run transitions: `IDLE` to `RUNNING`, `RUNNING` to `VERIFYING` to `DONE`,
`RUNNING` or `VERIFYING` to `FAILED`, `DONE` or `FAILED` to `IDLE`.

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
17. Walk every transition of the suggestion, window transition and backup run
    tables, expect each legal pair to pass and each illegal pair to fail.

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
`pagination.default_size` (100) and `pagination.max_size` (1000). Part 27
(planned) lists their ranges. All values are initial estimates to measure in
the walking skeleton.

## Open questions

None.
