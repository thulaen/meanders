// REQ: REQ-25-006
package org.meanders.kernel.core;

/** Positive XenForo thread identifier (Part 25). */
public record ThreadId(long value) {
    public ThreadId {
        if (value < 1L) { throw new IllegalArgumentException("threadId < 1"); }
    }
}
