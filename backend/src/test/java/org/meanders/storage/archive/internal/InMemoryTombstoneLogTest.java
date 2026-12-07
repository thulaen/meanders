// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.storage.archive.api.DeletionTombstone;

/** Unit tests for the in-memory tombstone log. */
class InMemoryTombstoneLogTest {

    private static final Instant FIRST =
            Instant.parse("2026-12-05T00:00:00Z");
    private static final Instant SECOND =
            Instant.parse("2026-12-06T00:00:00Z");
    private static final Instant THIRD =
            Instant.parse("2026-12-07T00:00:00Z");
    private static final SiteId SITE = new SiteId(
            UUID.fromString("22222222-2222-2222-2222-"
                    + "222222222222"));

    private static DeletionTombstone tombstone(
            String id, String contentId, Instant when) {
        return new DeletionTombstone(
                UUID.fromString(id), SITE, "post",
                contentId, when, "deleted " + contentId);
    }

    @Test
    void matchesDeletedAtOrBeforeInstant() throws Exception {
        InMemoryTombstoneLog log = new InMemoryTombstoneLog();
        log.record(tombstone(
                "11111111-1111-1111-1111-111111111111",
                "post-1", SECOND));
        assertThat(log.isDeleted(
                SITE, "post", "post-1", FIRST)).isFalse();
        assertThat(log.isDeleted(
                SITE, "post", "post-1", SECOND)).isTrue();
        assertThat(log.isDeleted(
                SITE, "post", "post-1", THIRD)).isTrue();
        assertThat(log.isDeleted(
                SITE, "post", "unknown", THIRD)).isFalse();
        assertThat(log.isDeleted(
                SITE, "page", "post-1", THIRD)).isFalse();
    }

    @Test
    void latestRecordReplacesEarlierMarker() throws Exception {
        InMemoryTombstoneLog log = new InMemoryTombstoneLog();
        log.record(tombstone(
                "11111111-1111-1111-1111-111111111111",
                "post-1", THIRD));
        log.record(tombstone(
                "33333333-3333-3333-3333-333333333333",
                "post-1", FIRST));
        assertThat(log.isDeleted(
                SITE, "post", "post-1", SECOND)).isTrue();
        assertThat(log.exportSince(FIRST)).hasSize(1);
    }

    @Test
    void exportsOrderedSinceInstant() throws Exception {
        InMemoryTombstoneLog log = new InMemoryTombstoneLog();
        log.record(tombstone(
                "33333333-3333-3333-3333-333333333333",
                "post-3", THIRD));
        log.record(tombstone(
                "11111111-1111-1111-1111-111111111111",
                "post-1", FIRST));
        log.record(tombstone(
                "22222222-2222-2222-2222-222222222222",
                "post-2", SECOND));
        List<DeletionTombstone> exported =
                log.exportSince(SECOND);
        assertThat(exported)
                .extracting(DeletionTombstone::contentId)
                .containsExactly("post-2", "post-3");
        assertThat(log.exportSince(THIRD.plusSeconds(1)))
                .isEmpty();
    }

    @Test
    void evictsEldestPastCapacity() throws Exception {
        InMemoryTombstoneLog log = new InMemoryTombstoneLog(2);
        log.record(tombstone(
                "11111111-1111-1111-1111-111111111111",
                "post-1", FIRST));
        log.record(tombstone(
                "22222222-2222-2222-2222-222222222222",
                "post-2", SECOND));
        log.record(tombstone(
                "33333333-3333-3333-3333-333333333333",
                "post-3", THIRD));
        assertThat(log.isDeleted(
                SITE, "post", "post-1", THIRD)).isFalse();
        assertThat(log.isDeleted(
                SITE, "post", "post-2", THIRD)).isTrue();
        assertThat(log.isDeleted(
                SITE, "post", "post-3", THIRD)).isTrue();
    }

    @Test
    void rejectsNonPositiveCapacity() {
        assertThatThrownBy(
                () -> new InMemoryTombstoneLog(0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new InMemoryTombstoneLog(-3))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
