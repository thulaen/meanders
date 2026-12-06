// REQ: REQ-15-117
// REQ: REQ-25-001
package org.meanders.kernel;

import java.util.Objects;

/** Canonical sealed outcome exemplar with exhaustive switch (ADR-0069). */
public sealed interface ExemplarDecision
        permits ExemplarDecision.Accepted, ExemplarDecision.Rejected {

    record Accepted(ExemplarScore score) implements ExemplarDecision {
        public Accepted {
            Objects.requireNonNull(score, "score must not be null");
        }
    }

    record Rejected(String reason) implements ExemplarDecision {
        public Rejected {
            Objects.requireNonNull(reason, "reason must not be null");
            if (reason.isBlank()) {
                throw new IllegalArgumentException(
                        "reason must not be blank");
            }
        }
    }

    static String format(ExemplarDecision decision) {
        Objects.requireNonNull(decision, "decision must not be null");
        return switch (decision) {
            case Accepted(var score) -> "ACCEPTED:" + score.value();
            case Rejected(var reason) -> "REJECTED:" + reason;
        };
    }
}
