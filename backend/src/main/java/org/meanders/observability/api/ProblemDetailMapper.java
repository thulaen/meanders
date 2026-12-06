// REQ: REQ-28-009
package org.meanders.observability.api;

import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.error.DomainError;

/** Maps sealed DomainError subtypes to redacted RFC 9457 ProblemDetail. */
public interface ProblemDetailMapper {

    ProblemDetail map(
            String module, DomainError error,
            String faultLocation, CorrelationId correlationId);
}
