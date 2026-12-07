// REQ: REQ-30-007
// REQ: REQ-30-008
package org.meanders.operations.alerts.api;

import java.util.Objects;

/** One alert rule evaluated in process (Part 30). */
public record AlertRule(String id, String gaugeName,
        double threshold, Severity severity,
        String runbookRef) {

    /** Alert severity ladder (Part 30). */
    public enum Severity {
        WARNING,
        P1,
        P0
    }

    public AlertRule {
        Objects.requireNonNull(id, "id");
        Objects.requireNonNull(gaugeName,
                "gaugeName");
        Objects.requireNonNull(severity,
                "severity");
        Objects.requireNonNull(runbookRef,
                "runbookRef");
        if (id.isBlank()) {
            throw new IllegalArgumentException(
                    "id must be non-blank");
        }
        if (gaugeName.isBlank()) {
            throw new IllegalArgumentException(
                    "gaugeName must be non-blank");
        }
        if (Double.isNaN(threshold)) {
            throw new IllegalArgumentException(
                    "threshold must be a number");
        }
        if (runbookRef.isBlank()) {
            throw new IllegalArgumentException(
                    "runbookRef must be non-blank");
        }
    }
}
