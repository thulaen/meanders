// REQ: REQ-14-024
// REQ: REQ-30-001
// REQ: REQ-30-003
package org.meanders.observability.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import io.opentelemetry.api.trace.Span;
import io.opentelemetry.api.trace.SpanContext;
import io.opentelemetry.api.trace.TraceFlags;
import io.opentelemetry.api.trace.TraceState;
import io.opentelemetry.context.Scope;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.core.RunId;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.FailureClass;
import org.meanders.observability.api.StructuredLogRecord.Entry;
import org.meanders.observability.api.StructuredLogRecord.Level;
import org.meanders.observability.api.StructuredLogRecord.Service;
import org.meanders.observability.internal.AllowlistRedactor;
import org.meanders.security.api.RedactedSecret;
import org.meanders.security.api.SecretStore;
import org.slf4j.MDC;

/** Tests for LogContext, OTel trace propagation, MDC, and JSON records. */
class LogContextAndRecordTest {

    private static final String SECRET = "secret-mdc-value-77";
    private static final Redactor REDACTOR = new AllowlistRedactor(
            SecretStore.of(
                    Map.of("tok", RedactedSecret.ofUtf8(SECRET)), Set.of()));
    private static final Clock FIXED_CLOCK = Clock.fixed(
            Instant.parse("2026-12-06T09:30:00Z"), ZoneOffset.UTC);

    @Test
    void extractsZeroIdsWithoutSpanAndPropagatesActiveOtelSpan() {
        SiteId site = new SiteId(UUID.fromString(
                "11111111-1111-1111-1111-111111111111"));
        LogContext noSpan = LogContext.ofCurrentSpan(
                site, "xenforo", "xenforo.sync.ok", null, null);
        assertThat(noSpan.traceId()).isEqualTo(LogContext.ZERO_TRACE_ID);
        assertThat(noSpan.spanId()).isEqualTo(LogContext.ZERO_SPAN_ID);
        assertThat(noSpan.correlationId()).isNull();
        assertThat(noSpan.runId()).isNull();

        String tid = "0123456789abcdef0123456789abcdef";
        String sid = "fedcba9876543210";
        SpanContext sc = SpanContext.create(
                tid, sid, TraceFlags.getSampled(), TraceState.getDefault());
        CorrelationId cid = new CorrelationId("corr-9");
        RunId rid = new RunId(UUID.fromString(
                "22222222-2222-2222-2222-222222222222"));
        try (Scope _ = Span.wrap(sc).makeCurrent()) {
            LogContext active = LogContext.ofCurrentSpan(
                    site, "mcp", "mcp.tool.ok", cid, rid);
            assertThat(active.traceId()).isEqualTo(tid);
            assertThat(active.spanId()).isEqualTo(sid);
            assertThat(active.correlationId()).isEqualTo("corr-9");
            assertThat(active.runId()).isEqualTo(rid.value().toString());
        }
    }

    @Test
    void opensRedactedMdcAndRestoresPriorValuesCleanly() {
        SiteId site = new SiteId(UUID.fromString(
                "33333333-3333-3333-3333-333333333333"));
        UUID jobId = UUID.fromString("44444444-4444-4444-4444-444444444444");
        IncidentKey ik = IncidentKey.of(
                "obs", ErrorCode.of("obs.err"), FailureClass.TRANSIENT, "loc");
        LogContext ctx = new LogContext(
                site.value().toString(), "obs", "obs.err",
                LogContext.ZERO_TRACE_ID, LogContext.ZERO_SPAN_ID,
                "cid-" + SECRET, null, null, null)
                .withJobAndIncident(jobId, ik);
        MDC.put("module", "prior-mod");
        MDC.remove("job_id");
        try {
            LogContext.Scope scope = ctx.openMdc(REDACTOR);
            try {
                assertThat(MDC.get("site_id"))
                        .isEqualTo(site.value().toString());
                assertThat(MDC.get("module")).isEqualTo("obs");
                assertThat(MDC.get("event_code")).isEqualTo("obs.err");
                assertThat(MDC.get("trace_id")).hasSize(32);
                assertThat(MDC.get("span_id")).hasSize(16);
                assertThat(MDC.get("correlation_id"))
                        .doesNotContain(SECRET).contains("[REDACTED]");
                assertThat(MDC.get("run_id")).isNull();
                assertThat(MDC.get("job_id")).isEqualTo(jobId.toString());
                assertThat(MDC.get("incident_key")).isEqualTo(ik.digest());
            } finally { scope.close(); }
            assertThat(MDC.get("module")).isEqualTo("prior-mod");
            assertThat(MDC.get("job_id")).isNull();
            MDC.put("module", "later-mod");
            scope.close();
            assertThat(MDC.get("module")).isEqualTo("later-mod");
        } finally { MDC.clear(); }
    }

