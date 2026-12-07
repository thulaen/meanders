// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;

/** Unit tests for the DeletionTombstone record. */
class DeletionTombstoneTest {

    private static final Instant WHEN =
            Instant.parse("2026-12-07T00:00:00Z");

    private static DeletionTombstone valid() {
        return new DeletionTombstone(
                UUID.fromString(
                        "11111111-1111-1111-1111-"
                                + "111111111111"),
                new SiteId(UUID.fromString(
                        "22222222-2222-2222-2222-"
                                + "222222222222")),
                "post",
                "post-7",
                WHEN,
                "owner deleted post-7");
    }

    @Test
    void acceptsValidTombstone() {
        DeletionTombstone tombstone = valid();
        assertThat(tombstone.contentType())
                .isEqualTo("post");
        assertThat(tombstone.contentId())
                .isEqualTo("post-7");
        assertThat(tombstone.deletedAt()).isEqualTo(WHEN);
    }

    @Test
    void rejectsBlankTextFields() {
        assertThatThrownBy(() -> new DeletionTombstone(
                valid().tombstoneId(), valid().siteId(),
                " ", valid().contentId(),
                WHEN, valid().reason()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DeletionTombstone(
                valid().tombstoneId(), valid().siteId(),
                valid().contentType(), " ",
                WHEN, valid().reason()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DeletionTombstone(
                valid().tombstoneId(), valid().siteId(),
                valid().contentType(),
                valid().contentId(), WHEN, " "))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
