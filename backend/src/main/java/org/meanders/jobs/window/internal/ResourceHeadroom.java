// REQ: REQ-14-078
// REQ: REQ-34-005
package org.meanders.jobs.window.internal;

/**
 * Headroom view of one memory cap (Part 14, ADR-0087). The
 * floor is a percent of the cap kept in reserve; usage may
 * touch but never exceed the cap minus the floor.
 */
public record ResourceHeadroom(long capBytes,
        long usedBytes, double headroomFloorPct) {

    public ResourceHeadroom {
        if (capBytes <= 0) {
            throw new IllegalArgumentException(
                    "capBytes must be > 0");
        }
        if (usedBytes < 0) {
            throw new IllegalArgumentException(
                    "usedBytes must be >= 0");
        }
        if (!(headroomFloorPct >= 0.0)
                || headroomFloorPct > 100.0) {
            throw new IllegalArgumentException(
                    "headroomFloorPct must be 0..100");
        }
    }

    /**
     * True while usage fits inside cap minus the floor:
     * usedBytes <= capBytes * (1 - floorPct / 100).
     */
    public boolean headroomOk() {
        return usedBytes <= limitBytes();
    }

    /** Bytes still usable before the floor is hit. */
    public long headroomBytes() {
        return limitBytes() - usedBytes;
    }

    private long limitBytes() {
        return (long) (capBytes
                * (1.0 - headroomFloorPct / 100.0));
    }
}