    @Test
    void serializesStructuredLogRecordsWithAndWithoutOptionalFields() {
        LogContext full = new LogContext(
                "site-" + SECRET, "xenforo", "xenforo.sync.rate_limited",
                "0123456789abcdef0123456789abcdef", "0123456789abcdef",
                "cid-" + SECRET, "run-1", "job-1", "a".repeat(64));
        StructuredLogRecord rec = StructuredLogRecord.create(
                FIXED_CLOCK, REDACTOR, full,
                new Entry(Level.ERROR, Service.WORKER,
                        "RateLimited " + SECRET, "hit 429 " + SECRET));
        assertThat(rec.message()).isEqualTo("hit 429 [REDACTED]");
        assertThat(rec.timestamp()).isEqualTo(FIXED_CLOCK.instant());
        assertThat(rec.level()).isEqualTo(Level.ERROR);
        assertThat(rec.service()).isEqualTo(Service.WORKER);
        assertThat(rec.context().siteId()).isEqualTo("site-[REDACTED]");
        assertThat(rec.errorType()).isEqualTo("RateLimited [REDACTED]");
        String json = rec.toJson();
        assertThat(json).contains(
                "\"timestamp\":\"2026-12-06T09:30:00Z\"",
                "\"level\":\"ERROR\"", "\"service\":\"worker\"",
                "\"module\":\"xenforo\"",
                "\"event_code\":\"xenforo.sync.rate_limited\"",
                "\"site_id\":\"site-[REDACTED]\"",
                "\"trace_id\":\"0123456789abcdef0123456789abcdef\"",
                "\"span_id\":\"0123456789abcdef\"",
                "\"correlation_id\":\"cid-[REDACTED]\"", "\"run_id\":\"run-1\"",
                "\"job_id\":\"job-1\"",
                "\"incident_key\":\"" + "a".repeat(64) + "\"",
                "\"error_type\":\"RateLimited [REDACTED]\"",
                "\"message\":\"hit 429 [REDACTED]\"")
                .doesNotContain(SECRET, "\n", "\r");
    }

    @Test
    void serializesMinimalStructuredLogRecordWithoutOptionalFields() {
        LogContext base = new LogContext(
                "s", "obs", "obs.ok",
                LogContext.ZERO_TRACE_ID, LogContext.ZERO_SPAN_ID,
                null, null, null, null);
        LogContext minimal = base.withJobAndIncident(null, null);
        StructuredLogRecord info = StructuredLogRecord.create(
                FIXED_CLOCK, REDACTOR, minimal,
                new Entry(Level.INFO, Service.AEGIS, null, "ok"));
        assertThat(minimal.jobId()).isNull();
        assertThat(minimal.incidentKey()).isNull();
        assertThat(Service.APP.wireName()).isEqualTo("app");
        assertThat(info.toJson())
                .contains("\"service\":\"aegis\"")
                .doesNotContain("correlation_id", "run_id", "job_id",
                        "incident_key", "error_type");
    }

    @Test
    void validatesSpanNamesAndLogContextFields() {
        assertThat(LogContext.spanName("mcp", "tool.search"))
                .isEqualTo("mcp.tool.search");
        assertThat(LogContext.spanName("a", "b")).isEqualTo("a.b");
        for (String[] pair : new String[][] {
                {"BadMod", "op"}, {".", "op"}, {"mcp", "bad op"},
                {"mcp", "a..b"}
        }) {
            assertThatThrownBy(() -> LogContext.spanName(pair[0], pair[1]))
                    .isInstanceOf(IllegalArgumentException.class);
        }
        Redactor blanker = new Redactor() {
            @Override public String redactText(String in) { return " "; }
            @Override public Map<String, String> redactFields(
                    Map<String, String> in, Set<String> a) { return Map.of(); }
        };
        LogContext blanked = new LogContext("s", "obs", "obs.ok",
                LogContext.ZERO_TRACE_ID, LogContext.ZERO_SPAN_ID,
                null, null, null, null).redact(blanker);
        assertThat(blanked.siteId()).isEqualTo("[REDACTED]");
        for (String[] bad : new String[][] {
                {" ", "obs", "obs.ok", LogContext.ZERO_TRACE_ID,
                        LogContext.ZERO_SPAN_ID},
                {"s", " ", "obs.ok", LogContext.ZERO_TRACE_ID,
                        LogContext.ZERO_SPAN_ID},
                {"s", "obs", " ", LogContext.ZERO_TRACE_ID,
                        LogContext.ZERO_SPAN_ID},
                {"s", "obs", "obs.ok", "short", LogContext.ZERO_SPAN_ID},
                {"s", "obs", "obs.ok", LogContext.ZERO_TRACE_ID, "short"}
        }) {
            assertThatThrownBy(() -> new LogContext(
                    bad[0], bad[1], bad[2], bad[3], bad[4],
                    null, null, null, null))
                    .isInstanceOf(IllegalArgumentException.class);
        }
    }
}
