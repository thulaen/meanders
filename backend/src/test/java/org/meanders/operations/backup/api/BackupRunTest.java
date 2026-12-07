// REQ: REQ-26-009
package org.meanders.operations.backup.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.List;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;

/** Backup lifecycle: full 5-state matrix. */
class BackupRunTest {

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");

    @Test
    void startFromIdleRunsWithAttemptPlusOne() {
        Result<BackupRun> res = BackupRun.transition(
                new BackupRun.IDLE(0),
                new BackupEvent.Start(NOW));
        assertThat(res.valueOption())
                .contains(new BackupRun.RUNNING(1));
        assertThat(new BackupEvent.Start(NOW))
                .isEqualTo(new BackupEvent.Start(NOW));
        assertThat(new BackupEvent.Start(NOW)
                .hashCode()).isEqualTo(
                        new BackupEvent.Start(NOW)
                                .hashCode());
        assertThat(new BackupEvent.Start(NOW)
                .toString()).contains("Start");
    }

    @Test
    void spentBudgetRefusesAnotherStart() {
        Result<BackupRun> res = BackupRun.transition(
                new BackupRun.IDLE(
                        BackupRun.MAX_ATTEMPTS),
                new BackupEvent.Start(NOW));
        assertThat(res.isErr()).isTrue();
        assertThat(res.errorOption().orElseThrow()
                .eventCode()).isEqualTo(ErrorCode.of(
                        "operations.backup.busy"));
    }

    @Test
    void happyPathReachesDone() {
        BackupRun running = BackupRun.transition(
                new BackupRun.IDLE(0),
                new BackupEvent.Start(NOW))
                .orElseThrow();
        BackupRun verifying = BackupRun.transition(
                running, new BackupEvent.VerifyOk(NOW))
                .orElseThrow();
        assertThat(verifying).isEqualTo(
                new BackupRun.VERIFYING(1));
        BackupRun done = BackupRun.transition(
                verifying, new BackupEvent.Finish(NOW))
                .orElseThrow();
        assertThat(done).isEqualTo(
                new BackupRun.DONE(1));
    }

    @Test
    void verifyFailAndFailReachFailed() {
        Result<BackupRun> failed = BackupRun
                .transition(new BackupRun.RUNNING(1),
                        new BackupEvent.VerifyFail(
                                "checksum", NOW));
        assertThat(failed.isOk()).isTrue();
        assertThat(failed.orElseThrow())
                .isInstanceOf(BackupRun.FAILED.class);
        Result<BackupRun> failedDirect = BackupRun
                .transition(new BackupRun.RUNNING(1),
                        new BackupEvent.Fail("io", NOW));
        assertThat(failedDirect.valueOption())
                .contains(new BackupRun.FAILED(1,
                        "io"));
        Result<BackupRun> failedVerifying = BackupRun
                .transition(new BackupRun.VERIFYING(1),
                        new BackupEvent.Fail("io", NOW));
        assertThat(failedVerifying.valueOption())
                .contains(new BackupRun.FAILED(1,
                        "io"));
    }

    @Test
    void terminalStatesReturnToIdleOnStart() {
        assertThat(BackupRun.transition(
                new BackupRun.DONE(2),
                new BackupEvent.Start(NOW))
                .valueOption()).contains(
                        new BackupRun.IDLE(0));
        assertThat(BackupRun.transition(
                new BackupRun.FAILED(2, "io"),
                new BackupEvent.Start(NOW))
                .valueOption()).contains(
                        new BackupRun.IDLE(0));
    }

    @Test
    void terminalStatesRejectWorkEvents() {
        BackupRun done = new BackupRun.DONE(1);
        BackupRun failed =
                new BackupRun.FAILED(1, "io");
        for (BackupRun terminal
                : List.of(done, failed)) {
            for (BackupEvent event : List.of(
                    new BackupEvent.VerifyOk(NOW),
                    new BackupEvent.VerifyFail("r",
                            NOW),
                    new BackupEvent.Finish(NOW),
                    new BackupEvent.Fail("io", NOW))) {
                assertThat(BackupRun.transition(
                        terminal, event).isErr())
                        .as(terminal + " " + event)
                        .isTrue();
            }
        }
    }

    @Test
    void everyPairHasItsTableOutcome() {
        List<BackupRun> states = states();
        List<BackupEvent> events = events();
        for (int s = 0; s < states.size(); s++) {
            for (int e = 0; e < events.size();
                    e++) {
                Result<BackupRun> res =
                        BackupRun.transition(
                                states.get(s),
                                events.get(e));
                assertThat(res.isOk())
                        .as("state %d event %d", s, e)
                        .isEqualTo(LEGAL[s][e]);
                if (!LEGAL[s][e]) {
                    assertThat(res.errorOption()
                            .orElseThrow().eventCode())
                            .isEqualTo(ErrorCode.of(
                                    "operations.backup"
                                            + ".illegal"));
                }
            }
        }
    }

    private static final boolean[][] LEGAL = {
            {true, false, false, false, false},
            {false, true, true, false, true},
            {false, false, true, true, true},
            {true, false, false, false, false},
            {true, false, false, false, false},
    };

    @Test
    @NullUnmarked
    void statesRejectInvalidConstruction() {
        assertThatThrownBy(
                () -> new BackupRun.IDLE(-1))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.FAILED(0, " "))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.FAILED(0, null))
                .isInstanceOf(
                        NullPointerException.class);
        assertThatThrownBy(
                () -> new BackupEvent.Start(null))
                .isInstanceOf(
                        NullPointerException.class);
        assertThatThrownBy(() -> BackupRun
                .transition(null,
                        new BackupEvent.Start(NOW)))
                .isInstanceOf(
                        NullPointerException.class);
        assertThatThrownBy(() -> BackupRun
                .transition(new BackupRun.IDLE(0),
                        null))
                .isInstanceOf(
                        NullPointerException.class);
    }

    @Test
    void allStatesRejectNegativeAttempts() {
        assertThatThrownBy(
                () -> new BackupRun.RUNNING(-1))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.VERIFYING(-1))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.DONE(-1))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.FAILED(-1, "e"))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupEvent.VerifyFail("",
                        NOW))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupEvent.Fail(" ", NOW))
                .isInstanceOf(
                        IllegalArgumentException.class);
    }

    @Test
    void allStatesRejectAttemptsOverBudget() {
        int over = BackupRun.MAX_ATTEMPTS + 1;
        assertThatThrownBy(
                () -> new BackupRun.IDLE(over))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.RUNNING(over))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.VERIFYING(over))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.DONE(over))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.FAILED(over, "e"))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new BackupRun.IDLE(
                        Integer.MAX_VALUE))
                .isInstanceOf(
                        IllegalArgumentException.class);
    }

    private static List<BackupRun> states() {
        return List.of(new BackupRun.IDLE(0),
                new BackupRun.RUNNING(1),
                new BackupRun.VERIFYING(1),
                new BackupRun.DONE(1),
                new BackupRun.FAILED(1, "io"));
    }

    private static List<BackupEvent> events() {
        return List.of(new BackupEvent.Start(NOW),
                new BackupEvent.VerifyOk(NOW),
                new BackupEvent.VerifyFail("r", NOW),
                new BackupEvent.Finish(NOW),
                new BackupEvent.Fail("io", NOW));
    }
}
