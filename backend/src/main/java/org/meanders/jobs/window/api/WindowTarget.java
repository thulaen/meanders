// REQ: REQ-26-009
// REQ: REQ-26-011
package org.meanders.jobs.window.api;

/** Canonical heavy-window transition targets (Part 26). */
public enum WindowTarget {
    HEAVY_JVM("heavy_jvm"),
    HEAVY_NATIVE("heavy_native"),
    WEEKDAY_HEAVY_TEST("weekday_heavy_test"),
    WEEKEND_STATE("weekend_state"),
    WEEKEND_STAGE("weekend_stage");

    private final String wire;

    WindowTarget(String wire) {
        this.wire = wire;
    }

    /** Lowercase wire name stored in the transition row. */
    public String wire() {
        return wire;
    }

    /** True for the two in-place heavy worker swaps. */
    public boolean heavy() {
        return this == HEAVY_JVM || this == HEAVY_NATIVE;
    }

    /** Parses a wire name; unknown names throw. */
    public static WindowTarget fromWire(String wire) {
        for (WindowTarget target : values()) {
            if (target.wire.equals(wire)) {
                return target;
            }
        }
        throw new IllegalArgumentException(
                "unknown window target: " + wire);
    }
}
