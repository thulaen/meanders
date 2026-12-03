# Traceability: part 30, Observability contract

Status: Approved with its part (ADR-0034, ADR-0074, ADR-0088) (format: [README](README.md))
Part: [30](../spec/30-observability-contract.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-30-001 | All Java services emit single-line redacted JSON logs containing the required fields and MDC keys (`timestamp`, `level`, `service`, `module`, `event_code`, `site_id`, `trace_id`, `span_id`, `message`). | Structured log fields and MDC keys | Test case 1. | High log volume during an outage, expect sampling after 100 identical events per minute while keeping counter metrics exact. | none yet |
| REQ-30-002 | Micrometer metrics use the standardized names, units, and bounded tag sets; high-cardinality tags (`page_id`, `thread_id`, `url`, `token`, raw error text) are rejected. | Metric names and units | Test case 2. | `otel-collector` is unreachable, expect request threads never to block. | none yet |
| REQ-30-003 | OpenTelemetry traces use `<module>.<operation>` span names, propagate `trace_id` across services, and sample errors and slow requests at 100 percent alongside `traces.sampling_rate_pct` (part 14). | Trace span names | Test case 3. | Browser and server trace joined via W3C traceparent, expect single trace id end to end. | none yet |
| REQ-30-004 | All 14 services expose distinct liveness and readiness probes with the specified endpoints, intervals, timeouts, and retries. | Health and readiness probes per service | Test case 4. | `grafana`, `prometheus`, and `aegis` stopped during heavy window (part 34), expect readiness alerts suppressed for those three services. | none yet |
| REQ-30-005 | Every Java service runs a bounded JFR ring buffer (30 minutes, 100 MB max on `/srv/data`, under 1 percent CPU overhead) with on-demand dumps linked to incidents. | JFR ring buffer rules | Test case 5. | Multiple dumps triggered in sequence, expect disk usage to stay bounded by rotation. | none yet |
| REQ-30-006 | The `observability` module maintains an append-only `audit_log` table in PostgreSQL with `UPDATE` and `DELETE` revoked for application roles and redacted `details_json`. | Audit log schema | Test case 6. | An OPA denial occurs before DB transaction starts, expect audit row still written immediately. | none yet |
| REQ-30-007 | Symptom-based alerts fire at the defined thresholds and severities (`Warning`, `P1`, `P0`) and link to part 31 runbooks. | Alert thresholds | Test case 7. | Single transient retry occurs, expect no alert fired. | none yet |
| REQ-30-008 | While `prometheus` is stopped (heavy window, weekend state), `operations` evaluates the same alert conditions in process and raises the same incidents, and writes the weekend report for Aegis to import later. | Alerting while Prometheus is stopped | Test case 8. | Aegis stopped when the weekend run ends, expect the report on the dashboard and imported at the next Aegis start. | none yet |
