# Observability contract

Status: Approved by the owner on 2026-12-03 (ADR-0034, ADR-0074, ADR-0088)
Part: 30 of the Meanders specification
Related: [part 4](04-infrastructure.md), [part 13](13-security-and-privacy.md),
[part 14](14-reliability-and-operations.md),
[part 22](22-operations-and-reliability.md),
[part 23](23-aegis-and-quality-loop.md),
[part 25](25-module-topology-and-drift-control.md),
[part 27](27-configuration-registry.md), [part 28](28-failure-analysis.md),
[part 31](31-runbooks.md),
[part 34](34-operating-profile-and-resource-budget.md),
[ADR-0019](../adr/0019-license-and-site-privacy.md),
[ADR-0034](../adr/0034-dell-cap-observability-and-backup-host-role.md),
[ADR-0055](../adr/0055-adaptive-degradation-ladder.md),
[ADR-0074](../adr/0074-single-source-of-truth-for-specification.md)

## Purpose

This part owns the concrete observability contract: structured log fields and
MDC keys, metric names and units, trace span names, health and readiness probes
for every service, Java Flight Recorder (JFR) ring buffer rules, the audit log
schema, and alert thresholds. Storage retention settings live in part 4 and
part 14, and container memory limits live in part 34.

## Structured log fields and MDC keys

All application and worker logs emit single-line JSON to stdout, collected by
`otel-collector` and stored in OpenSearch under `logs.retention_days` (part 14).
Secrets, OAuth tokens, Ed25519 private keys, raw credentials, and unredacted
personal data are scrubbed before emission (part 13, ADR-0019).

| Field | MDC key | Required | Type | Meaning |
|---|---|---|---|---|
| `timestamp` | — | Yes | ISO-8601 UTC | Event time from injected `Clock` (part 25) |
| `level` | — | Yes | enum | `ERROR`, `WARN`, `INFO`, `DEBUG` |
| `service` | — | Yes | string | `app`, `worker`, or `aegis` |
| `module` | `module` | Yes | string | Module name from part 25 (for example `xenforo`, `ranking`) |
| `event_code` | `event_code` | Yes | string | Stable dot-separated code (for example `xenforo.sync.rate_limited`) |
| `site_id` | `site_id` | Yes | string | Site identifier (part 2) |
| `trace_id` | `trace_id` | Yes | hex(32) | OpenTelemetry trace id |
| `span_id` | `span_id` | Yes | hex(16) | OpenTelemetry span id |
| `correlation_id` | `correlation_id` | When present | UUID | Request or workflow correlation id (`org.meanders.kernel`) |
| `run_id` | `run_id` | When in job/run | UUID | Ledger, ranking, or sync run id |
| `job_id` | `job_id` | When in lease job | UUID | Lease job id (part 26) |
| `error_type` | — | On error | string | Sealed `DomainError` subtype name (part 28) |
| `message` | — | Yes | string | Concise, redacted human-readable summary |

## Metric names and units

Metrics are emitted via Micrometer and scraped by Prometheus under
`metrics.retention_days` and `metrics.retention_size_gb` (part 4). High-cardinality
tags (`page_id`, `thread_id`, `url`, `token`, raw error text) are forbidden.

