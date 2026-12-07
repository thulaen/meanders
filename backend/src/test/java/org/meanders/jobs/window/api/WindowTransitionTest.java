// REQ: REQ-26-009
// REQ: REQ-26-011
// REQ: REQ-34-017
package org.meanders.jobs.window.api;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;

/** Window lifecycle: matrix, recovery, leases, targets. */
class WindowTransitionTest {

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");
    private static final Instant LATER = NOW.plusSeconds(30);
    private static final WindowTarget TARGET =
            WindowTarget.HEAVY_JVM;

    @Test
    void beginDrainFromIdleCarriesTarget() {
        WindowTransition idle = new WindowTransition.IDLE(
                TARGET, NOW, "boot");
        Result<WindowTransition> res =
                WindowTransition.transition(idle,
                        new WindowEvent.BeginDrain(
                                WindowTarget.WEEKEND_STAGE,
                                LATER, "requested"));
        assertThat(res.valueOption()).contains(
                new WindowTransition.DRAINING(
                        WindowTarget.WEEKEND_STAGE, LATER,
                        "requested"));
    }

    @Test
    void heavySwapRoundTripKeepsNewTarget() {
        WindowTransition active =
                new WindowTransition.ACTIVE(TARGET, NOW,
                        "probes pass");
        Result<WindowTransition> swapping =
                WindowTransition.transition(active,
                        new WindowEvent.SwitchHeavy(
                                WindowTarget.HEAVY_NATIVE,
                                LATER, "swap to native"));
        assertThat(swapping.valueOption()).contains(
                new WindowTransition.SWITCHING_HEAVY(
                        WindowTarget.HEAVY_NATIVE, LATER,
                        "swap to native"));
        Result<WindowTransition> back =
                WindowTransition.transition(
                        swapping.orElseThrow(),
                        new WindowEvent.Activate(
                                LATER.plusSeconds(10),
                                "native probes pass"));
        assertThat(back.valueOption()).contains(
                new WindowTransition.ACTIVE(
                        WindowTarget.HEAVY_NATIVE,
                        LATER.plusSeconds(10),
                        "native probes pass"));
    }

    @Test
    void failedRecoversThroughLeavingToIdle() {
        WindowTransition failed =
                new WindowTransition.FAILED(TARGET, NOW,
                        "step failed", "step-timeout");
        Result<WindowTransition> leaving =
                WindowTransition.transition(failed,
                        new WindowEvent.Recover(LATER,
                                "reconciled"));
        assertThat(leaving.valueOption()).contains(
                new WindowTransition.LEAVING(TARGET,
                        LATER, "reconciled"));
        Result<WindowTransition> idle =
                WindowTransition.transition(
                        leaving.orElseThrow(),
                        new WindowEvent.Recover(
                                LATER.plusSeconds(10),
                                "leave done"));
        assertThat(idle.valueOption()).contains(
                new WindowTransition.IDLE(TARGET,
                        LATER.plusSeconds(10),
                        "leave done"));
    }

    @Test
    void activeCannotFailDirectly() {
        WindowTransition active =
                new WindowTransition.ACTIVE(TARGET, NOW,
                        "probes pass");
        Result<WindowTransition> res =
                WindowTransition.transition(active,
                        new WindowEvent.Fail("boom", LATER,
                                "steady state wobble"));
        assertThat(res.isErr()).isTrue();
        assertThat(res.errorOption().orElseThrow()
                .eventCode()).isEqualTo(ErrorCode.of(
                        "jobs.window.illegal"));
    }

    @Test
    void everyPairHasItsTableOutcome() {
        List<WindowTransition> states = states();
        List<WindowEvent> events = events();
        for (int s = 0; s < states.size(); s++) {
            for (int e = 0; e < events.size(); e++) {
                Result<WindowTransition> res =
                        WindowTransition.transition(
                                states.get(s),
                                events.get(e));
                assertThat(res.isOk())
                        .as("state %d event %d", s, e)
                        .isEqualTo(LEGAL[s][e]);
                if (!LEGAL[s][e]) {
                    assertThat(res.errorOption()
                            .orElseThrow().eventCode())
                            .isEqualTo(ErrorCode.of(
                                    "jobs.window.illegal"));
                }
            }
        }
    }

