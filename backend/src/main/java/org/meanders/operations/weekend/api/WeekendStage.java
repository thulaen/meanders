// REQ: REQ-23-078
// REQ: REQ-23-079
// REQ: REQ-23-080
// REQ: REQ-23-094
// REQ: REQ-29-006
// REQ: REQ-34-005
// REQ: REQ-34-017
package org.meanders.operations.weekend.api;

import java.util.Objects;

/** Weekend suite stages S1 to S6 (Part 29). */
public enum WeekendStage {
    S1("s1"),
    S2("s2"),
    S3A("s3a"),
    S3B("s3b"),
    S4("s4"),
    S5("s5"),
    S6("s6");

    private final String wireName;

    WeekendStage(String wireName) {
        this.wireName = wireName;
    }

    public String wireName() {
        return wireName;
    }

    /** Heavy weekday on-demand stages (Gap 235). */
    public boolean weekdayOnDemand() {
        return this == S2 || this == S3A
                || this == S3B;
    }

    /** Part 34 ceiling for this stage via config. */
    public double ceilingGb(WeekendConfig config) {
        Objects.requireNonNull(config, "config");
        if (this == S1) {
            return config.dayJobCeilingGb();
        }
        return config.testStageCeilingGb();
    }

    public static WeekendStage fromWire(String wire) {
        Objects.requireNonNull(wire, "wire");
        for (WeekendStage stage : values()) {
            if (stage.wireName.equals(wire)) {
                return stage;
            }
        }
        throw new IllegalArgumentException(
                "Unknown weekend stage: " + wire);
    }
}
