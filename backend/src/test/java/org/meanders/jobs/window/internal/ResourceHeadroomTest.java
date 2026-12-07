// REQ: REQ-14-078
// REQ: REQ-34-005
package org.meanders.jobs.window.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;

/** Headroom boundary math and validation. */
class ResourceHeadroomTest {

    @Test
    void boundaryUsageIsStillOk() {
        ResourceHeadroom headroom =
                new ResourceHeadroom(1000L, 900L, 10.0);
        assertThat(headroom.capBytes()).isEqualTo(1000L);
        assertThat(headroom.usedBytes()).isEqualTo(900L);
        assertThat(headroom.headroomFloorPct())
                .isEqualTo(10.0);
        assertThat(headroom).isEqualTo(
                new ResourceHeadroom(1000L, 900L, 10.0));
        assertThat(headroom.hashCode()).isEqualTo(
                new ResourceHeadroom(1000L, 900L, 10.0)
                        .hashCode());
        assertThat(headroom.toString())
                .contains("1000");
        assertThat(headroom.headroomOk()).isTrue();
        assertThat(headroom.headroomBytes()).isEqualTo(0L);
    }

    @Test
    void oneBytePastTheFloorIsNotOk() {
        assertThat(new ResourceHeadroom(1000L, 901L, 10.0)
                .headroomOk()).isFalse();
        assertThat(new ResourceHeadroom(1000L, 901L, 10.0)
                .headroomBytes()).isEqualTo(-1L);
    }

    @Test
    void zeroFloorMeansCapIsTheLimit() {
        assertThat(new ResourceHeadroom(1000L, 1000L, 0.0)
                .headroomOk()).isTrue();
        assertThat(new ResourceHeadroom(1000L, 1001L, 0.0)
                .headroomOk()).isFalse();
    }

    @Test
    void fullFloorLeavesNoRoom() {
        assertThat(new ResourceHeadroom(1000L, 0L, 100.0)
                .headroomOk()).isTrue();
        assertThat(new ResourceHeadroom(1000L, 1L, 100.0)
                .headroomOk()).isFalse();
    }

    @Test
    void rejectsNonPositiveCapAndBadFloor() {
        assertThatThrownBy(
                () -> new ResourceHeadroom(0L, 0L, 10.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new ResourceHeadroom(1000L, -1L,
                        10.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new ResourceHeadroom(1000L, 0L,
                        -0.5))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new ResourceHeadroom(1000L, 0L,
                        100.5))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new ResourceHeadroom(1000L, 0L,
                        Double.NaN))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
