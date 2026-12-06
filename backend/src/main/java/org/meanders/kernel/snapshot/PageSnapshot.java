// REQ: REQ-25-003
// REQ: REQ-25-006
package org.meanders.kernel.snapshot;

import java.time.Instant;
import java.util.*;
import org.meanders.kernel.core.*;

/** Immutable page snapshot passed into pure Layer 4 engines (Gap 238). */
public record PageSnapshot(
        Identity identity, DerivationKey contentHash, Instant capturedAt,
        List<PostId> postIds, Map<String, Score> signals) {
    public static final int MAX_SIGNAL_KEY_LENGTH = 64;
    public PageSnapshot {
        Objects.requireNonNull(identity, "identity");
        Objects.requireNonNull(contentHash, "contentHash");
        Objects.requireNonNull(capturedAt, "capturedAt");
        postIds = List.copyOf(postIds);
        if (Set.copyOf(postIds).size() != postIds.size()) {
            throw new IllegalArgumentException("duplicate postId");
        }
        signals = Map.copyOf(SnapshotText.validateMap(
                signals, MAX_SIGNAL_KEY_LENGTH, "signals"));
    }
    public PageKey pageKey() { return identity.pageKey(); }
    public CanonicalUrl canonicalUrl() { return identity.canonicalUrl(); }
    public Optional<ThreadId> threadId() { return identity.threadId(); }
    public SchemaVersion schemaVersion() { return identity.schemaVersion(); }

    /** Page identity binding key, URL, optional thread, and schema version. */
    public record Identity(
            PageKey pageKey, CanonicalUrl canonicalUrl,
            Optional<ThreadId> threadId, SchemaVersion schemaVersion) {
        public Identity {
            Objects.requireNonNull(pageKey, "pageKey");
            Objects.requireNonNull(canonicalUrl, "canonicalUrl");
            Objects.requireNonNull(threadId, "threadId");
            Objects.requireNonNull(schemaVersion, "schemaVersion");
            if (pageKey.contentType() == ContentType.THREAD) {
                if (threadId.isEmpty()
                        || threadId.get().value() != pageKey.xenforoId()) {
                    throw new IllegalArgumentException("threadId mismatch");
                }
            } else if (threadId.isPresent()) {
                throw new IllegalArgumentException("unexpected threadId");
            }
        }
    }
}
