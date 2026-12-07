// REQ: REQ-26-009
// REQ: REQ-26-011
package org.meanders.jobs.window.api;

import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;

/** Window lifecycle/event validation (blank/null/codes). */
class WindowTransitionValidationTest {

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");
    private static final Instant LATER = NOW.plusSeconds(30);
    private static final WindowTarget TARGET =
            WindowTarget.HEAVY_JVM;

    @Test
    @NullUnmarked
    void rejectsBlankReasonsAndCodes() {
        assertThatThrownBy(() -> new WindowTransition.IDLE(
                TARGET, NOW, "  "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowTransition
                .DRAINING(TARGET, NOW, ""))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowTransition
                .FAILED(TARGET, NOW, "r", "  "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent.Fail(
                "", LATER, "r"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent
                .BeginDrain(null, LATER, "r"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(
                () -> WindowTarget.fromWire("nope"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    @NullUnmarked
    void rejectsBlankReasonsOnRemainingShapes() {
        assertThatThrownBy(() -> new WindowTransition
                .ENTERING(TARGET, NOW, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowTransition
                .ACTIVE(TARGET, NOW, ""))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowTransition
                .SWITCHING_HEAVY(TARGET, NOW, "  "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowTransition
                .LEAVING(TARGET, NOW, ""))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent
                .EnterWindow(LATER, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent
                .Activate(LATER, ""))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent
                .SwitchHeavy(WindowTarget.HEAVY_NATIVE,
                        LATER, "  "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent
                .LeaveWindow(LATER, ""))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent
                .Recover(LATER, "  "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent
                .BeginDrain(WindowTarget.HEAVY_JVM, LATER,
                        " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new WindowEvent.Fail(
                "e", LATER, ""))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    @NullUnmarked
    void rejectsNullStateTimestamps() {
        assertThatThrownBy(() -> new WindowTransition
                .IDLE(TARGET, null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new WindowTransition
                .DRAINING(TARGET, null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new WindowTransition
                .ENTERING(TARGET, null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new WindowTransition
                .ACTIVE(TARGET, null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new WindowTransition
                .SWITCHING_HEAVY(TARGET, null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new WindowTransition
                .LEAVING(TARGET, null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new WindowTransition
                .FAILED(TARGET, null, "e", "x"))
                .isInstanceOf(NullPointerException.class);
    }

    @Test
    @NullUnmarked
    void rejectsNullEventTimestamps() {
        assertThatThrownBy(
                () -> new WindowEvent.BeginDrain(
                        WindowTarget.HEAVY_JVM, null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(
                () -> new WindowEvent.EnterWindow(null,
                        "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(
                () -> new WindowEvent.Activate(null,
                        "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new WindowEvent
                .SwitchHeavy(WindowTarget.HEAVY_NATIVE,
                        null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(
                () -> new WindowEvent.LeaveWindow(null,
                        "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new WindowEvent.Fail(
                "e", null, "x"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(
                () -> new WindowEvent.Recover(null,
                        "x"))
                .isInstanceOf(NullPointerException.class);
    }
}
