// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.storage.archive.api.DeletionTombstone;

/** Unit tests for the tombstone replay verifier. */
class TombstoneReplayVerifierTest {

    private static final Instant DELETED =
            Instant.parse("2026-12-06T00:00:00Z");
    private static final SiteId SITE = new SiteId(
            UUID.fromString("22222222-2222-2222-2222-"
                    + "222222222222"));

    private static Map<String, String> row(
            String site, String type, String id) {
        return Map.of("site_id", site, "content_type",
                type, "content_id", id);
    }

    private static DeletionTombstone tombstone(
            String contentId, Instant when) {
        return new DeletionTombstone(
                UUID.randomUUID(), SITE, "post",
                contentId, when, "deleted");
    }

    @Test
    void constructsStatelessHelper() {
        assertThat(new TombstoneReplayVerifier()).isNotNull();
    }

    @Test
    void filterExportDropsTombstonedRows() {
        String site = SITE.value().toString();
        List<Map<String, String>> rows = List.of(
                row(site, "post", "post-1"),
                row(site, "post", "post-2"),
                row(site, "post", "post-3"));
        List<DeletionTombstone> tombstones = List.of(
                tombstone("post-2", DELETED));
        List<Map<String, String>> kept =
                TombstoneReplayVerifier.filterExport(
                        rows, tombstones, DELETED);
        assertThat(kept).containsExactly(
                row(site, "post", "post-1"),
                row(site, "post", "post-3"));
    }

    @Test
    void boundaryDeletedAtEqualsAtIsFiltered() {
        String site = SITE.value().toString();
        List<Map<String, String>> rows = List.of(
                row(site, "post", "post-1"));
        List<DeletionTombstone> tombstones = List.of(
                tombstone("post-1", DELETED));
        assertThat(TombstoneReplayVerifier.filterExport(
                rows, tombstones,
                DELETED.minusSeconds(1))).hasSize(1);
        assertThat(TombstoneReplayVerifier.filterExport(
                rows, tombstones, DELETED)).isEmpty();
    }

    @Test
    void unknownContentPassesFilter() {
        String site = SITE.value().toString();
        List<Map<String, String>> rows = List.of(
                row(site, "post", "post-9"),
                row("other-site", "post", "post-1"),
                row(site, "page", "post-1"));
        List<DeletionTombstone> tombstones = List.of(
                tombstone("post-1", DELETED));
        assertThat(TombstoneReplayVerifier.filterExport(
                rows, tombstones, DELETED)).hasSize(3);
    }

    @Test
    void verifyRestoredListsLeaks() {
        String site = SITE.value().toString();
        List<Map<String, String>> rows = List.of(
                row(site, "post", "post-1"),
                row(site, "post", "post-2"));
        List<DeletionTombstone> tombstones = List.of(
                tombstone("post-2", DELETED));
        assertThat(TombstoneReplayVerifier.verifyRestored(
                rows, tombstones, DELETED))
                .containsExactly(
                        row(site, "post", "post-2"));
        List<Map<String, String>> clean =
                TombstoneReplayVerifier.filterExport(
                        rows, tombstones, DELETED);
        assertThat(TombstoneReplayVerifier.verifyRestored(
                clean, tombstones, DELETED)).isEmpty();
    }
}
