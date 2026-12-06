// REQ: REQ-14-024
// REQ: REQ-30-001
// REQ: REQ-30-003
package org.meanders.observability.api;

import io.opentelemetry.api.trace.Span;
import io.opentelemetry.api.trace.SpanContext;
import java.util.*;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.regex.Pattern;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.core.RunId;
import org.meanders.kernel.core.SiteId;
import org.slf4j.MDC;

/** MDC context carrier and OTel trace/span helper (Parts 14, 30). */
public record LogContext(
        String siteId, String module, String eventCode,
        String traceId, String spanId,
        @Nullable String correlationId, @Nullable String runId,
        @Nullable String jobId, @Nullable String incidentKey) {

    public static final String ZERO_TRACE_ID = "0".repeat(32);
    public static final String ZERO_SPAN_ID = "0".repeat(16);
    private static final Pattern HEX32 = Pattern.compile("[0-9a-f]{32}");
    private static final Pattern HEX16 = Pattern.compile("[0-9a-f]{16}");
    private static final Pattern MOD_SEG = Pattern.compile(
            "[a-z][a-z0-9_-]{0,31}");
    private static final Pattern OP_SEG = Pattern.compile(
            "[a-z0-9](?:[a-z0-9_.-]{0,46}[a-z0-9])?");

    public LogContext {
        requireNonBlank(siteId, "siteId");
        requireNonBlank(module, "module");
        requireNonBlank(eventCode, "eventCode");
        if (!HEX32.matcher(Objects.requireNonNull(traceId, "traceId"))
                .matches()) {
            throw new IllegalArgumentException("traceId must be 32 lower hex");
        }
        if (!HEX16.matcher(Objects.requireNonNull(spanId, "spanId"))
                .matches()) {
            throw new IllegalArgumentException("spanId must be 16 lower hex");
        }
    }

    public static LogContext ofCurrentSpan(
            SiteId siteId, String module, String eventCode,
            @Nullable CorrelationId corr, @Nullable RunId runId) {
        SpanContext sc = Span.current().getSpanContext();
        return new LogContext(
                Objects.requireNonNull(siteId, "siteId").value().toString(),
                module, eventCode, sc.getTraceId(), sc.getSpanId(),
                corr != null ? corr.value() : null,
                runId != null ? runId.value().toString() : null, null, null);
    }

    public LogContext withJobAndIncident(
            @Nullable UUID jobId, @Nullable IncidentKey incidentKey) {
        return new LogContext(siteId, module, eventCode, traceId, spanId,
                correlationId, runId,
                jobId != null ? jobId.toString() : null,
                incidentKey != null ? incidentKey.digest() : null);
    }

    /** Returns a copy with all string context fields scrubbed via redactor. */
    public LogContext redact(Redactor redactor) {
        Objects.requireNonNull(redactor, "redactor");
        return new LogContext(
                reqRedact(redactor, siteId), reqRedact(redactor, module),
                reqRedact(redactor, eventCode), traceId, spanId,
                optRedact(redactor, correlationId), optRedact(redactor, runId),
                optRedact(redactor, jobId), optRedact(redactor, incidentKey));
    }

    /** Formats Part 30 span name {@code <module>.<operation>}. */
    public static String spanName(String module, String operation) {
        Objects.requireNonNull(module, "module");
        Objects.requireNonNull(operation, "operation");
        if (!MOD_SEG.matcher(module).matches()
                || !OP_SEG.matcher(operation).matches()
                || operation.contains("..")) {
            throw new IllegalArgumentException("invalid span name segment");
        }
        return module + "." + operation;
    }

    /** Installs redacted context into SLF4J MDC and restores once on close. */
    public Scope openMdc(Redactor redactor) {
        LogContext safe = redact(redactor);
        Map<String, @Nullable String> prev = new LinkedHashMap<>();
        put(prev, "site_id", safe.siteId);
        put(prev, "module", safe.module);
        put(prev, "event_code", safe.eventCode);
        put(prev, "trace_id", safe.traceId);
        put(prev, "span_id", safe.spanId);
        put(prev, "correlation_id", safe.correlationId);
        put(prev, "run_id", safe.runId);
        put(prev, "job_id", safe.jobId);
        put(prev, "incident_key", safe.incidentKey);
        AtomicBoolean closed = new AtomicBoolean(false);
        return () -> {
            if (closed.compareAndSet(false, true)) {
                prev.forEach((k, v) -> {
                    if (v == null) { MDC.remove(k); } else { MDC.put(k, v); }
                });
            }
        };
    }

    private static String reqRedact(Redactor r, String v) {
        String s = r.redactText(v);
        return s.isBlank() ? Redactor.REDACTED : s;
    }

    private static @Nullable String optRedact(Redactor r, @Nullable String v) {
        return v == null ? null : r.redactText(v);
    }

    private static void put(
            Map<String, @Nullable String> prev, String k, @Nullable String v) {
        prev.put(k, MDC.get(k));
        if (v == null) { MDC.remove(k); } else { MDC.put(k, v); }
    }

    private static void requireNonBlank(String v, String name) {
        if (Objects.requireNonNull(v, name).isBlank()) {
            throw new IllegalArgumentException(name + " blank");
        }
    }

    /** AutoCloseable idempotent MDC restoration scope. */
    @FunctionalInterface
    public interface Scope extends AutoCloseable {
        @Override void close();
    }
}
