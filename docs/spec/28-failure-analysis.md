# Failure analysis

Status: Approved by the owner on 2026-12-03 (ADR-0044, ADR-0074)
Part: 28 of the Meanders specification
Related: [part 5](05-data-and-integrations.md), [part 10](10-xenforo-add-on.md),
[part 14](14-reliability-and-operations.md),
[part 22](22-operations-and-reliability.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 27](27-configuration-registry.md),
part 30 (planned), part 31 (planned),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0044](../adr/0044-reliability-engineering-upgrade.md),
[ADR-0055](../adr/0055-adaptive-degradation-ladder.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md)

## Purpose

Every external integration and internal dependency can fail slowly, fail
partially, or return corrupted data. This part owns the failure matrix for all
thirteen integrations and the pathological edge cases that the system must
survive without duplicate outputs, silent corruption, or uncontrolled memory
growth. Retry classes live in part 22 (item 3), idempotency keys live in
part 26, and memory limits live in part 34.

## Rules

* **Typed errors only.** Every integration maps transport, timeout, auth,
  rate-limit, and schema errors to a sealed `DomainError` subtype in
  `org.meanders.kernel` (part 25). Raw client exceptions never escape an
  integration adapter.
* **Circuit breaker and timeout.** Every outgoing HTTP or RPC call uses a
  bounded timeout and a Resilience4j circuit breaker (part 3, part 14).
* **Fail closed on policy and security.** If OPA or credential verification is
  unavailable, mutating actions are denied; read-only diagnostics may continue
  where permitted.
* **No silent partial state.** A failed write or interrupted batch leaves
  either the previous committed state or a valid checkpoint (part 26).
* **Incident deduplication.** Repeated failures of the same integration and
  error class increment one grouped incident (part 14, part 22 item 5).

## Integration failure matrix

