// REQ: REQ-04-069
// REQ: REQ-04-075
// REQ: REQ-32-001
package org.meanders.storage.api;

import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

/** Validated storage timeout and Flyway location bundle. */
public record StorageConfig(
        ConnectionBudget budget,
        int statementTimeoutMs,
        int lockTimeoutMs,
        int idleInTxnTimeoutMs,
        List<String> flywayLocations) {

    /** Prefix every Flyway module location must use. */
    public static final String LOCATION_PREFIX =
            "classpath:db/migration/";
    static final int MIN_TIMEOUT_MS = 1;
    static final int MAX_TIMEOUT_MS = 600_000;

    public StorageConfig {
        Objects.requireNonNull(budget, "budget");
        checkTimeout("statementTimeoutMs", statementTimeoutMs);
        checkTimeout("lockTimeoutMs", lockTimeoutMs);
        checkTimeout("idleInTxnTimeoutMs", idleInTxnTimeoutMs);
        Objects.requireNonNull(flywayLocations, "flywayLocations");
        if (flywayLocations.isEmpty()) {
            throw new IllegalArgumentException(
                    "flywayLocations empty");
        }
        List<String> copy =
                new ArrayList<>(flywayLocations.size());
        for (String location : flywayLocations) {
            if (location == null || location.isBlank()
                    || !location.startsWith(LOCATION_PREFIX)) {
                throw new IllegalArgumentException(
                        "flyway location invalid: " + location);
            }
            copy.add(location);
        }
        flywayLocations = List.copyOf(copy);
    }

    private static void checkTimeout(String name, int value) {
        Objects.requireNonNull(name, "name");
        if (value < MIN_TIMEOUT_MS || value > MAX_TIMEOUT_MS) {
            throw new IllegalArgumentException(
                    name + " out of range 1..600000");
        }
    }
}
