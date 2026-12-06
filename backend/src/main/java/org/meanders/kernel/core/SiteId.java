// REQ: REQ-02-031
// REQ: REQ-25-006
package org.meanders.kernel.core;

import java.util.*;

/** Stable multi-site identifier (Part 2). */
public record SiteId(UUID value) {
    public SiteId { Objects.requireNonNull(value, "value"); }
    public static SiteId parse(String raw) {
        return new SiteId(UUID.fromString(Objects.requireNonNull(raw).trim()));
    }
}
