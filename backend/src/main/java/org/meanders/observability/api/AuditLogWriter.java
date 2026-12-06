// REQ: REQ-30-006
package org.meanders.observability.api;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.Objects;
import java.util.UUID;
import java.util.regex.Pattern;

/** Append-only audit_log writer SPI — zero update/delete ops (Part 30). */
public interface AuditLogWriter {

    String GENESIS_HASH = "0".repeat(64);
    Pattern HEX64 = Pattern.compile("[0-9a-f]{64}");

    /** Constant-time check against {@link #GENESIS_HASH}. */
    static boolean isGenesisHash(String hash) {
        return MessageDigest.isEqual(
                GENESIS_HASH.getBytes(StandardCharsets.UTF_8),
                Objects.requireNonNull(hash, "hash")
                        .getBytes(StandardCharsets.UTF_8));
    }

    /** Resume cursor for continuing an existing hash chain after restart. */
    record ChainCursor(long lastSequence, String lastHash) {
        public ChainCursor {
            if (lastSequence < 0L) {
                throw new IllegalArgumentException("lastSequence < 0");
            }
            if (!HEX64.matcher(Objects.requireNonNull(lastHash, "lastHash"))
                    .matches()) {
                throw new IllegalArgumentException("lastHash must be hex64");
            }
            if ((lastSequence == 0L) != isGenesisHash(lastHash)) {
                throw new IllegalArgumentException(
                        "GENESIS_HASH valid iff lastSequence == 0");
            }
        }

        public static ChainCursor genesis() {
            return new ChainCursor(0L, GENESIS_HASH);
        }
    }

    /** Immutable hash-chained audit_log record (Part 30, Gap 258). */
    record AuditRecord(
            UUID auditId, long sequence, Instant occurredAt,
            AuditEvent.SiteScope site, AuditEvent.Actor actor,
            AuditEvent.Session session, AuditEvent.Target target,
            String correlationId, String redactedSummary, String detailsJson,
            String previousHash, String entryHash) {
        public AuditRecord {
            Objects.requireNonNull(auditId, "auditId");
            if (sequence < 1L) {
                throw new IllegalArgumentException("sequence must be >= 1");
            }
            Objects.requireNonNull(occurredAt, "occurredAt");
            Objects.requireNonNull(site, "site");
            Objects.requireNonNull(actor, "actor");
            Objects.requireNonNull(session, "session");
            Objects.requireNonNull(target, "target");
            requireNonBlank(correlationId, "correlationId");
            Objects.requireNonNull(redactedSummary, "redactedSummary");
            requireNonBlank(detailsJson, "detailsJson");
            validateHashes(sequence, previousHash, entryHash);
        }

        private static void requireNonBlank(String v, String name) {
            if (Objects.requireNonNull(v, name).isBlank()) {
                throw new IllegalArgumentException(name + " blank");
            }
        }

        private static void validateHashes(
                long seq, String prev, String entry) {
            if (!HEX64.matcher(Objects.requireNonNull(prev, "previousHash"))
                    .matches() || !HEX64.matcher(
                            Objects.requireNonNull(entry, "entryHash"))
                            .matches()) {
                throw new IllegalArgumentException("hash must be hex64");
            }
            if ((seq == 1L) != isGenesisHash(prev) || isGenesisHash(entry)) {
                throw new IllegalArgumentException("invalid hash chain link");
            }
        }
    }

    /** Append-only persistence sink SPI (no update or delete methods). */
    @FunctionalInterface
    interface Sink { void append(AuditRecord record); }

    AuditRecord record(AuditEvent event, String rawSummary);

    long lastSequence();

    String lastHash();
}
