// REQ: REQ-26-009
// REQ: REQ-26-010
package org.meanders.jobs.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;

/** Legal, illegal, and deadline transitions of LeaseJob. */
class LeaseJobTest {

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");
    private static final Instant LATER = NOW.plusSeconds(60);
    private static final SiteId SITE = new SiteId(UUID.fromString(
            "11111111-1111-1111-1111-111111111111"));

    @Test
    void claimQueuedCreatesLeasedWithZeroToken() {
        LeaseJob.QUEUED queued =
                new LeaseJob.QUEUED("j", SITE, 0);
        Result<LeaseJob> res = LeaseJob.transition(queued,
                new LeaseEvent.Claim("w", LATER));
        assertThat(res.valueOption()).contains(
                new LeaseJob.LEASED("j", SITE, 0L, "w",
                        LATER, 0));
    }

    @Test
    void heartbeatExtendsLeasedExpiry() {
        Instant extended = LATER.plusSeconds(60);
        LeaseJob.LEASED leased = leased();
        Result<LeaseJob> res = LeaseJob.transition(leased,
                new LeaseEvent.Heartbeat(extended));
        assertThat(res.valueOption()).contains(new LeaseJob.LEASED(
                "j", SITE, 1L, "w", extended, 0));
    }

    @Test
    void pauseAndBoundaryReachPaused() {
        Result<LeaseJob> pausing = LeaseJob.transition(
                leased(), new LeaseEvent.Pause());
        assertThat(pausing.valueOption()).contains(
                new LeaseJob.PAUSING("j", SITE, 1L, "w",
                        LATER, 0));
        Result<LeaseJob> paused = LeaseJob.transition(
                pausing.orElseThrow(), new LeaseEvent.Pause());
        assertThat(paused.valueOption())
                .contains(new LeaseJob.PAUSED("j", SITE, 0));
    }

    @Test
    void resumePausedRequeuesWithoutNewAttempt() {
        LeaseJob.PAUSED paused =
                new LeaseJob.PAUSED("j", SITE, 2);
        Result<LeaseJob> res = LeaseJob.transition(paused,
                new LeaseEvent.Resume());
        assertThat(res.valueOption())
                .contains(new LeaseJob.QUEUED("j", SITE, 2));
    }

    @Test
    void succeedFromLeasedAndPausing() {
        assertThat(LeaseJob.transition(leased(),
                new LeaseEvent.Succeed()).valueOption())
                .contains(new LeaseJob.SUCCEEDED("j", SITE, 0));
        assertThat(LeaseJob.transition(pausing(),
                new LeaseEvent.Succeed()).valueOption())
                .contains(new LeaseJob.SUCCEEDED("j", SITE, 0));
    }

    @Test
    void nonRetryableFailCarriesErrorCode() {
        LeaseJob.FAILED expected =
                new LeaseJob.FAILED("j", SITE, "boom", 0);
        assertThat(LeaseJob.transition(leased(),
                new LeaseEvent.Fail(false, false, "boom"))
                .valueOption()).contains(expected);
        assertThat(LeaseJob.transition(pausing(),
                new LeaseEvent.Fail(false, true, "boom"))
                .valueOption()).contains(expected);
    }

    @Test
    void retryableFailWithBudgetRequeuesAndCountsAttempt() {
        LeaseJob.QUEUED expected =
                new LeaseJob.QUEUED("j", SITE, 1);
        assertThat(LeaseJob.transition(leased(),
                new LeaseEvent.Fail(true, true, "timeout"))
                .valueOption()).contains(expected);
        assertThat(LeaseJob.transition(pausing(),
                new LeaseEvent.Fail(true, true, "timeout"))
                .valueOption()).contains(expected);
    }

    @Test
    void spentBudgetFailReachesDeadAndCountsAttempt() {
        LeaseJob.DEAD expected =
                new LeaseJob.DEAD("j", SITE, 1);
        assertThat(LeaseJob.transition(leased(),
                new LeaseEvent.Fail(true, false, "poison"))
                .valueOption()).contains(expected);
        assertThat(LeaseJob.transition(pausing(),
                new LeaseEvent.Fail(true, false, "poison"))
                .valueOption()).contains(expected);
    }

    @Test
    void blockAndResumeOnPrerequisiteMet() {
        Result<LeaseJob> blocked = LeaseJob.transition(
                leased(), new LeaseEvent.Block(LATER));
        assertThat(blocked.valueOption()).contains(
                new LeaseJob.BLOCKED("j", SITE, LATER, 0));
        assertThat(LeaseJob.transition(blocked.orElseThrow(),
                new LeaseEvent.Resume()).valueOption())
                .contains(new LeaseJob.QUEUED("j", SITE, 0));
    }

    @Test
    void escalatePastDeadlineFailsWithIncidentCode() {
        LeaseJob.BLOCKED blocked =
                new LeaseJob.BLOCKED("j", SITE, NOW, 0);
        Result<LeaseJob> res = LeaseJob.transition(blocked,
                new LeaseEvent.Escalate(LATER));
        assertThat(res.valueOption()).contains(
                new LeaseJob.FAILED("j", SITE,
                        LeaseJob.ESCALATION_CODE, 0));
    }