| Metric name | Type | Unit | Allowed tags | Meaning |
|---|---|---|---|---|
| `meanders.http.server.duration` | Timer | seconds | `route`, `method`, `status_class` | HTTP API and dashboard latency |
| `meanders.integration.call.duration` | Timer | seconds | `integration`, `operation`, `outcome` | Outgoing call latency per integration (part 28) |
| `meanders.integration.errors.total` | Counter | events | `integration`, `error_type` | Integration failures by sealed error subtype |
| `meanders.lease.jobs.active` | Gauge | jobs | `job_type`, `state` | Current count of lease jobs by state (part 26) |
| `meanders.lease.jobs.duration` | Timer | seconds | `job_type`, `outcome` | Lease job execution time |
| `meanders.lease.expired.total` | Counter | events | `job_type` | Leases expired before completion |
| `meanders.outbox.incomplete` | Gauge | events | `module` | Unpublished or incomplete Modulith outbox rows (part 25) |
| `meanders.outbox.dead_letter.total` | Counter | events | `module` | Events moved to dead letter |
| `meanders.degradation.level` | Gauge | level (0–4) | — | Current ADR-0055 degradation ladder step |
| `meanders.cgroup.memory.non_reclaimable_bytes` | Gauge | bytes | `service` | Non-reclaimable memory per service (part 34) |
| `meanders.cgroup.psi.some_avg10` | Gauge | percent | `resource` | Kernel PSI pressure (`memory`, `io`, `cpu`) |
| `meanders.backup.last_success_timestamp` | Gauge | epoch_seconds | — | Unix timestamp of last verified backup |
| `meanders.weekend.stage.duration` | Timer | seconds | `stage`, `outcome` | Duration of each weekend stage S1–S6 (part 29) |
| `meanders.window.state` | Gauge | state code | `target` | Window transition state of part 26 (`IDLE`=0, `DRAINING`=1, `ENTERING`=2, `ACTIVE`=3, `LEAVING`=4, `FAILED`=5) |
| `meanders.window.state.age` | Gauge | seconds | `target` | Time in the current non-`IDLE` state |
| `meanders.weekend.stage.unfinished` | Gauge | stages | — | Weekend stages not finished (part 29) |
| `meanders.storage.free_ratio` | Gauge | ratio | `volume` | Free space of `{DATA_ROOT}` as a fraction |

## Trace span names

OpenTelemetry traces use `traces.sampling_rate_pct` (part 14), and samples errors and slow requests at
100 percent. Span names follow `<module>.<operation>`:

| Span name | Kind | Key attributes |
|---|---|---|
| `web.http.<route>` | SERVER | `http.method`, `http.status_code`, `site_id` |
| `mcp.tool.<tool_name>` | SERVER | `mcp.tool`, `idempotency.hit`, `policy.decision` |
| `xenforo.sync.page` | CLIENT | `sync.mode`, `items.count`, `http.status_code` |
| `google.gsc.pull` | CLIENT | `date.window`, `rows.count`, `http.status_code` |
| `bridge.suggestions.push` | CLIENT | `batch.size`, `nonce.fresh`, `http.status_code` |
| `retrieval.opensearch.query` | CLIENT | `index.alias`, `hits.count` |
| `modelhub.infer.<model>` | CLIENT | `model.name`, `batch.size`, `tokens.count` |
| `policy.opa.evaluate` | CLIENT | `policy.rule`, `policy.decision` |
| `jobs.lease.execute` | INTERNAL | `job_type`, `attempt`, `fencing_token` |
| `temporal.activity.<name>` | INTERNAL | `workflow.type`, `attempt` |

## Health and readiness probes per service

Every container defines a liveness probe (is the process alive) and a readiness
probe (can it serve traffic).

| Service | Liveness probe | Readiness probe | Interval / Timeout / Retries |
|---|---|---|---|
| `app` | `GET /actuator/health/liveness` (HTTP 200) | `GET /actuator/health/readiness` (DB, OPA, migrations green) | 10s / 3s / 3 |
| `worker` | `GET /actuator/health/liveness` (HTTP 200) | `GET /actuator/health/readiness` (DB, lease loop active) | 10s / 3s / 3 |
| `aegis` | `GET /actuator/health/liveness` (HTTP 200) | `GET /actuator/health/readiness` (DB, Kafka consumer active) | 15s / 3s / 3 |
| `postgres` | `pg_isready -U meanders` | `SELECT 1` via `psql` | 10s / 3s / 3 |
| `opensearch` | `GET /_cluster/health?local=true` (HTTP 200) | `GET /_cluster/health?wait_for_status=yellow&timeout=2s` | 15s / 5s / 3 |
| `kafka` | Broker TCP port check | `kafka-broker-api-versions` metadata check | 15s / 5s / 3 |
| `temporal` | gRPC health check on frontend | `temporal operator cluster health` | 15s / 5s / 3 |
| `llm-embed` | `GET /health` (HTTP 200) | `GET /health` with model loaded and digest verified | 15s / 5s / 3 |
| `llm-rerank` | `GET /health` (HTTP 200) | `GET /health` with model loaded and digest verified | 15s / 5s / 3 |
| `onnx` | `GET /health` (HTTP 200) | `GET /health` with runtime initialized | 15s / 5s / 3 |
| `opa` | `GET /health` (HTTP 200) | `GET /health?bundle=true` (active bundle loaded) | 10s / 3s / 3 |
| `grafana` | `GET /api/health` (HTTP 200) | `GET /api/health` (HTTP 200) | 15s / 5s / 3 |
| `prometheus` | `GET /-/healthy` (HTTP 200) | `GET /-/ready` (HTTP 200) | 15s / 5s / 3 |
| `otel-collector` | `GET :13133/` (HTTP 200) | `GET :13133/` (HTTP 200) | 15s / 5s / 3 |

