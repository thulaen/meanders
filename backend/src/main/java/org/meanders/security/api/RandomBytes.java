// REQ: REQ-13-069
// REQ: REQ-28-001
package org.meanders.security.api;

import java.security.SecureRandom;
import java.util.Objects;

/** Cryptographically secure random byte source (injectable for testing). */
@FunctionalInterface
public interface RandomBytes {
    byte[] nextBytes(int length);
    static RandomBytes from(SecureRandom random) {
        Objects.requireNonNull(random, "random");
        return length -> {
            if (length <= 0) {
                throw new IllegalArgumentException("length must be positive");
            }
            byte[] out = new byte[length];
            random.nextBytes(out);
            return out;
        };
    }
}