| Integration | Failure modes | Detection | Effect | Recovery | Error contract | Test |
|---|---|---|---|---|---|---|
| XenForo API (`{FORUM_ROOT}`) | HTTP 429 rate limit, 5xx, timeout, malformed JSON, 401/403 expired key | HTTP status, socket timeout, JSON schema validation | Sync pauses at last committed watermark; read views serve cached data | Transient/rate-limit backoff (part 22 item 3); 401/403 opens P1 incident and halts until key rotation (part 31) | `IntegrationError.RateLimited`, `Transient`, `AuthFailed`, `SchemaMismatch` | WireMock 429, 503, timeout, 401, and truncated JSON (Test case 1) |
| Add-on channel (part 10) | HMAC signature mismatch, replayed nonce, 5xx, timeout, unreachable host | Nonce/HMAC check, HTTP status, timeout | Suggestion batch not marked applied; feedback poll deferred | Resend with fresh nonce and timestamp (part 26); add-on deduplicates by suggestion id; HMAC mismatch halts channel and opens incident | `BridgeError.SignatureInvalid`, `ReplayRejected`, `Transient` | WireMock replay 409, HMAC mismatch 403, timeout resend (Test case 2) |
| Google Search Console | OAuth token expired/revoked, quota exhausted (429), 5xx, empty/delayed day | OAuth refresh failure, HTTP 429/5xx, row-count check | Pull deferred for affected date; ledger uses last committed snapshot | Auto-refresh OAuth token; revoked token opens P1 incident; 429 waits for daily quota reset | `GoogleError.QuotaExceeded`, `AuthRevoked`, `Transient` | WireMock expired token refresh, revoked token, 429 quota (Test case 3) |
| Bing Webmaster | API key invalid, 429 throttle, 5xx, timeout | HTTP status and timeout | Bing metrics stale; GSC and forum pipelines unaffected | Backoff on 429/5xx; invalid key opens incident and disables Bing poll until fixed | `IntegrationError.RateLimited`, `AuthFailed`, `Transient` | WireMock 429 and 401 on Bing adapter (Test case 4) |
| PageSpeed / CrUX | Quota exceeded, 5xx, timeout, missing field data for low-traffic URL | HTTP status, timeout, null CrUX metric check | PageSpeed/CrUX fields remain null or prior snapshot; ranking uses fallback | Backoff on 429/5xx; missing CrUX recorded as `NoFieldData` (non-error) | `GoogleError.QuotaExceeded`, `Transient`, `NoFieldData` | WireMock 429, timeout, and empty CrUX payload (Test case 5) |
| Search status feed | Feed unreachable, XML/Atom parse error, stale feed | HTTP status, XML parser check, last-modified age | Status banner shows "feed unavailable"; no false incident storms | Retry on next poll interval; parse error logged and counted once per ETag | `FeedError.Unreachable`, `ParseFailed` | WireMock 503 and malformed XML (Test case 6) |
| PostgreSQL | Connection pool exhausted, restart/failover, deadlock, disk full, slow query | HikariCP timeout, SQLState (`40P01`, `53100`, `08*`), readiness probe | Readiness probe turns red; writes fail fast; worker pauses claims | Single transaction retry on deadlock (part 26); pool reconnects after restart; disk full triggers runbook (part 31) | `StorageError.Unavailable`, `DeadlockExhausted`, `DiskFull` | Testcontainers restart, deadlock injection, pool exhaustion (Test case 7) |
| OpenSearch | Cluster red/yellow, bulk partial failure, timeout, OOM restart | Cluster health probe, bulk item error array, socket timeout | Search degrades to PostgreSQL fallback or read-only banner; indexing retries | Failed bulk items requeued by id; alias stays on previous healthy index (part 32); container restarts under cgroup limit (part 34) | `SearchError.ClusterUnhealthy`, `BulkPartialFailure`, `Timeout` | Testcontainers bulk partial failure and container stop (Test case 8) |
| Kafka | Broker unavailable, consumer lag spike, poison message, serialization error | Broker health probe, lag metric, deserialization exception | `@Externalized` events stay queued in Modulith outbox; Aegis intake buffers | Outbox resubmission job redelivers when broker returns (part 25); poison message routed to dead letter (part 22 item 3) | `MessagingError.BrokerUnavailable`, `PoisonMessage` | Testcontainers broker stop/start and poison payload (Test case 9) |
| Temporal | Server unavailable, activity timeout, non-deterministic replay error | Temporal health probe, workflow task failure metric | New workflows fail to start; in-flight workflows pause until server returns | Workflows resume from event history on reconnect; non-determinism halts worker deployment and fails Tier 2 replay test | `WorkflowError.Unavailable`, `NonDeterministicReplay` | Testcontainers Temporal restart and replay mismatch test (Test case 10) |
| Model containers (`llm-embed`, `llm-rerank`, `onnx`) | Container OOM/SIGKILL, slow inference timeout, corrupted model digest | HTTP timeout, container exit code, SHA-256 digest check | Online lookups wait within the worker-restart retry window of part 34, then return typed error; batch jobs requeue | Container restarts automatically; digest mismatch blocks load and opens incident; degradation ladder sheds load (ADR-0055) | `ModelError.Unavailable`, `Timeout`, `DigestMismatch` | Kill container mid-request and tamper model digest (Test case 11) |
| OPA | Container unreachable, policy bundle load failure, evaluation timeout | Readiness probe, HTTP timeout, bundle status | Fail closed: all policy-gated MCP writes and state transitions denied | Container restarts; last valid bundle retained until new bundle verifies; incident opened | `PolicyError.Unavailable`, `BundleInvalid`, `Denied` | Stop OPA container and attempt MCP write (Test case 12) |
| Backup host (`{BACKUP_HOST}`) | SSH/network unreachable, target disk full, checksum verification failure | pgBackRest exit code, verify step failure, staleness alert | Backup run transitions to `FAILED` (part 26); production unaffected | Retry on next schedule; persistent failure or checksum mismatch opens P1 incident and triggers runbook (part 31) | `BackupError.TargetUnreachable`, `VerificationFailed`, `TargetFull` | Simulate unreachable target and corrupted archive checksum (Test case 13) |

## Pathological edge cases

| Edge case | Trigger | Expected behavior | Verification |
|---|---|---|---|
| Empty forum | Zero threads, zero posts, zero Search Console rows | Sync completes with watermark 0; retrieval returns empty lists; ranking and ledger produce zero suggestions with no divide-by-zero or null errors | Test case 14 |
| Huge thread | Single thread with 10,000+ posts or a single post over 1 MB of BBCode | Streaming/chunked parser enforces configured token and byte caps; BBCode AST parser bounds recursion depth; worker stays within part 34 memory limits | Test case 15 |
| Clock jumps | Host clock jumps forward or backward by 1 hour or 24 hours | Leases and idempotency expiry use database time (part 26); application logic uses injected `Clock` (part 25); scheduler never starts a nested window transition (part 34) | Test case 16 |
| Duplicate content | Identical titles, canonical URLs, or post bodies across multiple threads | Deduplication keys on `(item id, revision)` for storage and content hash for duplicate detection; no unique-constraint crash and no infinite redirect loop | Test case 17 |
| Partial restore | Restore interrupted mid-way or PostgreSQL restored without matching OpenSearch index | Post-restore verification detects watermark/index mismatch, blocks serving stale search results, and triggers full reindex into a fresh alias (part 31, part 32) | Test case 18 |
| Full disk | `{DATA_ROOT}` reaches 95 percent or 100 percent | Pre-full alert fires before 100 percent (part 30); writes fail with `StorageError.DiskFull`; no half-written files or corrupted checkpoints; operator follows disk-full runbook (part 31) | Test case 19 |
| Expired credentials | XenForo API key, Google OAuth refresh token, or HMAC secret expires mid-run | Adapter returns `AuthFailed` or `AuthRevoked` (permanent retry class, no retry storm), pauses affected pipeline, opens one grouped P1 incident, and resumes cleanly after rotation (part 31) | Test case 20 |

