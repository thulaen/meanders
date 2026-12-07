// REQ: REQ-32-004
package org.meanders.jobs.api;

import java.util.Objects;

/**
 * Temporal payload with a stable logical name (never a
 * Java FQCN, so refactors never break stored payloads)
 * and an explicit schemaVersion carried on the wire.
 */
public record JobPayload(String logicalName,
        int schemaVersion, String json) {

    public JobPayload {
        Objects.requireNonNull(logicalName, "logicalName");
        if (logicalName.isBlank()) {
            throw new IllegalArgumentException(
                    "logicalName must be non-blank");
        }
        if (schemaVersion < 0) {
            throw new IllegalArgumentException(
                    "schemaVersion must be >= 0");
        }
        Objects.requireNonNull(json, "json");
        if (json.isBlank()) {
            throw new IllegalArgumentException(
                    "json must be non-blank");
        }
    }
}
