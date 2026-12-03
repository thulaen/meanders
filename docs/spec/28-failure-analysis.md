# Failure analysis and error reporting

Status: Approved by the owner on 2026-12-03 (ADR-0044, ADR-0074, ADR-0087, ADR-0088, ADR-0093, ADR-0094, ADR-0096)
Part: 28 of the Meanders specification
Related: [part 3](03-architecture.md), [part 5](05-data-and-integrations.md),
[part 10](10-xenforo-add-on.md), [part 13](13-security-and-privacy.md),
[part 14](14-reliability-and-operations.md), [part 22](22-operations-and-reliability.md),
[part 23](23-aegis-and-quality-loop.md),
[part 26](26-idempotency-locking-and-state-machines.md),
[part 27](27-configuration-registry.md), [part 30](30-observability-contract.md),
[part 31](31-runbooks.md), [part 34](34-operating-profile-and-resource-budget.md),
[ADR-0029](../adr/0029-owner-approval-of-the-specification.md),
[ADR-0044](../adr/0044-reliability-engineering-upgrade.md),
[ADR-0055](../adr/0055-adaptive-degradation-ladder.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md),
[ADR-0088](../adr/0088-modular-monolith-topology-outbox-and-repo-layout.md)

## Purpose

Every external integration and internal dependency can fail slowly, fail
partially, or return corrupted data. This part owns the unified end-to-end
error reporting contract, the failure matrix for all twenty integrations, the
concrete timeout and Resilience4j circuit-breaker settings per integration
class, and the pathological edge cases that the system must survive without
duplicate outputs, silent corruption, or uncontrolled memory growth. Retry
classes live in part 22 (item 3), idempotency keys live in part 26, and memory
limits live in part 34.

## Unified error reporting pipeline

Every error across the modular monolith follows one deterministic, end-to-end
pipeline from origin to operator and agent visibility:

1. **Adapter capture -> typed `DomainError` (`org.meanders.kernel`):** Every
   adapter translates transport, timeout, auth, rate-limit, crypto, policy, and
   schema exceptions into a sealed `DomainError` subtype carrying a stable
   `event_code` (part 30) and `FailureClass` (part 22 item 3). Raw client or
   SQL exceptions never cross module boundaries.
2. **Single-layer retry rule (no retry multiplication):** Only `TRANSIENT` and
   `RESOURCE_EXHAUSTION` failure classes retry automatically. For Temporal
   activities, Temporal's retry policy is the sole retry layer and Resilience4j
   retries are disabled (part 22 item 3); for non-Temporal synchronous calls,
   Resilience4j retries apply within `retry.max_attempts`. Exhausted jobs move
   to `DEAD` (dead-letter list) and non-retryable classes move immediately to
   `FAILED`.
3. **Incident grouping (`observability`, ADR-0088):** Permanent failures,
   exhausted dead letters, and open circuit breakers emit a failure event to
   `observability`, which groups occurrences by stable `IncidentKey(errorCode,
   component, faultLocation, causeClass)` (no IDs or timestamps, part 22 item 5)
   and attaches the versioned part 31 runbook link.
4. **Structured log, audit & alert (`observability` / `operations`):** One
   redacted single-line JSON log entry (`trace_id`, `span_id`, `correlation_id`,
   `site_id`, `event_code`, `error_type`) is emitted to stdout; policy denials
   and mutating failures append to `audit_log` (part 30); symptom alerts fire
   via Prometheus or in-process via `operations` when Prometheus is stopped.
