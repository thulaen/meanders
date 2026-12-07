// REQ: REQ-25-009
// REQ: REQ-25-011
package org.meanders.storage.outbox.internal;

import java.time.Instant;
import java.util.Objects;

/**
 * Decides redelivery and exhaustion (Parts 25, 26).
 * Past the retry budget a publication is failed; the
 * caller raises the incident and only an MCP call with
 * a reason may resubmit it (REQ-25-011; incident and
 * MCP wiring land outside this slice).
 */
public record ResubmitPolicy(
        int maxAttempts, long resubmitAfterSeconds) {

    public ResubmitPolicy {
        if (maxAttempts <= 0) {
            throw new IllegalArgumentException(
                    "maxAttempts must be > 0");
        }
        if (resubmitAfterSeconds <= 0) {
            throw new IllegalArgumentException(
                    "resubmitAfterSeconds must be > 0");
        }
    }

    /**
     * True when an unpublished row is due for relay:
     * first attempts go immediately, later ones only
     * once resubmitAfterSeconds past occurredAt elapsed.
     */
    public boolean shouldRelay(
            Instant occurredAt,
            int attempts,
            boolean published,
            Instant now) {
        Objects.requireNonNull(occurredAt, "occurredAt");
        Objects.requireNonNull(now, "now");
        if (published) {
            return false;
        }
        if (attempts <= 0) {
            return true;
        }
        Instant due =
                occurredAt.plusSeconds(resubmitAfterSeconds);
        return !due.isAfter(now);
    }

    /** True past the retry budget (failed; the caller
     * raises the incident, MCP-only resubmit follows). */
    public boolean isExhausted(int attempts) {
        return attempts > maxAttempts;
    }

    /** Validates a manual-resubmit reason (blank -> IAE). */
    public static String requireReason(String reason) {
        Objects.requireNonNull(reason, "reason");
        if (reason.isBlank()) {
            throw new IllegalArgumentException(
                    "reason must be non-blank");
        }
        return reason.trim();
    }
}
