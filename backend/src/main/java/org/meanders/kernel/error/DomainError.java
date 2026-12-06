// REQ: REQ-25-006
// REQ: REQ-28-001
package org.meanders.kernel.error;

import static org.meanders.kernel.error.ErrorMetadata.check;
import static org.meanders.kernel.error.ErrorMetadata.empty;
import static org.meanders.kernel.error.FailureClass.AUTH_OR_PERMISSION;
import static org.meanders.kernel.error.FailureClass.INTERNAL_DEFECT;
import static org.meanders.kernel.error.FailureClass.INVALID_INPUT;
import static org.meanders.kernel.error.FailureClass.POLICY_MISMATCH;
import static org.meanders.kernel.error.FailureClass.RESOURCE_EXHAUSTION;
import static org.meanders.kernel.error.FailureClass.SOURCE_GONE;
import static org.meanders.kernel.error.FailureClass.TRANSIENT;
import static org.meanders.kernel.error.FailureClass.UNKNOWN;

/** Closed typed domain error hierarchy for all modules (Parts 25, 28). */
public sealed interface DomainError permits
        DomainError.Validation, DomainError.NotFound, DomainError.Conflict,
        DomainError.AuthFailed, DomainError.PolicyDenied,
        DomainError.RateLimited, DomainError.ResourceExhausted,
        DomainError.ExternalUnavailable, DomainError.Transient,
        DomainError.Internal, DomainError.Unknown {

    int MAX_SUMMARY_LENGTH = 256;

    ErrorCode eventCode();
    String summary();
    ErrorMetadata metadata();
    FailureClass failureClass();
    default boolean retryable() { return failureClass().isRetryable(); }

    record Validation(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public Validation { check(eventCode, summary, metadata); }
        public Validation(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() { return INVALID_INPUT; }
    }
    record NotFound(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public NotFound { check(eventCode, summary, metadata); }
        public NotFound(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() { return SOURCE_GONE; }
    }
    record Conflict(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public Conflict { check(eventCode, summary, metadata); }
        public Conflict(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() { return INVALID_INPUT; }
    }
    record AuthFailed(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public AuthFailed { check(eventCode, summary, metadata); }
        public AuthFailed(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() {
            return AUTH_OR_PERMISSION;
        }
    }
    record PolicyDenied(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public PolicyDenied { check(eventCode, summary, metadata); }
        public PolicyDenied(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() { return POLICY_MISMATCH; }
    }
    record RateLimited(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public RateLimited { check(eventCode, summary, metadata); }
        public RateLimited(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() {
            return RESOURCE_EXHAUSTION;
        }
    }
    record ResourceExhausted(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public ResourceExhausted { check(eventCode, summary, metadata); }
        public ResourceExhausted(ErrorCode c, String s) {
            this(c, s, empty());
        }
        @Override public FailureClass failureClass() {
            return RESOURCE_EXHAUSTION;
        }
    }
    record ExternalUnavailable(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public ExternalUnavailable { check(eventCode, summary, metadata); }
        public ExternalUnavailable(ErrorCode c, String s) {
            this(c, s, empty());
        }
        @Override public FailureClass failureClass() { return TRANSIENT; }
    }
    record Transient(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public Transient { check(eventCode, summary, metadata); }
        public Transient(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() { return TRANSIENT; }
    }
    record Internal(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public Internal { check(eventCode, summary, metadata); }
        public Internal(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() { return INTERNAL_DEFECT; }
    }
    record Unknown(ErrorCode eventCode, String summary,
            ErrorMetadata metadata) implements DomainError {
        public Unknown { check(eventCode, summary, metadata); }
        public Unknown(ErrorCode c, String s) { this(c, s, empty()); }
        @Override public FailureClass failureClass() { return UNKNOWN; }
    }
}