5. **External surface (HTTP, MCP, Dashboard, Aegis):**
   * HTTP REST and dashboard endpoints return RFC 9457 `ProblemDetail`
     (`application/problem+json`) with `type`, `title`, `status`, `event_code`,
     `correlation_id`, and `incident_id` — never raw stack traces or secrets.
   * MCP tools return a structured typed error payload with the same
     `event_code`, `retryable` flag, and remediation link (including
     `DomainError.PolicyDenied` / `TAINTED_SESSION_MUTATION_BLOCKED` when a
     tainted session attempts a live mutation, ADR-0094, Gap 182 / #86).
   * The dashboard "Copy diagnostics" action uses `observability`'s allowlist
     `Redactor` (part 22 item 6) to produce a redacted agent-safe JSON/text
     bundle.
   * `@Externalized` incident events flow over Kafka to `aegis` defect intake
     (buffering on Kafka while `aegis` is stopped during heavy/weekend windows,
     part 34).

## Rules

* **Typed errors only.** Every integration maps transport, timeout, auth,
  rate-limit, signature, and schema errors to a sealed `DomainError` subtype in
  `org.meanders.kernel` (part 25). Raw client exceptions never escape an
  integration adapter.
* **Circuit breaker and timeout.** Every outgoing HTTP or RPC call uses the
  bounded connect/read timeout and Resilience4j circuit breaker registered
  below (indexed in part 27).
* **Fail closed on policy and security.** If OPA, Ed25519 key verification, or
  SOPS/age credential decryption is unavailable, mutating actions or startup
  fail closed; read-only diagnostics may continue where permitted.
* **No silent partial state.** A failed write or interrupted batch leaves
  either the previous committed state or a valid checkpoint (part 26).
* **Incident deduplication.** Repeated failures of the same integration and
  error class increment one grouped incident in `observability` (part 22 item 5,
  ADR-0088).

## Timeout and circuit-breaker defaults

All outgoing adapters enforce explicit timeout and circuit-breaker settings
owned by this part and indexed in [part 27](27-configuration-registry.md):

| Setting | Default | Scope | Meaning |
|---|---|---|---|
| `integration.http.connect_timeout_ms` | 3000 | All outbound HTTP/REST adapters | TCP/TLS connect timeout |
| `integration.http.read_timeout_ms` | 15000 | External APIs (XenForo, add-on, GSC, GA4, Bing, PageSpeed, status feed, Wikidata) | Standard response read timeout |
| `integration.model.read_timeout_ms` | 30000 | Local model containers (`llm-embed`, `llm-rerank`, `onnx`) | Inference call timeout (bounded by part 34 restart retry window) |
| `integration.opa.timeout_ms` | 1000 | Local `opa` container | Policy decision call timeout (fail closed on timeout) |
| `integration.crawl.page_timeout_ms` | 20000 | `crawl` headless browser job | Single-page render deadline |
| `integration.cb.sliding_window_size` | 20 | Resilience4j circuit breaker (all adapters) | Count-based rolling call window |
| `integration.cb.failure_rate_pct` | 50 | Resilience4j circuit breaker (all adapters) | Failure percentage that opens the breaker |
| `integration.cb.wait_open_seconds` | 60 | Resilience4j circuit breaker (all adapters) | Cooldown before transitioning to `HALF_OPEN` |
| `integration.cb.half_open_calls` | 3 | Resilience4j circuit breaker (all adapters) | Probe calls required to close the breaker |

## Integration failure matrix

| Integration | Failure modes | Detection | Effect | Recovery | Error contract | Test |
|---|---|---|---|---|---|---|
| XenForo API (`{FORUM_ROOT}`) | HTTP 429 rate limit, 5xx, timeout, malformed JSON, 401/403 expired key, Cloudflare/WAF challenge (`BLOCKED_BY_WAF`, Gap 186 / #90), silent zero-row pull (Gap 222 / #126) | HTTP status, socket timeout, WAF challenge header check, JSON schema validation, 7-day row-ratio check | Sync pauses at last committed watermark; read views serve cached data; zero bypass of anti-bot challenges | Transient/rate-limit backoff with staggered ISP-reconnect jitter (Gap 179 / #83); 401/403 or `BLOCKED_BY_WAF` opens P1 incident until sanctioned WAF rule/mTLS or key rotation (part 31) | `IntegrationError.RateLimited`, `Transient`, `AuthFailed`, `BlockedByWaf`, `SchemaMismatch` | WireMock 429, 503, timeout, 401, WAF challenge, and truncated JSON (Test case 1) |
| Add-on channel (part 10) | Ed25519 signature mismatch (canonical raw `php://input` byte framing, Gap 187 / #91), replayed nonce, 5xx, timeout, unreachable host | Ed25519 public-key verify over exact raw bytes, nonce/timestamp check, HTTP status, timeout | Suggestion batch not marked applied; feedback poll deferred | Resend with fresh nonce and timestamp (part 26); add-on deduplicates by suggestion id; Ed25519 mismatch halts channel and opens P1 incident | `BridgeError.SignatureInvalid`, `ReplayRejected`, `Transient` | WireMock replay 409, Ed25519 signature mismatch 403, timeout resend (Test case 2) |
| Google Search Console | OAuth token expired/revoked, quota exhausted (429), 5xx, empty/delayed day | OAuth refresh failure, HTTP 429/5xx, row-count check | Pull deferred for affected date; ledger uses last committed snapshot | Auto-refresh OAuth token; revoked token opens P1 incident; 429 waits for daily quota reset | `GoogleError.QuotaExceeded`, `AuthRevoked`, `Transient` | WireMock expired token refresh, revoked token, 429 quota (Test case 3) |
| Google Analytics 4 (GA4) | OAuth token expired/revoked, token-bucket quota exhausted (429), sampled/thresholded report, 5xx, timeout | OAuth check, GA4 quota headers, sampling metadata flag, HTTP status | Affected date marked provisional or deferred; Search Console and forum pipelines unaffected | Auto-refresh token; quota backoff until hourly/daily bucket refill; sampled responses flagged in lineage (part 5) | `GoogleError.QuotaExceeded`, `AuthRevoked`, `SampledData`, `Transient` | WireMock GA4 429 token quota, sampled flag, and 401 revoked token (Test case 4) |
| Bing Webmaster | API key invalid, 429 throttle, 5xx, timeout | HTTP status and timeout | Bing metrics stale; GSC and forum pipelines unaffected | Backoff on 429/5xx; invalid key opens incident and disables Bing poll until fixed | `IntegrationError.RateLimited`, `AuthFailed`, `Transient` | WireMock 429 and 401 on Bing adapter (Test case 5) |
| PageSpeed / CrUX | Quota exceeded, 5xx, timeout, missing field data for low-traffic URL | HTTP status, timeout, null CrUX metric check | PageSpeed/CrUX fields remain null or prior snapshot; ranking uses fallback | Backoff on 429/5xx; missing CrUX recorded as `NoFieldData` (non-error) | `GoogleError.QuotaExceeded`, `Transient`, `NoFieldData` | WireMock 429, timeout, and empty CrUX payload (Test case 6) |
| Search status feed | Feed unreachable, XML/Atom parse error, stale feed | HTTP status, XML parser check, last-modified age | Status banner shows "feed unavailable"; no false incident storms | Retry on next poll interval; parse error logged and counted once per ETag | `FeedError.Unreachable`, `ParseFailed` | WireMock 503 and malformed XML (Test case 7) |
| Wikidata lookups | HTTP 429 throttle, 5xx, timeout, malformed entity JSON | HTTP status, timeout, schema check | Entity enrichment falls back to cached local subset (part 6); core sync unaffected | Exponential backoff; stale cache served with TTL warning until next heavy window | `IntegrationError.RateLimited`, `Transient`, `SchemaMismatch` | WireMock 429, timeout, and malformed Wikidata JSON (Test case 8) |
| Own-forum crawl (`crawl` container) | Headless browser crash/OOM, page render timeout, redirect loop, SSRF block, HTTP 429 | Container exit code, `integration.crawl.page_timeout_ms`, redirect/SSRF guard | Unrendered page skipped and requeued; forum sync continues | Requeue within retry budget; SSRF/redirect loop marked permanent `CrawlError.SsrfBlocked` or `CrawlError.RedirectLoop` without retry | `CrawlError.Timeout`, `BrowserCrashed`, `RedirectLoop`, `SsrfBlocked` | Simulated browser kill, timeout, redirect loop, and private-IP SSRF (Test case 9) |
| PostgreSQL | Connection pool exhausted, restart/failover, deadlock, disk full, slow query | HikariCP timeout, SQLState (`40P01`, `53100`, `08*`), readiness probe | Readiness probe turns red; writes fail fast; worker pauses claims | Single transaction retry on deadlock (part 26); pool reconnects after restart; disk full triggers runbook (part 31) | `StorageError.Unavailable`, `DeadlockExhausted`, `DiskFull` | Testcontainers restart, deadlock injection, pool exhaustion (Test case 10) |
| OpenSearch | Cluster red/yellow, bulk partial failure, timeout, OOM restart | Cluster health probe, bulk item error array, socket timeout | Search degrades to PostgreSQL fallback or read-only banner; indexing retries | Failed bulk items requeued by id; alias stays on previous healthy index (part 32); container restarts under cgroup limit (part 34) | `SearchError.ClusterUnhealthy`, `BulkPartialFailure`, `Timeout` | Testcontainers bulk partial failure and container stop (Test case 11) |
| Kafka | Broker unavailable, consumer lag spike, poison message, serialization error | Broker health probe, lag metric, deserialization exception | `@Externalized` events stay queued in Modulith `outbox`; Aegis intake buffers | Outbox resubmission job redelivers when broker returns (part 25); poison message routed to dead letter (part 22 item 3) | `MessagingError.BrokerUnavailable`, `PoisonMessage` | Testcontainers broker stop/start and poison payload (Test case 12) |
| Temporal | Server unavailable, activity timeout, non-deterministic replay error | Temporal health probe, workflow task failure metric | New workflows fail to start; in-flight workflows pause until server returns | Workflows resume from event history on reconnect; non-determinism halts worker deployment and fails Tier 2 replay test | `WorkflowError.Unavailable`, `NonDeterministicReplay` | Testcontainers Temporal restart and replay mismatch test (Test case 13) |
| Model containers (`llm-embed`, `llm-rerank`, `onnx`) | Container OOM/SIGKILL, slow inference timeout, corrupted model digest | HTTP timeout, container exit code, SHA-256 digest check | Online lookups wait within `integration.model.read_timeout_ms`, then return typed error; batch jobs requeue | Container restarts automatically; digest mismatch blocks load and opens incident; degradation ladder sheds load (ADR-0055) | `ModelError.Unavailable`, `Timeout`, `DigestMismatch` | Kill container mid-request and tamper model digest (Test case 14) |
| Isolated native workers (Z3 SMT, XGBoost4J) | Subprocess crash/SIGSEGV, Z3 `UNKNOWN`/timeout (`policy.smt.timeout_ms`), native OOM | Subprocess exit code, wall-clock deadline | SMT plan verification fails closed (plan blocked); XGBoost job fails episode cleanly; `app` JVM unaffected | Isolated subprocess restarts; SMT `UNKNOWN`/timeout returns unsat-core/timeout diagnostic; XGBoost requeues within budget | `PolicyError.SmtTimeout`, `SmtUnsat`, `ComputeError.NativeCrash` | Kill isolated native subprocess and trigger Z3 timeout (Test case 15) |
| OPA | Container unreachable, policy bundle load failure, evaluation timeout | Readiness probe, `integration.opa.timeout_ms`, bundle status | Fail closed: all policy-gated MCP writes and state transitions denied | Container restarts; last valid bundle retained until new bundle verifies; incident opened | `PolicyError.Unavailable`, `BundleInvalid`, `Denied` | Stop OPA container and attempt MCP write (Test case 16) |
| Aegis service & GitHub Issues mirror | Aegis stopped (expected in heavy/weekend window), Aegis crash/API timeout, GitHub API 403/5xx mirror error | Readiness probe (suppressed during heavy/weekend window), Kafka lag, HTTP status | Defects buffer on Kafka and `operations` evaluates alerts in process (part 30); local lessons cache serves for `aegis.lessons_cache.ttl_minutes` | Aegis replays Kafka on restart; GitHub mirror retries on backoff without blocking local defect storage | `AegisError.Unavailable`, `MirrorFailed` | Stop Aegis, queue 20 defects, verify replay and lessons-cache fallback (Test case 17) |
| Observability (`otel-collector`, `prometheus`, `grafana`, `loki`, `tempo`, ADR-0093) | Collector unreachable, Loki/Tempo disk cap, Prometheus/Grafana stopped in heavy window | Health probe, OTLP export error counter, dependency-aware alert inhibition (Gap 221 / #125) | Application logs continue to stdout non-blocking; `loki` and `tempo` stay active 24/7 while `operations` evaluates alerts and serves Micrometer snapshots in heavy/weekend windows (part 30) | Collector reconnects automatically; Prometheus/Grafana restart on window leave | `ObservabilityError.ExportDropped` | Stop `otel-collector` and verify zero request-thread blocking and 24/7 Loki/Tempo readiness (Test case 18) |
| Optional SMTP email notices | SMTP server unreachable, auth failure, TLS error | SMTP connect/auth exception | Dashboard incidents and audit trail unaffected; email notice marked failed | Retry within transient budget; permanent auth failure disables SMTP notice channel and opens warning incident | `NotificationError.DeliveryFailed`, `AuthFailed` | WireMock/GreenMail SMTP timeout and 535 auth failure (Test case 19) |
| SOPS / age encrypted settings & Backup host (`{BACKUP_HOST}`) | Missing/corrupted age key or SOPS file at startup; `{BACKUP_HOST}` SSH unreachable, target disk full, checksum failure | Startup decrypt verify; pgBackRest exit code, verify step failure, staleness alert | Startup fails closed on decrypt error with zero secret text logged; backup run transitions to `FAILED` (part 26) without affecting production | Operator restores key from offline backup; backup retries on next schedule; persistent failure or checksum mismatch opens P1 incident (part 31) | `SecurityError.SecretDecryptFailed`, `BackupError.TargetUnreachable`, `VerificationFailed`, `TargetFull` | Corrupt SOPS fixture at startup; simulate unreachable `{BACKUP_HOST}` and bad checksum (Test case 20) |

## Pathological edge cases

| Edge case | Trigger | Expected behavior | Verification |
|---|---|---|---|
| Empty forum | Zero threads, zero posts, zero Search Console rows | Sync completes with watermark 0; retrieval returns empty lists; ranking and ledger produce zero suggestions with no divide-by-zero or null errors | Test case 21 |
| Huge thread | Single thread with 10,000+ posts or a single post over 1 MB of BBCode | Streaming/chunked parser enforces configured token and byte caps; BBCode AST parser bounds recursion depth; worker stays within part 34 memory limits | Test case 22 |
| Clock jumps | Host clock jumps forward or backward by 1 hour or 24 hours | Leases and idempotency expiry use database time (part 26); application logic uses injected `Clock` (part 25); scheduler never starts a nested window transition (part 34) | Test case 23 |
| Duplicate content | Identical titles, canonical URLs, or post bodies across multiple threads | Deduplication keys on `(item id, revision)` for storage and content hash for duplicate detection; no unique-constraint crash and no infinite redirect loop | Test case 24 |
| Partial restore | Restore interrupted mid-way or PostgreSQL restored without matching OpenSearch index | Post-restore verification detects watermark/index mismatch, blocks serving stale search results, and triggers full reindex into a fresh alias (part 31, part 32) | Test case 25 |
| Full disk | `{DATA_ROOT}` reaches 95 percent or 100 percent | Pre-full alert fires before 100 percent (part 30); writes fail with `StorageError.DiskFull`; no half-written files or corrupted checkpoints; operator follows disk-full runbook (part 31) | Test case 26 |
| Expired credentials | XenForo API key, Google OAuth refresh token, or Ed25519 key pair rotated/expired mid-run | Adapter returns `AuthFailed`, `AuthRevoked`, or `SignatureInvalid` (permanent retry class, no retry storm), pauses affected pipeline, opens one grouped P1 incident, and resumes cleanly after rotation (part 31) | Test case 27 |

## Test cases

1. Inject HTTP 429, 503, timeout, 401, WAF/Cloudflare challenge
   (`BlockedByWaf`, Gap 186 / #90), and truncated JSON on XenForo WireMock;
   expect typed `IntegrationError`, RFC 9457 `ProblemDetail` at the HTTP edge,
   no duplicate rows, zero anti-bot bypass, and halt on 401/`BlockedByWaf`
   (REQ-28-001, REQ-28-004).
2. Inject Ed25519 signature mismatch (403), replay rejection (409), and timeout
   on add-on WireMock; expect resend with fresh nonce on timeout and halt on
   Ed25519 mismatch (REQ-28-004).
3. Inject expired and revoked Google OAuth tokens and 429 quota on Search
   Console WireMock; expect refresh on expiry and P1 incident on revocation
   (REQ-28-005).
4. Inject GA4 429 token quota, sampled response metadata, and 401 revoked token
   on GA4 WireMock; expect backoff, lineage sampling flag, and isolated halt on
   revocation (REQ-28-005).
5. Inject 429 and 401 on Bing Webmaster WireMock; expect backoff on 429 and
   isolated disable on 401 without affecting Search Console (REQ-28-005).
6. Inject 429, timeout, and empty CrUX payload on PageSpeed WireMock; expect
   `NoFieldData` without incident for missing CrUX (REQ-28-005).
7. Inject 503 and malformed XML on status feed WireMock; expect degraded
   banner and one grouped error per ETag (REQ-28-005).
8. Inject 429, timeout, and malformed JSON on Wikidata WireMock; expect cached
   local-subset fallback and typed `IntegrationError` (REQ-28-005).
9. Kill `crawl` browser mid-render, exceed `integration.crawl.page_timeout_ms`,
   and feed a redirect loop and private-IP URL; expect requeue on crash/timeout
   and permanent `SsrfBlocked`/`RedirectLoop` without retry (REQ-28-005).
10. Restart PostgreSQL container and inject deadlock (`40P01`) in Testcontainers;
    expect readiness recovery and single deadlock retry (REQ-28-006).
11. Return partial bulk failure from OpenSearch and stop the container; expect
    failed items requeued and alias preserved (REQ-28-006).
12. Stop and restart Kafka container while publishing `@Externalized` events,
    and send one poison payload; expect outbox redelivery and dead-letter
    routing (REQ-28-006).
13. Restart Temporal container mid-workflow and run a non-deterministic replay
    fixture; expect clean resume on restart and failure on replay mismatch
    (REQ-28-006).
14. Send `SIGKILL` to `llm-embed` mid-request and tamper a model SHA-256
    digest; expect typed `ModelError` and blocked load on digest mismatch
    (REQ-28-007).
15. Kill the isolated native XGBoost worker subprocess and exceed
    `policy.smt.timeout_ms` on Z3; expect `app` JVM unaffected, fail-closed
    `PolicyError.SmtTimeout`, and typed `ComputeError.NativeCrash` (REQ-28-007).
16. Stop OPA container and invoke a mutating MCP tool; expect fail-closed
    `PolicyError.Unavailable` within `integration.opa.timeout_ms` (REQ-28-001,
    REQ-28-007).
17. Stop `aegis`, emit 20 defect events, and query lessons cache; expect Kafka
    buffering, cache serving within TTL, and exact once replay on restart
    (REQ-28-008).
18. Stop `otel-collector` during active HTTP traffic and verify 24/7 `loki` and
    `tempo` readiness during heavy windows (ADR-0093); expect zero blocked
    request threads and continuous stdout JSON logging (REQ-28-008).
19. Inject SMTP timeout and 535 auth failure on test SMTP server; expect
    dashboard incidents unaffected and warning incident on permanent auth
    failure (REQ-28-008).
20. Start `app` with a corrupted SOPS/age fixture, and separately simulate
    unreachable `{BACKUP_HOST}` and corrupted backup checksum; expect fail-closed
    startup with zero leaked secrets and `BackupError` / `FAILED` backup state
    (REQ-28-008).
21. Run full sync, indexing, ranking, and ledger against an empty forum
    fixture; expect zero errors and zero suggestions (REQ-28-003).
22. Ingest a 10,000-post thread and a 1 MB nested BBCode post; expect bounded
    memory and clean chunked processing (REQ-28-003).
23. Shift injected `Clock` forward and backward by 24 hours during active
    leases and window checks; expect database time to govern leases and no
    nested transition (REQ-28-003).
24. Ingest two threads with identical titles and bodies; expect both stored by
    item id and flagged by duplicate check without error (REQ-28-003).
25. Restore PostgreSQL to a newer watermark than OpenSearch; expect
    post-restore check to block search and schedule reindex (REQ-28-003).
26. Simulate `ENOSPC` (`53100`) on write; expect `StorageError.DiskFull` and
    no corrupted checkpoint (REQ-28-003).
27. Expire credentials mid-batch; expect immediate halt with zero retry storm
    and clean resume after credential rotation (REQ-28-003).
28. Trigger a permanent adapter failure inside a Temporal activity and via a
    REST request; verify Resilience4j retries stay off on the Temporal call,
    one `IncidentKey` groups repeated occurrences in `observability`, the HTTP
    response is RFC 9457 `ProblemDetail` with zero stack trace, and the
    allowlist `Redactor` bundle contains zero seeded secrets (REQ-28-009,
    REQ-28-010).

## Edge cases

* Two integrations fail simultaneously (for example XenForo and OpenSearch):
  each opens its own grouped incident by `IncidentKey` in `observability`;
  neither masks the other.
* A circuit breaker opens while a Temporal activity is running: the activity
  records a transient failure and backs off solely under Temporal's retry
  policy (Resilience4j retries disabled) without holding a PostgreSQL lock.
* A fallback path itself fails (for example OpenSearch is down and PostgreSQL
  is saturated): the request fails fast with a typed `DomainError` and RFC 9457
  `ProblemDetail` and does not queue unboundedly in memory.
* A `Redactor` diagnostic bundle is generated when an unexpected runtime
  exception carries a raw token in its message: the allowlist redactor omits
  the raw exception message and emits only safe fields (`event_code`,
  `error_type`, `correlation_id`, versions, settings digest).

## Module contract

Each integration module (`xenforo`, `google`, `bridge`, `storage`, `retrieval`,
`knowledge`, `jobs`, `modelhub`, `policy`, `security`, `operations`) implements
its adapter error mapping to `org.meanders.kernel.DomainError`, binds the
timeout and circuit-breaker settings of this part, and supplies the WireMock or
Testcontainers failure tests listed above. The `observability` module owns
`IncidentKey` grouping and the allowlist `Redactor` (ADR-0088).

## Open questions

None. All retry classes, idempotency keys, and memory limits cite parts 22, 26,
and 34, and timeout and circuit-breaker settings are registered in part 27.