## JFR ring buffer rules

* Every Java service (`app`, `worker`, `aegis`) starts with a continuous
  in-memory/disk Java Flight Recorder (JFR) ring buffer under `/srv/data`
  configured for under 1 percent CPU overhead (part 14).
* Ring buffer limits: maximum age `30 minutes`, maximum disk size `100 MB` per
  JVM service, rotating automatically so disk use is strictly bounded.
* On-demand dump: an operator or incident handler may trigger a JFR dump via
  the `operations` module; the dump is written to `/srv/data` and linked to the
  incident record without containing secrets or raw payloads.

## Audit log schema

The `observability` module owns the append-only `audit_log` table in
PostgreSQL. Every mutating MCP tool call, dashboard write, configuration
change, state-machine illegal transition, OPA denial, dead-letter replay, and
window transition writes one row in the same transaction (or immediately on
denial).

| Column | Type | Nullable | Meaning |
|---|---|---|---|
| `audit_id` | `UUID` | No | Primary key |
| `occurred_at` | `TIMESTAMPTZ` | No | UTC timestamp from injected `Clock` |
| `site_id` | `TEXT` | No | Site identifier |
| `actor_type` | `TEXT` | No | `OWNER`, `AGENT`, `SYSTEM` |
| `actor_id` | `TEXT` | No | Authenticated subject or agent identifier |
| `action` | `TEXT` | No | Stable action name (for example `settings.update`, `mcp.ledger.approve_plan`) |
| `target_type` | `TEXT` | No | Entity or resource type |
| `target_id` | `TEXT` | No | Target identifier |
| `outcome` | `TEXT` | No | `ALLOWED`, `DENIED`, `FAILED` |
| `reason` | `TEXT` | Yes | Operator-supplied reason or typed error code |
| `correlation_id` | `UUID` | No | Trace/request correlation id |
| `details_json` | `JSONB` | No | Redacted before/after summary (never secrets or PII) |

Rows in `audit_log` are append-only: PostgreSQL role permissions grant `INSERT`
and `SELECT` only (`UPDATE` and `DELETE` are revoked for application roles).

## Alert thresholds

Alerts fire on symptoms and capacity boundaries, never on single transient
retries. Each alert links to its runbook in part 31.

| Alert name | Condition | Duration | Severity |
|---|---|---|---|
| `MemoryPressureWarning` | `meanders.degradation.level >= 1` (thresholds in `reliability.degradation.thresholds_pct`, part 14) | 5m | Warning |
| `MemoryPressureCritical` | `meanders.degradation.level >= 3` | 2m | Critical (P1) |
| `DiskSpaceWarning` | `meanders.storage.free_ratio` below `storage.free_warn_pct` (part 4) | 5m | Warning |
| `DiskSpaceStop` | `meanders.storage.free_ratio` below `storage.free_stop_pct` (part 4) | 1m | Critical (P1) |
| `DiskSpaceCritical` | `meanders.storage.free_ratio` below `storage.free_hard_pct` (part 4) | 1m | Critical (P0) |
| `ServiceReadinessDown` | Readiness probe fails for any always-on service | 2m | Critical (P1) |
| `DeadLetterNonZero` | `increase(meanders.outbox.dead_letter.total[15m]) > 0` | 1m | Warning |
| `BackupStale` | `time() - meanders.backup.last_success_timestamp > 129600` (36 hours) | 15m | Critical (P1) |
| `AuthFailureBurst` | `increase(meanders.integration.errors.total{error_type=~"Auth.*"}[5m]) > 0` | 1m | Critical (P1) |
| `WindowTransitionStuck` | `meanders.window.state` is `DRAINING`, `ENTERING` or `LEAVING` and `meanders.window.state.age` exceeds 900 seconds, or the state is `FAILED` | 1m | Critical (P1) |
| `WeekendStageOverdue` | `meanders.weekend.stage.unfinished` above 0 past `weekend.window_end` (part 23) | 1m | Warning |

