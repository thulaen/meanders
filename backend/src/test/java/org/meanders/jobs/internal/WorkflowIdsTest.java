// REQ: REQ-26-017
// REQ: REQ-32-004
package org.meanders.jobs.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import io.temporal.api.enums.v1.WorkflowIdReusePolicy;
import org.junit.jupiter.api.Test;
import org.meanders.jobs.api.JobPayload;

/** Stable ids, ContinueAsNew bounds, and carryover. */
class WorkflowIdsTest {

    @Test
    void createsHelperAndExposesFailedOnlyReusePolicy() {
        assertThat(new WorkflowIds()).isNotNull();
        assertThat(WorkflowIds.WORKFLOW_ID_REUSE_POLICY)
                .isEqualTo(WorkflowIdReusePolicy
                        .WORKFLOW_ID_REUSE_POLICY_ALLOW_DUPLICATE_FAILED_ONLY);
    }

    @Test
    void workflowIdsAreStableAndAttemptScoped() {
        assertThat(WorkflowIds.workflowIdFor("job-1", 0))
                .isEqualTo(WorkflowIds.workflowIdFor("job-1", 0));
        assertThat(WorkflowIds.workflowIdFor("job-1", 1))
                .isNotEqualTo(
                        WorkflowIds.workflowIdFor("job-1", 0));
        assertThat(WorkflowIds.workflowIdFor("job-2", 0))
                .isNotEqualTo(
                        WorkflowIds.workflowIdFor("job-1", 0));
    }

    @Test
    void rejectsBlankJobIdAndNegativeAttempt() {
        assertThatThrownBy(
                () -> WorkflowIds.workflowIdFor("  ", 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> WorkflowIds.workflowIdFor("job-1", -1))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void continueAsNewAtBatchAndHistoryBoundaries() {
        assertThat(WorkflowIds.shouldContinueAsNew(
                0, 0, 500, 50000)).isFalse();
        assertThat(WorkflowIds.shouldContinueAsNew(
                499, 49999, 500, 50000)).isFalse();
        assertThat(WorkflowIds.shouldContinueAsNew(
                500, 0, 500, 50000)).isTrue();
        assertThat(WorkflowIds.shouldContinueAsNew(
                0, 50000, 500, 50000)).isTrue();
        assertThat(WorkflowIds.shouldContinueAsNew(
                1, 1, 1, 1)).isTrue();
        assertThat(WorkflowIds.shouldContinueAsNew(
                0, 0, 1, 1)).isFalse();
    }

    @Test
    void rejectsNegativeCountsAndNonPositiveBounds() {
        assertThatThrownBy(() -> WorkflowIds
                .shouldContinueAsNew(-1, 0, 500, 50000))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> WorkflowIds
                .shouldContinueAsNew(0, -1, 500, 50000))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> WorkflowIds
                .shouldContinueAsNew(0, 0, 0, 50000))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> WorkflowIds
                .shouldContinueAsNew(0, 0, 500, 0))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void carryoverKeepsLogicalIdentity() {
        JobPayload payload =
                new JobPayload("embed-batch", 2, "{\"n\":9}");
        JobPayload next =
                WorkflowIds.carryover(payload, 500);
        assertThat(next.logicalName())
                .isEqualTo("embed-batch");
        assertThat(next.schemaVersion()).isEqualTo(2);
        assertThat(next.json()).isEqualTo("{\"n\":9}");
        assertThatThrownBy(
                () -> WorkflowIds.carryover(payload, -1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThat(WorkflowIds.carryover(payload, 0)
                .logicalName()).isEqualTo("embed-batch");
    }
}
