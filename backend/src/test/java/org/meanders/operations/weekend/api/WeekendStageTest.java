// REQ: REQ-23-078
// REQ: REQ-23-079
// REQ: REQ-23-080
// REQ: REQ-23-094
// REQ: REQ-29-006
// REQ: REQ-34-005
// REQ: REQ-34-017
package org.meanders.operations.weekend.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;

/** Weekend stages: wire names, ceilings, demand. */
class WeekendStageTest {

    private static final WeekendConfig CONFIG =
            new WeekendConfig(2.0, 8.0);

    @Test
    void wireNamesAreLowercaseAndRoundTrip() {
        assertThat(WeekendStage.S1.wireName())
                .isEqualTo("s1");
        assertThat(WeekendStage.S3A.wireName())
                .isEqualTo("s3a");
        assertThat(WeekendStage.S3B.wireName())
                .isEqualTo("s3b");
        assertThat(WeekendStage.S6.wireName())
                .isEqualTo("s6");
        for (WeekendStage stage
                : WeekendStage.values()) {
            assertThat(
                    WeekendStage.fromWire(
                            stage.wireName()))
                    .isEqualTo(stage);
        }
    }

    @Test
    @NullUnmarked
    void unknownWireNameIsRejected() {
        assertThatThrownBy(
                () -> WeekendStage.fromWire("s7"))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> WeekendStage.fromWire(null))
                .isInstanceOf(
                        NullPointerException.class);
    }

    @Test
    @NullUnmarked
    void ceilingsAreAsymmetricByStage() {
        assertThat(WeekendStage.S1.ceilingGb(CONFIG))
                .isEqualTo(2.0);
        assertThat(WeekendStage.S2.ceilingGb(CONFIG))
                .isEqualTo(8.0);
        assertThat(WeekendStage.S6.ceilingGb(CONFIG))
                .isEqualTo(8.0);
        assertThatThrownBy(
                () -> WeekendStage.S1.ceilingGb(null))
                .isInstanceOf(
                        NullPointerException.class);
    }

    @Test
    void weekendAllowsEveryStageOnDemand() {
        for (WeekendStage stage
                : WeekendStage.values()) {
            assertThat(CONFIG.onDemandAllowed(stage,
                    true)).as(stage.name()).isTrue();
        }
    }

    @Test
    void weekdayAllowsOnlyHeavyStages() {
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S2, false)).isTrue();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S3A, false)).isTrue();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S3B, false)).isTrue();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S1, false)).isFalse();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S4, false)).isFalse();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S5, false)).isFalse();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S6, false)).isFalse();
    }

    @Test
    void weekdayHeavyStagesRespectTestCeiling() {
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S2, false, 8.0)).isTrue();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S2, false, 8.1))
                .isFalse();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S4, false, 1.0))
                .isFalse();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S6, true, 100.0))
                .isFalse();
        assertThat(CONFIG.onDemandAllowed(
                WeekendStage.S6, true, 8.0)).isTrue();
    }

    @Test
    void onDemandEstimatesRejectJunk() {
        WeekendConfig config = new WeekendConfig(2.0, 8.0);
        assertThatThrownBy(() -> config.onDemandAllowed(
                WeekendStage.S2, false,
                Double.NaN))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(() -> config.onDemandAllowed(
                WeekendStage.S2, false, -1.0))
                .isInstanceOf(
                        IllegalArgumentException.class);
    }

    @Test
    @NullUnmarked
    void ceilingsMustBePositive() {
        assertThatThrownBy(
                () -> new WeekendConfig(0.0, 8.0))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new WeekendConfig(2.0, -1.0))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> CONFIG.onDemandAllowed(null,
                        true))
                .isInstanceOf(
                        NullPointerException.class);
    }
}