    private static final boolean[][] LEGAL = {
            {true, false, false, false, false, false,
                    false},
            {false, true, false, false, false, true,
                    false},
            {false, false, true, false, false, true,
                    false},
            {false, false, false, true, true, false,
                    false},
            {false, false, true, false, false, true,
                    false},
            {false, false, false, false, false, true,
                    true},
            {false, false, false, false, false, false,
                    true},
    };

    @Test
    void everyStateHasAnExitSoNoneIsTerminal() {
        List<WindowEvent> events = events();
        for (WindowTransition state : states()) {
            boolean exit = events.stream().anyMatch(
                    e -> WindowTransition.transition(
                            state, e).isOk());
            assertThat(exit)
                    .as(state.getClass().getSimpleName())
                    .isTrue();
        }
    }

    @Test
    void onlyDrainingBlocksNewLeases() {
        for (WindowTransition state : states()) {
            boolean expected = !(state
                    instanceof WindowTransition.DRAINING);
            assertThat(state.acceptsNewLeases())
                    .as(state.getClass().getSimpleName())
                    .isEqualTo(expected);
        }
    }

    @Test
    void wireNamesAreLowercaseAndRoundTrip() {
        assertThat(WindowTarget.HEAVY_JVM.wire())
                .isEqualTo("heavy_jvm");
        assertThat(WindowTarget.HEAVY_NATIVE.wire())
                .isEqualTo("heavy_native");
        assertThat(WindowTarget.WEEKDAY_HEAVY_TEST.wire())
                .isEqualTo("weekday_heavy_test");
        assertThat(WindowTarget.WEEKEND_STATE.wire())
                .isEqualTo("weekend_state");
        assertThat(WindowTarget.WEEKEND_STAGE.wire())
                .isEqualTo("weekend_stage");
        for (WindowTarget target : WindowTarget.values()) {
            assertThat(WindowTarget.fromWire(target.wire()))
                    .isEqualTo(target);
        }
        assertThat(WindowTarget.HEAVY_JVM.heavy()).isTrue();
        assertThat(WindowTarget.HEAVY_NATIVE.heavy())
                .isTrue();
        assertThat(WindowTarget.WEEKEND_STATE.heavy())
                .isFalse();
    }

    @Test
    void rejectsNonHeavyAndSameTargetSwap() {
        WindowTransition active =
                new WindowTransition.ACTIVE(TARGET, NOW,
                        "probes pass");
        assertThat(WindowTransition.transition(active,
                new WindowEvent.SwitchHeavy(
                        WindowTarget.WEEKEND_STATE, LATER,
                        "not a heavy swap")).isErr())
                .isTrue();
        assertThat(WindowTransition.transition(active,
                new WindowEvent.SwitchHeavy(TARGET, LATER,
                        "same target")).isErr()).isTrue();
    }

    private static List<WindowTransition> states() {
        return List.of(
                new WindowTransition.IDLE(TARGET, NOW,
                        "boot"),
                new WindowTransition.DRAINING(TARGET, NOW,
                        "drain"),
                new WindowTransition.ENTERING(TARGET, NOW,
                        "steps 1-3 done"),
                new WindowTransition.ACTIVE(TARGET, NOW,
                        "probes pass"),
                new WindowTransition.SWITCHING_HEAVY(
                        TARGET, NOW, "swap"),
                new WindowTransition.LEAVING(TARGET, NOW,
                        "window end"),
                new WindowTransition.FAILED(TARGET, NOW,
                        "step failed", "step-timeout"));
    }

    private static List<WindowEvent> events() {
        return List.of(
                new WindowEvent.BeginDrain(
                        WindowTarget.WEEKEND_STAGE, LATER,
                        "requested"),
                new WindowEvent.EnterWindow(LATER,
                        "steps 1-3 done"),
                new WindowEvent.Activate(LATER,
                        "probes pass"),
                new WindowEvent.SwitchHeavy(
                        WindowTarget.HEAVY_NATIVE, LATER,
                        "swap jvm to native"),
                new WindowEvent.LeaveWindow(LATER,
                        "window end"),
                new WindowEvent.Fail("step-timeout", LATER,
                        "step failed"),
                new WindowEvent.Recover(LATER,
                        "reconciled"));
    }
}