## Test cases

1. Inject HTTP 429, 503, timeout, 401, and truncated JSON on XenForo WireMock;
   expect typed `IntegrationError`, no duplicate rows, and halt on 401
   (REQ-28-001, REQ-28-002).
2. Inject HMAC mismatch (403), replay rejection (409), and timeout on add-on
   WireMock; expect resend with fresh nonce on timeout and halt on HMAC
   mismatch (REQ-28-002).
3. Inject expired and revoked Google OAuth tokens and 429 quota on Search
   Console WireMock; expect refresh on expiry and P1 incident on revocation
   (REQ-28-002).
4. Inject 429 and 401 on Bing Webmaster WireMock; expect backoff on 429 and
   isolated disable on 401 without affecting Search Console (REQ-28-002).
5. Inject 429, timeout, and empty CrUX payload on PageSpeed WireMock; expect
   `NoFieldData` without incident for missing CrUX (REQ-28-002).
6. Inject 503 and malformed XML on status feed WireMock; expect degraded
   banner and one grouped error per ETag (REQ-28-002).
7. Restart PostgreSQL container and inject deadlock (`40P01`) in Testcontainers;
   expect readiness recovery and single deadlock retry (REQ-28-002).
8. Return partial bulk failure from OpenSearch and stop the container; expect
   failed items requeued and alias preserved (REQ-28-002).
9. Stop and restart Kafka container while publishing `@Externalized` events,
   and send one poison payload; expect outbox redelivery and dead-letter
   routing (REQ-28-002).
10. Restart Temporal container mid-workflow and run a non-deterministic replay
    fixture; expect clean resume on restart and failure on replay mismatch
    (REQ-28-002).
11. Send `SIGKILL` to `llm-embed` mid-request and tamper a model SHA-256
    digest; expect typed `ModelError` and blocked load on digest mismatch
    (REQ-28-002).
12. Stop OPA container and invoke a mutating MCP tool; expect fail-closed
    `PolicyError.Unavailable` (REQ-28-001, REQ-28-002).
13. Simulate unreachable `{BACKUP_HOST}` and corrupted backup checksum; expect
    `BackupError` and `FAILED` backup state (REQ-28-002).
14. Run full sync, indexing, ranking, and ledger against an empty forum
    fixture; expect zero errors and zero suggestions (REQ-28-003).
15. Ingest a 10,000-post thread and a 1 MB nested BBCode post; expect bounded
    memory and clean chunked processing (REQ-28-003).
16. Shift injected `Clock` forward and backward by 24 hours during active
    leases and window checks; expect database time to govern leases and no
    nested transition (REQ-28-003).
17. Ingest two threads with identical titles and bodies; expect both stored by
    item id and flagged by duplicate check without error (REQ-28-003).
18. Restore PostgreSQL to a newer watermark than OpenSearch; expect
    post-restore check to block search and schedule reindex (REQ-28-003).
19. Simulate `ENOSPC` (`53100`) on write; expect `StorageError.DiskFull` and
    no corrupted checkpoint (REQ-28-003).
20. Expire credentials mid-batch; expect immediate halt with zero retry storm
    and clean resume after credential rotation (REQ-28-003).

## Edge cases

* Two integrations fail simultaneously (for example XenForo and OpenSearch):
  each opens its own grouped incident by component key; neither masks the
  other.
* A circuit breaker opens while a Temporal activity is running: the activity
  records a transient failure and backs off according to its Temporal retry
  policy without holding a PostgreSQL lock.
* A fallback path itself fails (for example OpenSearch is down and PostgreSQL
  is saturated): the request fails fast with a typed `DomainError` and does
  not queue unboundedly in memory.

## Module contract

Each integration module (`xenforo`, `google`, `bridge`, `storage`, `retrieval`,
`modelhub`, `policy`, `operations`) implements its adapter error mapping to
`org.meanders.kernel.DomainError` and supplies the WireMock or Testcontainers
failure tests listed above.

## Open questions

None. All retry classes, idempotency keys, and memory limits cite parts 22, 26,
and 34.
