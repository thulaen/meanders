// REQ: REQ-14-024
// REQ: REQ-30-001
// REQ: REQ-30-003
package org.meanders.observability.api;

import java.time.Clock;
import java.time.Instant;
import java.util.Objects;
import org.jspecify.annotations.Nullable;

/** Single-line redacted structured JSON log record (Part 30). */
public record StructuredLogRecord(
        Instant timestamp, Level level, Service service,
        LogContext context, @Nullable String errorType, String message) {

    public enum Level { ERROR, WARN, INFO, DEBUG }

    public enum Service {
        APP("app"), WORKER("worker"), AEGIS("aegis");
        private final String wire;
        Service(String wire) { this.wire = wire; }
        public String wireName() { return wire; }
    }

    /** Input payload for building a redacted {@link StructuredLogRecord}. */
    public record Entry(
            Level level, Service service,
            @Nullable String errorType, String message) {
        public Entry {
            Objects.requireNonNull(level, "level");
            Objects.requireNonNull(service, "service");
            Objects.requireNonNull(message, "message");
        }
    }

    public StructuredLogRecord {
        Objects.requireNonNull(timestamp, "timestamp");
        Objects.requireNonNull(level, "level");
        Objects.requireNonNull(service, "service");
        Objects.requireNonNull(context, "context");
        Objects.requireNonNull(message, "message");
    }

    public static StructuredLogRecord create(
            Clock clock, Redactor redactor, LogContext context, Entry entry) {
        Objects.requireNonNull(clock, "clock");
        Objects.requireNonNull(redactor, "redactor");
        Objects.requireNonNull(context, "context");
        Objects.requireNonNull(entry, "entry");
        LogContext safeCtx = context.redact(redactor);
        String safeMsg = redactor.redactText(entry.message());
        String safeErr = entry.errorType() == null
                ? null : redactor.redactText(entry.errorType());
        return new StructuredLogRecord(clock.instant(), entry.level(),
                entry.service(), safeCtx, safeErr, safeMsg);
    }

    /** Serializes to a single-line JSON string with all Part 30 fields. */
    public String toJson() {
        StringBuilder sb = new StringBuilder(256).append('{');
        ProblemDetail.appendStr(sb, "timestamp", timestamp.toString(), false);
        ProblemDetail.appendStr(sb, "level", level.name(), true);
        ProblemDetail.appendStr(sb, "service", service.wireName(), true);
        ProblemDetail.appendStr(sb, "module", context.module(), true);
        ProblemDetail.appendStr(sb, "event_code", context.eventCode(), true);
        ProblemDetail.appendStr(sb, "site_id", context.siteId(), true);
        ProblemDetail.appendStr(sb, "trace_id", context.traceId(), true);
        ProblemDetail.appendStr(sb, "span_id", context.spanId(), true);
        appendOpt(sb, "correlation_id", context.correlationId());
        appendOpt(sb, "run_id", context.runId());
        appendOpt(sb, "job_id", context.jobId());
        appendOpt(sb, "incident_key", context.incidentKey());
        appendOpt(sb, "error_type", errorType);
        ProblemDetail.appendStr(sb, "message", message, true);
        return sb.append('}').toString();
    }

    private static void appendOpt(
            StringBuilder sb, String key, @Nullable String val) {
        if (val != null) { ProblemDetail.appendStr(sb, key, val, true); }
    }
}
