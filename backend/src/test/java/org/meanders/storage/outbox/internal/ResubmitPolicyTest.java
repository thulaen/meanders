// REQ: REQ-25-009
// REQ: REQ-25-011
package org.meanders.storage.outbox.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import org.junit.jupiter.api.Test;

/** Unit tests for redelivery and exhaustion policy. */
class ResubmitPolicyTest {

    private static final Instant OCCURRED =
            Instant.parse("2026-12-07T00:00:00Z");
    private static final ResubmitPolicy POLICY =
            new ResubmitPolicy(3, 60);

    @Test
    void relaysFirstAttemptImmediately() {
        assertThat(POLICY.shouldRelay(
                OCCURRED, 0, false, OCCURRED)).isTrue();
    }

    @Test
    void waitsForResubmitDelay() {
        assertThat(POLICY.shouldRelay(
                OCCURRED, 1, false,
                OCCURRED.plusSeconds(30))).isFalse();
        assertThat(POLICY.shouldRelay(
                OCCURRED, 1, false,
                OCCURRED.plusSeconds(60))).isTrue();
        assertThat(POLICY.shouldRelay(
                OCCURRED, 2, false,
                OCCURRED.plusSeconds(3600))).isTrue();
    }

    @Test
    void neverRelaysPublishedRows() {
        assertThat(POLICY.shouldRelay(
                OCCURRED, 0, true, OCCURRED)).isFalse();
        assertThat(POLICY.shouldRelay(
                OCCURRED, 5, true,
                OCCURRED.plusSeconds(3600))).isFalse();
    }

    @Test
    void detectsExhaustion() {
        assertThat(POLICY.isExhausted(0)).isFalse();
        assertThat(POLICY.isExhausted(3)).isFalse();
        assertThat(POLICY.isExhausted(4)).isTrue();
        assertThat(POLICY.isExhausted(999)).isTrue();
    }

    @Test
    void validatesManualResubmitReason() {
        assertThat(ResubmitPolicy.requireReason("  fix  "))
                .isEqualTo("fix");
        assertThatThrownBy(
                () -> ResubmitPolicy.requireReason("   "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> ResubmitPolicy.requireReason(""))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBadPolicyBounds() {
        assertThatThrownBy(() -> new ResubmitPolicy(0, 60))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ResubmitPolicy(3, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ResubmitPolicy(3, -1))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
