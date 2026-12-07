// REQ: REQ-26-009
// REQ: REQ-26-010
package org.meanders.jobs.api;

import java.time.Instant;
import java.util.Objects;

/** Closed lease-job event set driving LeaseJob.transition. */
public sealed interface LeaseEvent permits LeaseEvent.Claim,
        LeaseEvent.Heartbeat, LeaseEvent.Pause,
        LeaseEvent.Resume, LeaseEvent.Succeed,
        LeaseEvent.Fail, LeaseEvent.Block,
        LeaseEvent.Escalate, LeaseEvent.Die {

    /** A worker claims a queued job until expiresAt. */
    record Claim(String leaseOwner, Instant expiresAt)
            implements LeaseEvent {
        public Claim {
            checkOwner(leaseOwner);
            Objects.requireNonNull(expiresAt, "expiresAt");
        }
    }

    /** A holder extends its lease until expiresAt. */
    record Heartbeat(Instant expiresAt)
            implements LeaseEvent {
        public Heartbeat {
            Objects.requireNonNull(expiresAt, "expiresAt");
        }
    }

    /** A pause request, or the boundary reached in PAUSING. */
    record Pause() implements LeaseEvent {
    }

    /** A resume: PAUSED back to QUEUED, or prereq met. */
    record Resume() implements LeaseEvent {
    }

    /** The output committed before the worker stopped. */
    record Succeed() implements LeaseEvent {
    }

    /** A failure; retryable with budget requeues the job. */
    record Fail(boolean retryable, boolean budgetLeft,
            String errorCode) implements LeaseEvent {
        public Fail {
            checkCode(errorCode);
        }
    }

    /** A named prerequisite is missing until the deadline. */
    record Block(Instant escalationDeadline)
            implements LeaseEvent {
        public Block {
            Objects.requireNonNull(
                    escalationDeadline, "escalationDeadline");
        }
    }

    /** A deadline check: past it the blocked job fails. */
    record Escalate(Instant now) implements LeaseEvent {
        public Escalate {
            Objects.requireNonNull(now, "now");
        }
    }

    /** A poison job whose retry budget is spent. */
    record Die() implements LeaseEvent {
    }

    private static void checkOwner(String owner) {
        Objects.requireNonNull(owner, "leaseOwner");
        if (owner.isBlank()) {
            throw new IllegalArgumentException(
                    "leaseOwner must be non-blank");
        }
    }

    private static void checkCode(String code) {
        Objects.requireNonNull(code, "errorCode");
        if (code.isBlank()) {
            throw new IllegalArgumentException(
                    "errorCode must be non-blank");
        }
    }
}
