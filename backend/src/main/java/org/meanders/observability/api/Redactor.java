// REQ: REQ-12-046
// REQ: REQ-28-009
package org.meanders.observability.api;

import java.util.Map;
import java.util.Set;

/** Strict allowlist-first redactor for logs, errors, and bundles (ADR-0019). */
public interface Redactor {
    String REDACTED = "[REDACTED]";
    int DEFAULT_MAX_OUTPUT_LENGTH = 4096;
    Set<String> DIAGNOSTIC_ALLOWLIST = Set.of(
            "event_code", "error_type", "failure_class", "incident_key",
            "correlation_id", "module", "site_id", "trace_id", "span_id",
            "service", "version", "settings_digest", "runbook", "retryable");

    String redactText(String input);
    Map<String, String> redactFields(
            Map<String, String> input, Set<String> allowlist);
    default Map<String, String> diagnosticBundle(Map<String, String> input) {
        return redactFields(input, DIAGNOSTIC_ALLOWLIST);
    }
}
