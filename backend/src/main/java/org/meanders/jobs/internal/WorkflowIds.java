// REQ: REQ-26-017
// REQ: REQ-32-004
package org.meanders.jobs.internal;

import io.temporal.api.enums.v1.WorkflowIdReusePolicy;
import java.util.Objects;
import org.meanders.jobs.api.JobPayload;

/** Stable Temporal workflow ids and ContinueAsNew bounds. */
public final class WorkflowIds {

    /**
     * Gap 250: key-derived ids retry only a failed or
     * terminated run; a running duplicate is rejected.
     */
    public static final WorkflowIdReusePolicy
            WORKFLOW_ID_REUSE_POLICY =
            WorkflowIdReusePolicy
                    .WORKFLOW_ID_REUSE_POLICY_ALLOW_DUPLICATE_FAILED_ONLY;

    /** Creates a stateless helper (all behaviour static). */
    public WorkflowIds() {
    }

    /** Stable id for one job attempt (never random). */
    public static String workflowIdFor(
            String jobId, int runAttempt) {
        checkId(jobId);
        if (runAttempt < 0) {
            throw new IllegalArgumentException(
                    "runAttempt must be >= 0");
        }
        return "meanders/lease-job/" + jobId + "/"
                + runAttempt;
    }

    /** True once a batch or the history ceiling is hit. */
    public static boolean shouldContinueAsNew(
            int processedItems, int historyLength,
            int batchSize, int historyLimit) {
        if (processedItems < 0 || historyLength < 0) {
            throw new IllegalArgumentException(
                    "counts must be >= 0");
        }
        if (batchSize <= 0 || historyLimit <= 0) {
            throw new IllegalArgumentException(
                    "bounds must be > 0");
        }
        return processedItems >= batchSize
                || historyLength >= historyLimit;
    }

    /**
     * Builds the next-run payload at a ContinueAsNew cut.
     * Preserves the logical identity; the processed-item
     * cursor travels inside the payload JSON and is
     * advanced by the workflow implementation (B2), so
     * a cut never replays from scratch by accident.
     */
    public static JobPayload carryover(
            JobPayload payload, int processedItems) {
        Objects.requireNonNull(payload, "payload");
        if (processedItems < 0) {
            throw new IllegalArgumentException(
                    "processedItems must be >= 0");
        }
        return new JobPayload(payload.logicalName(),
                payload.schemaVersion(), payload.json());
    }

    private static void checkId(String jobId) {
        Objects.requireNonNull(jobId, "jobId");
        if (jobId.isBlank()) {
            throw new IllegalArgumentException(
                    "jobId must be non-blank");
        }
    }
}
