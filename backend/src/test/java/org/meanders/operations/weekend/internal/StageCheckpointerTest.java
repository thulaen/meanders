// REQ: REQ-23-078
// REQ: REQ-23-079
// REQ: REQ-23-080
// REQ: REQ-23-094
// REQ: REQ-29-006
package org.meanders.operations.weekend.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;
import org.jspecify.annotations.NullUnmarked;
import org.meanders.operations.weekend.api.WeekendStage;

/** Checkpointer: order, resume, reset. */
class StageCheckpointerTest {

    @Test
    void freshCheckpointerResumesAtS1() {
        StageCheckpointer checkpointer =
                new StageCheckpointer();
        assertThat(checkpointer.resumeFrom())
                .contains(WeekendStage.S1);
        assertThat(checkpointer.finished()).isEmpty();
    }

    @Test
    void resumeSkipsFinishedStagesInOrder() {
        StageCheckpointer checkpointer =
                new StageCheckpointer();
        checkpointer.markDone(WeekendStage.S1);
        checkpointer.markDone(WeekendStage.S3A);
        assertThat(checkpointer.resumeFrom())
                .contains(WeekendStage.S2);
        assertThat(checkpointer
                .isDone(WeekendStage.S1)).isTrue();
        assertThat(checkpointer
                .isDone(WeekendStage.S2)).isFalse();
        assertThat(checkpointer.finished())
                .containsExactlyInAnyOrder(
                        WeekendStage.S1,
                        WeekendStage.S3A);
    }

    @Test
    void allDoneResumesEmpty() {
        StageCheckpointer checkpointer =
                new StageCheckpointer();
        for (WeekendStage stage
                : WeekendStage.values()) {
            checkpointer.markDone(stage);
        }
        assertThat(checkpointer.resumeFrom())
                .isEmpty();
    }

    @Test
    void resetClearsEveryCheckpoint() {
        StageCheckpointer checkpointer =
                new StageCheckpointer();
        checkpointer.markDone(WeekendStage.S1);
        checkpointer.reset();
        assertThat(checkpointer.resumeFrom())
                .contains(WeekendStage.S1);
        assertThat(checkpointer.finished()).isEmpty();
    }

    @Test
    @NullUnmarked
    void nullStagesAreRejected() {
        StageCheckpointer checkpointer =
                new StageCheckpointer();
        assertThatThrownBy(
                () -> checkpointer.markDone(null))
                .isInstanceOf(
                        NullPointerException.class);
        assertThatThrownBy(
                () -> checkpointer.isDone(null))
                .isInstanceOf(
                        NullPointerException.class);
    }
}
