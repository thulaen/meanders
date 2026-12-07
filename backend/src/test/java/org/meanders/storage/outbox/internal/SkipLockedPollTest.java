// REQ: REQ-25-009
package org.meanders.storage.outbox.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;

/** Unit tests for the SKIP LOCKED SQL builders. */
class SkipLockedPollTest {

    private static final String TABLE =
            "outbox.event_publication_app";
    private static final String COLS = "event_id, site_id,"
            + " aggregate_id, event_type, schema_version,"
            + " payload, occurred_at, attempts";

    @Test
    void buildsClaimQuery() {
        assertThat(SkipLockedPoll.claimSql(TABLE, 10))
                .isEqualTo("SELECT " + COLS + " FROM "
                        + TABLE + " WHERE published_at IS NULL"
                        + " ORDER BY occurred_at LIMIT 10"
                        + " FOR UPDATE SKIP LOCKED");
    }

    @Test
    void buildsMarkPublishedQuery() {
        assertThat(SkipLockedPoll.markPublishedSql(TABLE))
                .isEqualTo("UPDATE " + TABLE
                        + " SET published_at = ?"
                        + " WHERE event_id = ?");
    }

    @Test
    void buildsRecordAttemptQuery() {
        assertThat(SkipLockedPoll.recordAttemptSql(TABLE))
                .isEqualTo("UPDATE " + TABLE
                        + " SET attempts = attempts + 1"
                        + " WHERE event_id = ?");
    }

    @Test
    void buildsResubmitDueQuery() {
        assertThat(SkipLockedPoll.resubmitDueSql(TABLE, 5))
                .isEqualTo("SELECT " + COLS + " FROM "
                        + TABLE + " WHERE published_at IS NULL"
                        + " AND occurred_at <= ?"
                        + " ORDER BY occurred_at LIMIT 5"
                        + " FOR UPDATE SKIP LOCKED");
    }

    @Test
    void rejectsBadLimitsAndTables() {
        assertThat(new SkipLockedPoll()).isNotNull();
        assertThatThrownBy(
                () -> SkipLockedPoll.claimSql(TABLE, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> SkipLockedPoll.claimSql(TABLE, -3))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> SkipLockedPoll.resubmitDueSql(TABLE, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> SkipLockedPoll.claimSql("", 10))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SkipLockedPoll
                .claimSql("OUTBOX.APP", 10))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsInjectionAndTraversal() {
        assertThatThrownBy(() -> SkipLockedPoll
                .claimSql("t; DROP TABLE x", 10))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SkipLockedPoll
                .markPublishedSql(TABLE + "; DELETE"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SkipLockedPoll
                .recordAttemptSql("../evil"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SkipLockedPoll
                .resubmitDueSql("t\" OR \"1\"=\"1", 10))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
