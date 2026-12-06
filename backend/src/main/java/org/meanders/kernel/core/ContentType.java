// REQ: REQ-02-031
// REQ: REQ-09-014
// REQ: REQ-25-006
package org.meanders.kernel.core;

import java.util.*;

/** Page content namespace in the Gap 246 composite key (Part 2). */
public enum ContentType {
    THREAD("thread"), RESOURCE("resource"), EXTERNAL("external");
    private final String wireName;
    ContentType(String wireName) { this.wireName = wireName; }
    public String wireName() { return wireName; }
    public static ContentType fromWireName(String raw) {
        String norm = Objects.requireNonNull(raw).trim()
                .toLowerCase(Locale.ROOT);
        return Arrays.stream(values()).filter(t -> t.wireName.equals(norm))
                .findFirst().orElseThrow(() -> new IllegalArgumentException(
                        "unknown content type: " + raw));
    }
}
