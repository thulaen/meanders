// REQ: REQ-30-007
// REQ: REQ-30-008
package org.meanders.operations.alerts.api;

import java.time.Instant;
import java.util.Objects;
import org.meanders.operations.alerts.api.AlertRule.Severity;

/** One fired in-process alert (Part 30). */
public record Alert(String ruleId, Severity severity,
        double observedValue, Instant evaluatedAt) {

    public Alert {
        Objects.requireNonNull(ruleId, "ruleId");
        Objects.requireNonNull(severity, "severity");
        Objects.requireNonNull(evaluatedAt,
                "evaluatedAt");
        if (ruleId.isBlank()) {
            throw new IllegalArgumentException(
                    "ruleId must be non-blank");
        }
    }
}
