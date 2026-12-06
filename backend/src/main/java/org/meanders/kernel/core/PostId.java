// REQ: REQ-09-014
// REQ: REQ-25-006
package org.meanders.kernel.core;

/** Positive XenForo post identifier (Part 25). */
public record PostId(long value) {
    public PostId {
        if (value < 1L) { throw new IllegalArgumentException("postId < 1"); }
    }
}
