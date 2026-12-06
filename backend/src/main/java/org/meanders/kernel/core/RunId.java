// REQ: REQ-25-006
// REQ: REQ-25-013
package org.meanders.kernel.core;

import java.util.*;

/** Stable run identifier used for traceability and RNG seeding (Part 25). */
public record RunId(UUID value) {
    public RunId { Objects.requireNonNull(value, "value"); }
    public static RunId parse(String raw) {
        return new RunId(UUID.fromString(Objects.requireNonNull(raw).trim()));
    }
}
