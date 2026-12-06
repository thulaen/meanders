// REQ: REQ-15-113
// REQ: REQ-15-117
// REQ: REQ-25-001
package org.meanders.kernel;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.DoubleRange;
import org.junit.jupiter.api.Test;

/** Unit and property tests for canonical ADR-0069 kernel exemplars. */
class ExemplarTest {

    @Test
    void exemplarScoreAcceptsUnitIntervalBoundariesAndCompares() {
        ExemplarScore zero = new ExemplarScore(0.0);
        ExemplarScore mid = new ExemplarScore(0.5);
        ExemplarScore one = new ExemplarScore(1.0);
        assertThat(zero.value()).isEqualTo(0.0);
        assertThat(one.value()).isEqualTo(1.0);
        assertThat(mid.meets(zero)).isTrue();
        assertThat(mid.meets(mid)).isTrue();
        assertThat(mid.meets(one)).isFalse();
    }

    @Test
    void exemplarScoreRejectsOutOfRangeAndNonFiniteValues() {
        assertThatThrownBy(() -> new ExemplarScore(-0.0001))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ExemplarScore(1.0001))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ExemplarScore(Double.NaN))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ExemplarScore(Double.POSITIVE_INFINITY))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void exemplarDecisionFormatsExhaustivelyAndRejectsInvalidInputs() {
        ExemplarDecision ok =
                new ExemplarDecision.Accepted(new ExemplarScore(0.9));
        ExemplarDecision no = new ExemplarDecision.Rejected("below floor");
        assertThat(ExemplarDecision.format(ok)).isEqualTo("ACCEPTED:0.9");
        assertThat(ExemplarDecision.format(no))
                .isEqualTo("REJECTED:below floor");
        assertThatThrownBy(() -> new ExemplarDecision.Rejected("   "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ExemplarDecision.Rejected(""))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Property
    void anyUnitIntervalScoreIsReflexiveAndBounded(
            @ForAll @DoubleRange(min = 0.0, max = 1.0) double v) {
        ExemplarScore score = new ExemplarScore(v);
        assertThat(score.meets(score)).isTrue();
        assertThat(score.meets(new ExemplarScore(0.0))).isTrue();
        assertThat(new ExemplarScore(1.0).meets(score)).isTrue();
    }
}
