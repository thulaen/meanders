// REQ: REQ-28-009
package org.meanders.observability.internal;

import java.util.Objects;
import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.error.DomainError;
import org.meanders.observability.api.IncidentKey;
import org.meanders.observability.api.ProblemDetail;
import org.meanders.observability.api.ProblemDetailMapper;
import org.meanders.observability.api.Redactor;

/** Exhaustive Java 25 switch mapper from DomainError to ProblemDetail. */
public final class DefaultProblemDetailMapper implements ProblemDetailMapper {

    private static final String TYPE_PREFIX = "urn:meanders:error:";
    private final Redactor redactor;

    public DefaultProblemDetailMapper(Redactor redactor) {
        this.redactor = Objects.requireNonNull(redactor, "redactor");
    }

    @Override
    public ProblemDetail map(
            String module, DomainError error,
            String faultLocation, CorrelationId correlationId) {
        Objects.requireNonNull(error, "error");
        Objects.requireNonNull(correlationId, "correlationId");
        IncidentKey key = IncidentKey.from(module, error, faultLocation);
        Spec spec = classify(error);
        String detail = spec.opaque()
                ? spec.fallbackDetail()
                : safeDetail(redactor.redactText(error.summary()),
                        spec.fallbackDetail());
        String safeCid = safeDetail(
                redactor.redactText(correlationId.value()), Redactor.REDACTED);
        return new ProblemDetail(
                TYPE_PREFIX + error.eventCode().value(),
                spec.title(), spec.status(), detail,
                error.eventCode().value(), key.digest(),
                safeCid, error.retryable());
    }

    private static String safeDetail(String redacted, String fallback) {
        return redacted.isBlank() ? fallback : redacted;
    }

    private static Spec classify(DomainError error) {
        return switch (error.failureClass()) {
            case INVALID_INPUT -> invalidSpec(error);
            case SOURCE_GONE -> new Spec(
                    404, "Not Found", "Resource not found", false);
            case AUTH_OR_PERMISSION -> new Spec(
                    401, "Unauthorized", "Authentication failed", false);
            case POLICY_MISMATCH -> new Spec(
                    403, "Forbidden", "Policy denied action", false);
            case RESOURCE_EXHAUSTION -> exhaustedSpec(error);
            case TRANSIENT -> new Spec(
                    503, "Service Unavailable", "Service unavailable", false);
            case INTERNAL_DEFECT -> new Spec(
                    500, "Internal Server Error",
                    "Internal processing error", true);
            case UNKNOWN -> new Spec(
                    500, "Internal Server Error",
                    "Unexpected failure occurred", true);
        };
    }

    private static Spec invalidSpec(DomainError error) {
        return error instanceof DomainError.Conflict
                ? new Spec(409, "Conflict", "State conflict", false)
                : new Spec(400, "Bad Request", "Validation failed", false);
    }

    private static Spec exhaustedSpec(DomainError error) {
        return error instanceof DomainError.RateLimited
                ? new Spec(429, "Too Many Requests",
                        "Rate limit exceeded", false)
                : new Spec(503, "Service Unavailable",
                        "Resource exhausted", false);
    }

    private record Spec(
            int status, String title, String fallbackDetail, boolean opaque) {}
}
