// REQ: REQ-26-009
// REQ: REQ-26-010
package org.meanders.jobs.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import org.junit.jupiter.api.Test;

/** Validation tests for the closed lease event set. */
class LeaseEventTest {

    private static final Instant WHEN =
            Instant.parse("2026-12-07T00:00:00Z");

    @Test
    void acceptsWellFormedEvents() {
        assertThat(new LeaseEvent.Claim("w", WHEN)).isNotNull();
        assertThat(new LeaseEvent.Heartbeat(WHEN)).isNotNull();
        assertThat(new LeaseEvent.Pause()).isNotNull();
        assertThat(new LeaseEvent.Resume()).isNotNull();
        assertThat(new LeaseEvent.Succeed()).isNotNull();
        assertThat(new LeaseEvent.Fail(true, true, "timeout"))
                .isNotNull();
        assertThat(new LeaseEvent.Block(WHEN)).isNotNull();
        assertThat(new LeaseEvent.Escalate(WHEN)).isNotNull();
        assertThat(new LeaseEvent.Die()).isNotNull();
    }

    @Test
    void rejectsBlankOwnersAndCodes() {
        assertThatThrownBy(
                () -> new LeaseEvent.Claim("  ", WHEN))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new LeaseEvent.Fail(
                        true, true, "   "))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
