# Traceability: part 26, Idempotency, locking and state machines

Status: Approved with its part (ADR-0074, ADR-0075, ADR-0081) (format: [README](README.md))
Part: [26](../spec/26-idempotency-locking-and-state-machines.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-26-001 | Every repeatable operation names a key enforced by a database constraint, compare-and-set or workflow id. A duplicate returns the first result or `Duplicate`. | Rules | Test cases 1, 2 and 4. | The key record is purged and the key reused, expect the output constraint to stop a second output. | none yet |
| REQ-26-002 | An attempt is marked complete only after its output commits, and the path matrix states the crash resume of each path. | Path matrix | Test case 6. | The database fails over mid-transaction, expect rollback and a retry by key. | none yet |
| REQ-26-003 | A reused idempotency key with a different body returns `KeyConflict` and changes nothing. Key records last `idempotency.record_retention_days` (30). | Path matrix | Test case 3. | The same key reaches the app and the worker together, expect one winner. | none yet |
| REQ-26-004 | Each of the three queue mechanisms keeps its scope. An activity may enqueue a lease job, and no other crossing is allowed. | Queue scope rules | A lease job that starts a workflow directly, expect the architecture test to fail (derived). | An event listener that writes another module's lease table, expect the build to fail. | none yet |
| REQ-26-005 | A lease is claimed with `FOR UPDATE SKIP LOCKED`, has an expiry and a fencing token, and a stale token is rejected. | Locking forms | Test cases 5 and 7. | A heartbeat after expiry, expect rejection and the worker to stop. | none yet |
| REQ-26-006 | Leases use database time. | Locking forms | Move the worker clock back, expect no early or late expiry (derived). | The clock moves back, expect database time to govern. | none yet |
| REQ-26-007 | Editable rows use a `version` compare-and-set, and a lost update returns `VersionConflict`. | Locking forms | Test case 8. | Two agents edit one row together, expect one conflict. | none yet |
| REQ-26-008 | Transactions lock in ascending key order, hold no lock across a network call, and a deadlock retries once. | Locking forms | Test case 9. | A second deadlock, expect a transient failure of part 22 item 3. | none yet |
| REQ-26-009 | Each lifecycle owned here (lease job, suggestion, window transition, backup run) is a sealed interface with an exhaustive `switch` and a transition table. The publication registry is a read-only view. An illegal transition returns a typed error and an audit entry. | State machines | Test case 10. | A new state added without a table entry, expect compilation to fail (derived). | none yet |
| REQ-26-010 | The lease job lifecycle follows the transition table. `SUCCEEDED`, `FAILED` and `DEAD` are terminal, and a new episode is a new linked job. A blocked job past its escalation deadline becomes `FAILED` with an incident. | State machines | Test cases 5, 6 and 16. | A poison job, expect `DEAD` and a dead-letter entry. A job blocked forever, expect `FAILED` at the deadline. | none yet |
| REQ-26-011 | A window transition drains first: no new lease, running jobs checkpoint within `lifecycle.shutdown_timeout_seconds`, then the worker restarts. A job that cannot checkpoint is requeued and its token revoked. | Window transitions and drain | Test case 12. | A late write from the revoked job, expect rejection. | none yet |
| REQ-26-012 | A repeated transition request joins the running one. | Window transitions and drain | Test case 11. | A transition requested during `DRAINING`, expect it to join. | none yet |
| REQ-26-013 | Lists use keyset pagination with `pagination.default_size` (100) and `pagination.max_size` (1000). | Pagination | Test cases 13 and 14. | A table that changes during a walk, expect no duplicate item. | none yet |
| REQ-26-014 | The settings of this part are owned here. Their ranges are in part 27. | Module contract | A value outside its range, expect startup to fail (derived). | A claim batch above its maximum, expect startup to fail. | none yet |
| REQ-26-015 | A resent suggestion batch uses a fresh nonce and timestamp, and the add-on keeps the first copy by suggestion id. | Path matrix | Test case 15. | A resend with the old nonce, expect a replay rejection and a retry with a new nonce. | none yet |