    @Test
    void escalateOnDeadlineFailsToo() {
        LeaseJob.BLOCKED blocked =
                new LeaseJob.BLOCKED("j", SITE, NOW, 0);
        assertThat(LeaseJob.transition(blocked,
                new LeaseEvent.Escalate(NOW)).valueOption())
                .contains(new LeaseJob.FAILED("j", SITE,
                        LeaseJob.ESCALATION_CODE, 0));
    }

    @Test
    void escalateBeforeDeadlineKeepsBlocked() {
        LeaseJob.BLOCKED blocked =
                new LeaseJob.BLOCKED("j", SITE, LATER, 0);
        assertThat(LeaseJob.transition(blocked,
                new LeaseEvent.Escalate(NOW)).valueOption())
                .contains(blocked);
    }

    @Test
    void dieFromLeasedAndPausing() {
        assertThat(LeaseJob.transition(leased(),
                new LeaseEvent.Die()).valueOption())
                .contains(new LeaseJob.DEAD("j", SITE, 0));
        assertThat(LeaseJob.transition(pausing(),
                new LeaseEvent.Die()).valueOption())
                .contains(new LeaseJob.DEAD("j", SITE, 0));
    }

    @Test
    void everyPairHasItsTableOutcome() {
        Instant deadline = NOW.plusSeconds(300);
        List<LeaseJob> jobs = states(deadline);
        List<LeaseEvent> events = events(deadline);
        for (int s = 0; s < jobs.size(); s++) {
            for (int e = 0; e < events.size(); e++) {
                Result<LeaseJob> res = LeaseJob.transition(
                        jobs.get(s), events.get(e));
                assertThat(res.isOk())
                        .as("state %d event %d", s, e)
                        .isEqualTo(LEGAL[s][e]);
                if (!LEGAL[s][e]) {
                    assertThat(res.errorOption().orElseThrow()
                            .eventCode()).isEqualTo(ErrorCode.of(
                                    "jobs.lease.illegal"));
                }
            }
        }
    }

    private static final boolean[][] LEGAL = {
            {true, false, false, false, false, false, false,
                    false, false, false, false, false, false},
            {false, true, true, false, true, true, true, true,
                    true, true, false, false, true},
            {false, true, true, false, true, true, true, true,
                    true, false, false, false, true},
            {false, false, false, true, false, false, false,
                    false, false, false, false, false, false},
            {false, false, false, false, false, false, false,
                    false, false, false, false, false, false},
            {false, false, false, false, false, false, false,
                    false, false, false, false, false, false},
            {false, false, false, true, false, false, false,
                    false, false, false, true, true, false},
            {false, false, false, false, false, false, false,
                    false, false, false, false, false, false},
    };

    @Test
    void rejectsBlankIdsAndNegativeCounters() {
        assertThatThrownBy(
                () -> new LeaseJob.QUEUED("  ", SITE, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new LeaseJob.QUEUED("j", SITE, -1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.LEASED("j",
                SITE, -1L, "w", LATER, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.LEASED("j",
                SITE, 0L, "  ", LATER, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.PAUSING("j",
                SITE, 0L, "w", LATER, -2))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new LeaseJob.PAUSED("j", SITE, -1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.SUCCEEDED(
                " ", SITE, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.FAILED("j",
                SITE, "  ", 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.FAILED("  ",
                SITE, "e", 0))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBlankOwnersTokensAndJobIds() {
        assertThatThrownBy(() -> new LeaseJob.PAUSING("j",
                SITE, 0L, "  ", LATER, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.PAUSING("j",
                SITE, -1L, "w", LATER, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.LEASED("  ",
                SITE, 1L, "w", LATER, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new LeaseJob.BLOCKED("j",
                SITE, LATER, -1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new LeaseJob.DEAD("", SITE, 0))
                .isInstanceOf(IllegalArgumentException.class);
    }

    private static LeaseJob.LEASED leased() {
        return new LeaseJob.LEASED("j", SITE, 1L, "w",
                LATER, 0);
    }

    private static LeaseJob.PAUSING pausing() {
        return new LeaseJob.PAUSING("j", SITE, 1L, "w",
                LATER, 0);
    }

    private static List<LeaseJob> states(Instant deadline) {
        return List.of(
                new LeaseJob.QUEUED("j", SITE, 0),
                leased(),
                pausing(),
                new LeaseJob.PAUSED("j", SITE, 1),
                new LeaseJob.SUCCEEDED("j", SITE, 1),
                new LeaseJob.FAILED("j", SITE, "e", 1),
                new LeaseJob.BLOCKED("j", SITE, deadline, 1),
                new LeaseJob.DEAD("j", SITE, 1));
    }

    private static List<LeaseEvent> events(Instant deadline) {
        return List.of(
                new LeaseEvent.Claim("w", LATER),
                new LeaseEvent.Heartbeat(LATER),
                new LeaseEvent.Pause(),
                new LeaseEvent.Resume(),
                new LeaseEvent.Succeed(),
                new LeaseEvent.Fail(false, false, "e"),
                new LeaseEvent.Fail(false, true, "e"),
                new LeaseEvent.Fail(true, true, "e"),
                new LeaseEvent.Fail(true, false, "e"),
                new LeaseEvent.Block(deadline),
                new LeaseEvent.Escalate(
                        deadline.minusSeconds(1)),
                new LeaseEvent.Escalate(
                        deadline.plusSeconds(1)),
                new LeaseEvent.Die());
    }
}
