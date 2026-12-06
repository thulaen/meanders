// REQ: REQ-25-003
// REQ: REQ-25-006
package org.meanders.kernel.snapshot;

import java.time.Instant;
import java.util.*;
import org.meanders.kernel.core.*;

/** Immutable post snapshot passed into pure Layer 4 engines (Gap 238). */
public record PostSnapshot(
        SiteId siteId, ThreadId threadId, PostId postId,
        Body body, Visibility visibility) {
    public static final int MAX_TAG_LENGTH = 64;
    public PostSnapshot {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(threadId, "threadId");
        Objects.requireNonNull(postId, "postId");
        Objects.requireNonNull(body, "body");
        Objects.requireNonNull(visibility, "visibility");
    }

    /** Immutable post content metadata snapshot. */
    public record Body(
            DerivationKey contentHash, Instant capturedAt, int wordCount,
            Set<String> tags, SchemaVersion schemaVersion) {
        public Body {
            Objects.requireNonNull(contentHash, "contentHash");
            Objects.requireNonNull(capturedAt, "capturedAt");
            Objects.requireNonNull(schemaVersion, "schemaVersion");
            if (wordCount < 0) {
                throw new IllegalArgumentException("wordCount < 0");
            }
            tags = Set.copyOf(SnapshotText.validateTokens(
                    tags, MAX_TAG_LENGTH, "tags"));
        }
    }

    /** Immutable factual guest-visibility, tombstone, and language flags. */
    public record Visibility(
            boolean guestVisible, boolean tombstoned, String languageTag) {
        public Visibility {
            SnapshotText.requireLanguageTag(languageTag);
            if (tombstoned && guestVisible) {
                throw new IllegalArgumentException("tombstoned guestVisible");
            }
        }
    }
}
