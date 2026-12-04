# ADR-0093: Full Grafana LGTM enterprise observability 24/7 inside 13.00 GB and Agent Diagnostic MCP Toolkit

Status: Accepted (amended in part by ADR-0097: OTLP async logs, Loki structured_metadata, rate shedding, and MCP max_bytes/advisory locks)
Date: 2026-12-03
Decided by: Owner (thulaen), who approved the expansion and hardening plan on
2026-12-03 after the design interview. Drafted by an agent.

## Context

Part 30 specified `otel-collector`, `prometheus`, `grafana`, JFR ring buffers,
and OpenSearch log storage, but left distributed OTel traces without a dedicated
query backend, exposed only minimal read telemetry to live Claude/Gemini agents
over MCP (Part 11), lacked SRE multi-window burn-rate SLO alerts and 700-method
per-method telemetry, and stopped all observability backends during the heavy
window. On 2026-12-03 the owner selected full enterprise Grafana LGTM (`Loki` +
`Grafana` + `Tempo` + `Prometheus` + `OpenTelemetry` + `JFR`) running
immediately on the 16 GB Dell inside the existing `13.00 GB` cap, paired with
an agent-first diagnostic MCP toolkit so live agents can inspect root causes
and verify fixes.

## Decision

This ADR amends ADR-0034, ADR-0076, ADR-0078, ADR-0081, ADR-0087, Part 4,
Part 11, Part 14, Part 30, and Part 34:

1. **Dedicated `loki` and `tempo` containers 24/7 inside the exact `13.00 GB`
   proof.**
   * Add **`loki`** (`0.20 GB` limit, single-binary monolithic mode, Go
     `GOMEMLIMIT=160MiB`, TSDB local store on `{DATA_ROOT}`, AGPL-3.0 standalone
     container — compatible with ADR-0019/ADR-0021 as an unmodified standalone
     infrastructure container, same licensing model as Grafana) as the dedicated
     structured-log store (moving application/container logs out of OpenSearch).
   * Add **`tempo`** (`0.20 GB` limit, single-binary monolithic mode, Go
     `GOMEMLIMIT=160MiB`, local block store on `{DATA_ROOT}`, AGPL-3.0 standalone
     container) as the dedicated OpenTelemetry distributed-trace store.
   * Fund the exact `0.40 GB` cleanly with zero net increase in `L`:
     * Trim `postgres` from `1.80 GB` to `1.60 GB` (`1,638 MB` — still `220 MB`
       above Part 34's `1,418 MB` worst-case proof).
     * Trim `opensearch` from `2.00 GB` to `1.80 GB` (retaining `1,024 MB` heap
       and `256 MB` direct memory; offloading log shards to `loki` lowers
       OpenSearch's real memory and I/O demand).
   * Because `loki` (`0.20 GB`) and `tempo` (`0.20 GB`) sit inside the always-on
     `9.05 GB` base, **both `loki` and `tempo` stay running 24/7 — including
     during heavy windows and weekend stages** (`9.05 + 3.70 + 0.25 = 13.00 GB`,
     `11.25 + 1.50 + 0.25 = 13.00 GB`). `grafana`, `prometheus`, and `aegis` are
     still stopped (not paused) during heavy windows when
     `resources.cap_gb < 20.0`, while in-process Micrometer snapshots in `app`
     keep live metrics readable 24/7.
2. **Enterprise correlation, Google SRE SLOs, and 700-method live telemetry.**
   * Wire full LGTM cross-linking: Prometheus Exemplars -> Tempo `trace_id` ->
     Loki structured logs -> PostgreSQL `audit_log`.
   * Define explicit SLOs and multi-window burn-rate alerts (availability,
     `< 2s` p95 online linking, `100%` durable job completion without silent
     drop, data freshness).
   * Emit bounded per-method latency, error, weight, and contribution telemetry
     across all 700 methods (`C1`–`C20`, `L1`–`L30`, `M1`–`M20`) without
     high-cardinality ID tags.
   * Optional continuous-profiler UI (`pyroscope`, AGPL-3.0 standalone container)
     is activated strictly as an optional override inside the single Compose
     project (ADR-0075) only when `resources.cap_gb >= 20.0`; on the 13 GB host,
     JFR ring buffers provide continuous `< 1%` CPU profiling with structured
     summary exports.
3. **Agent Diagnostic MCP Toolkit (Part 11 & Part 30).**
   * Add read/diagnostic MCP tools (all outputs scrubbed by Part 30 `Redactor`
     so no raw untrusted forum body text leaks into agent sessions) so Claude,
     Gemini, and Aegis can diagnose and verify fixes in real time:
     * `observability.logs.search` (LogQL over Loki, redacted)
     * `observability.traces.get` (TraceQL waterfall over Tempo)
     * `observability.metrics.query` (PromQL over Prometheus with in-process
       Micrometer fallback during heavy windows)
     * `observability.incidents.diagnose` (single-call bundle: grouped
       `IncidentKey`, recent Loki logs, Tempo trace spans, metrics, JFR hot-spot
       summary, matching Aegis past lessons, and matching Part 31 Runbook steps)
     * `observability.profile.jfr_summary` (redacted CPU/alloc/lock JFR summary)
     * `observability.slo.status` (live SLO compliance and error budget burn)
     * `observability.methods.telemetry` (700-method timing, weights, and drift)
     * `observability.remediate.run` (bounded self-healing action with dry-run
       preview and automated post-fix verification)

## Alternatives considered

* **Store traces inside OpenSearch without Tempo/Loki:** Rejected by the owner
  in favor of dedicated enterprise Grafana LGTM containers immediately.
* **Offload telemetry to an external cloud SaaS:** Rejected; violates ADR-0019 /
  Gap 42 local-first privacy and zero recurring SaaS fees.

## Consequences

* Part 4, Part 11, Part 14, Part 27, Part 30, Part 33, and Part 34 add `loki`
  and `tempo` (pinned container digests, health probes, retention settings,
  and exact `13.00 GB` proof).
* Live Claude/Gemini supervision sessions get full end-to-end 24/7 observability
  into logs, traces, metrics, JFR profiles, SLOs, and all 700 methods.
