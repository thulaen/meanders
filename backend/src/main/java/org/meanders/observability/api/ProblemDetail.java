// REQ: REQ-28-009
package org.meanders.observability.api;

import java.util.Objects;

/** Immutable RFC 9457 ProblemDetail payload (Parts 28, 30). */
public record ProblemDetail(
        String type, String title, int status, String detail,
        String eventCode, String incidentId, String correlationId,
        boolean retryable) {

    public ProblemDetail {
        requireText(type, "type");
        requireText(title, "title");
        if (status < 400 || status > 599) {
            throw new IllegalArgumentException("status must be 400..599");
        }
        requireText(detail, "detail");
        requireText(eventCode, "eventCode");
        requireText(incidentId, "incidentId");
        requireText(correlationId, "correlationId");
    }

    /** Serializes to a single-line RFC 9457 JSON object (Part 28). */
    public String toJson() {
        StringBuilder sb = new StringBuilder(256).append('{');
        appendStr(sb, "type", type, false);
        appendStr(sb, "title", title, true);
        sb.append(",\"status\":").append(status);
        appendStr(sb, "detail", detail, true);
        appendStr(sb, "event_code", eventCode, true);
        appendStr(sb, "incident_id", incidentId, true);
        appendStr(sb, "correlation_id", correlationId, true);
        sb.append(",\"retryable\":").append(retryable).append('}');
        return sb.toString();
    }

    static void appendStr(
            StringBuilder sb, String key, String val, boolean comma) {
        if (comma) { sb.append(','); }
        sb.append('"').append(key).append("\":\"");
        escapeJson(sb, val);
        sb.append('"');
    }

    static void escapeJson(StringBuilder sb, String val) {
        for (int i = 0; i < val.length(); i++) {
            char c = val.charAt(i);
            if (c == '"' || c == '\\') { sb.append('\\').append(c); }
            else if (isUnsafeJsonChar(c)) { sb.append(' '); }
            else { sb.append(c); }
        }
    }

    private static boolean isUnsafeJsonChar(char c) {
        return c <= 0x1F || (c >= 0x7F && c <= 0x9F)
                || c == '\u2028' || c == '\u2029' || Character.isSurrogate(c);
    }

    private static void requireText(String v, String name) {
        Objects.requireNonNull(v, name);
        if (v.isBlank()) { throw new IllegalArgumentException(name); }
    }
}
