// REQ: REQ-23-078
// REQ: REQ-29-006
// REQ: REQ-34-005
// REQ: REQ-34-017
package org.meanders.operations.weekend.api;

import java.util.Objects;

/**
 * Part 34 ceilings for the weekend runner. Names
 * cite resources.day_job_ceiling_gb and
 * resources.test_stage_ceiling_gb (never values).
 */
public record WeekendConfig(double dayJobCeilingGb,
        double testStageCeilingGb) {

    public WeekendConfig {
        if (!(dayJobCeilingGb > 0)) {
            throw new IllegalArgumentException(
                    "dayJobCeilingGb must be > 0");
        }
        if (!(testStageCeilingGb > 0)) {
            throw new IllegalArgumentException(
                    "testStageCeilingGb must be > 0");
        }
    }

    /**
     * Weekend runs every stage; a weekday run only
     * allows heavy S2/S3a/S3b stages (Gap 235).
     */
    public boolean onDemandAllowed(WeekendStage stage,
            boolean isWeekend) {
        Objects.requireNonNull(stage, "stage");
        return isWeekend || stage.weekdayOnDemand();
    }

    /** Estimate-gated run inside the stage ceiling. */
    public boolean onDemandAllowed(WeekendStage stage,
            boolean isWeekend, double estimateGb) {
        Objects.requireNonNull(stage, "stage");
        if (!(estimateGb >= 0.0)) {
            throw new IllegalArgumentException(
                    "estimateGb must be >= 0");
        }
        if (!onDemandAllowed(stage, isWeekend)) {
            return false;
        }
        return estimateGb <= stage.ceilingGb(this);
    }
}