### Alerting while Prometheus is stopped

Part 34 stops `prometheus`, `grafana` and `aegis` in the heavy window and in
the weekend state, so Prometheus rules cannot fire then. During those states
the `operations` module in `app` (which never stops) evaluates the same alert
conditions in process from the Micrometer registry, and raises the same alert
name, severity and runbook link as an incident on the dashboard and in
`audit_log`. `otel-collector` keeps running and receives logs and traces. The
weekend report is written by `operations` to `{DATA_ROOT}` when the run ends or
at `weekend.window_end`, shown on the dashboard, and imported into Aegis when
Aegis starts again. Readiness alerts of the three stopped services stay
suppressed (see edge cases).

## Test cases

1. Emit a log entry inside a request with MDC populated; expect valid JSON
   containing `timestamp`, `level`, `service`, `module`, `event_code`,
   `site_id`, `trace_id`, and `span_id`, with any secret token redacted
   (REQ-30-001).
2. Attempt to register a Micrometer metric with a forbidden high-cardinality
   tag (`thread_id` or `url`); expect the meter filter / Tier 2 test to reject
   it (REQ-30-002).
3. Execute an MCP tool call through `app` to `opa` and `postgres`; expect
   linked OpenTelemetry spans `mcp.tool.<name>` and `policy.opa.evaluate`
   sharing one `trace_id` (REQ-30-003).
4. Stop `opa` and query `GET /actuator/health/readiness` on `app`; expect HTTP
   503 while `GET /actuator/health/liveness` remains HTTP 200 (REQ-30-004).
5. Trigger a JFR on-demand dump on `app`; expect a `.jfr` file under
   `/srv/data` within the 100 MB ring buffer cap (REQ-30-005).
6. Attempt `UPDATE` or `DELETE` on `audit_log` using the application database
   role; expect PostgreSQL permission denial (REQ-30-006).
7. Simulate `{DATA_ROOT}` free space below `storage.free_hard_pct` and
   `BackupStale` over 36 hours; expect `DiskSpaceCritical` (P0) and
   `BackupStale` (P1) alerts to fire (REQ-30-007).
8. Stop `prometheus`, enter the weekend state and leave a window transition in
   `DRAINING` for over 900 seconds; expect `operations` to raise
   `WindowTransitionStuck` as an incident with the runbook link, and the
   weekend report to appear on the dashboard (REQ-30-008).

## Edge cases

* `grafana`, `prometheus`, and `aegis` are intentionally stopped during the
  heavy window (part 34): readiness alerts for those three services are
  suppressed while the window state is `ACTIVE` or during a weekend stage.
* `otel-collector` is temporarily unreachable: application logs still write to
  stdout without blocking request threads; metrics stay in-process until the
  next scrape.
* High log volume during an outage: log sampling throttles repeated identical
  `event_code` entries after 100 per minute while keeping the counter metric
  exact.

## Module contract

Owned by the `observability` module (`org.meanders.observability`), which
depends only on `kernel` and `security` (part 25, ADR-0088). It provides the
audit trail API (`org.meanders.observability.api`), `IncidentKey` incident
grouping (part 22 item 5, part 28), allowlist `Redactor` diagnostic bundle
builder (part 22 item 6), MDC propagation, log redaction filter, Micrometer tag
guard, and JFR dump service.

## Open questions

None. Retention settings cite parts 4 and 14, memory limits cite part 34, and
the weekend window cites part 23.
