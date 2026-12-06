// REQ: REQ-25-006
package org.meanders.kernel.core;

import java.util.Objects;

/** Non-blank, control-free correlation identifier (Part 25). */
public record CorrelationId(String value) {
    public static final int MAX_LENGTH = 128;
    public CorrelationId {
        Objects.requireNonNull(value, "value");
        if (value.isEmpty() || value.length() > MAX_LENGTH
                || value.chars().anyMatch(c -> c <= 0x20 || c >= 0x7F)) {
            throw new IllegalArgumentException("invalid correlationId");
        }
    }
}
