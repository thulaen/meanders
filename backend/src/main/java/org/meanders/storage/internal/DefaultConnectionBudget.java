// REQ: REQ-04-069
// REQ: REQ-25-007
package org.meanders.storage.internal;

import java.util.LinkedHashMap;
import java.util.Map;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;
import org.meanders.kernel.error.Result;
import org.meanders.storage.api.ConnectionBudget;

/** Canonical Part 34 30-connection bulkhead split (Gap 250). */
public final class DefaultConnectionBudget {

    /** Creates a stateless helper (all behaviour is static). */
    public DefaultConnectionBudget() {
    }

    /** Canonical split: 8 app, 4 worker, 12 temporal, 2+2+2. */
    public static ConnectionBudget canonical() {
        Map<String, Integer> maxima = new LinkedHashMap<>();
        maxima.put("app", 8);
        maxima.put("worker", 4);
        maxima.put("temporal_default", 6);
        maxima.put("temporal_visibility", 6);
        maxima.put("aegis", 2);
        maxima.put("backup", 2);
        maxima.put("admin", 2);
        return new ConnectionBudget(maxima, 30);
    }

    /** Builds a budget, reporting violations as a Result. */
    public static Result<ConnectionBudget> validate(
            @Nullable Map<String, Integer> maxima,
            int maxConnections) {
        if (maxima == null) {
            return Result.err(new DomainError.Validation(
                    ErrorCode.of("STORAGE.INVALID_BUDGET"),
                    "invalid connection budget",
                    ErrorMetadata.empty()));
        }
        try {
            return Result.ok(
                    new ConnectionBudget(maxima, maxConnections));
        } catch (RuntimeException ex) {
            return Result.err(new DomainError.Validation(
                    ErrorCode.of("STORAGE.INVALID_BUDGET"),
                    "invalid connection budget",
                    ErrorMetadata.empty()));
        }
    }
}
