// REQ: REQ-30-006
package org.meanders.observability.internal;

import java.nio.ByteBuffer;
import java.time.Clock;
import java.time.Instant;
import java.util.*;
import java.util.regex.Pattern;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.DerivationKey;
import org.meanders.observability.api.AuditEvent;
import org.meanders.observability.api.AuditLogWriter;
import org.meanders.observability.api.Redactor;

/**
 * Hash-chained, Redactor-enforced append-only audit_log writer (Part 30).
 *
 * <p>{@link #record} serializes sink appends under the instance monitor so
 * sequence numbers and chain links remain strictly ordered and roll back
 * atomically when {@link Sink#append} throws.
 */
public final class AppendOnlyAuditLogWriter implements AuditLogWriter {

    private static final Pattern KEY_RE =
            Pattern.compile("[A-Za-z0-9_.-]{1,64}");

    private record SafeFields(
            AuditEvent.Actor actor, AuditEvent.Session session,
            AuditEvent.Target target, String cid, String summary,
            String detailsJson) { }

    private final Sink sink;
    private final Redactor redactor;
    private final Clock clock;
    private final Set<String> allowedDetailKeys;
    private long sequence;
    private String previousHash;

    public AppendOnlyAuditLogWriter(
            Sink sink, Redactor redactor, Clock clock,
            Set<String> allowedDetailKeys) {
        this(sink, redactor, clock, allowedDetailKeys, ChainCursor.genesis());
    }

    public AppendOnlyAuditLogWriter(
            Sink sink, Redactor redactor, Clock clock,
            Set<String> allowedDetailKeys, ChainCursor initialCursor) {
        this.sink = Objects.requireNonNull(sink, "sink");
        this.redactor = Objects.requireNonNull(redactor, "redactor");
        this.clock = Objects.requireNonNull(clock, "clock");
        Set<String> copy = Set.copyOf(
                Objects.requireNonNull(allowedDetailKeys, "allowedDetailKeys"));
        for (String key : copy) {
            if (!KEY_RE.matcher(key).matches()) {
                throw new IllegalArgumentException("invalid detail key");
            }
        }
        this.allowedDetailKeys = copy;
        ChainCursor cur = Objects.requireNonNull(initialCursor, "cursor");
        this.sequence = cur.lastSequence();
        this.previousHash = cur.lastHash();
    }

    @Override
    public synchronized AuditRecord record(
            AuditEvent event, String rawSummary) {
        Objects.requireNonNull(event, "event");
        Objects.requireNonNull(rawSummary, "rawSummary");
        long nextSeq = Math.addExact(sequence, 1L);
        Instant now = clock.instant();
        SafeFields safe = redactAll(event, rawSummary);
        String entryHash = computeEntryHash(nextSeq, now, event.site(), safe);
        UUID auditId = deriveUuidV8(entryHash);
        AuditRecord rec = new AuditRecord(
                auditId, nextSeq, now, event.site(), safe.actor(),
                safe.session(), safe.target(), safe.cid(), safe.summary(),
                safe.detailsJson(), previousHash, entryHash);
        sink.append(rec);
        sequence = nextSeq;
        previousHash = entryHash;
        return rec;
    }

    @Override public synchronized long lastSequence() { return sequence; }

    @Override public synchronized String lastHash() { return previousHash; }

    private SafeFields redactAll(AuditEvent event, String rawSummary) {
        AuditEvent.Actor a = event.actor();
        AuditEvent.Actor safeActor = new AuditEvent.Actor(
                a.type(), nonBlankRedact(a.actorId()),
                nonBlankRedact(a.actorRole()), nonBlankRedact(a.authMethod()),
                optRedact(a.clientId()), optRedact(a.clientProgram()));
        AuditEvent.Session s = event.session();
        AuditEvent.Session safeSession = new AuditEvent.Session(
                s.serverSessionId(), optRedact(s.sessionLabel()),
                s.taintState(), s.approvalRequestId());
        AuditEvent.Target t = event.target();
        AuditEvent.Target safeTarget = new AuditEvent.Target(
                nonBlankRedact(t.action()), nonBlankRedact(t.targetType()),
                nonBlankRedact(t.targetId()), t.outcome(),
                optRedact(t.reason()));
        String safeCid = nonBlankRedact(event.correlationId().value());
        String safeSummary = redactor.redactText(rawSummary);
        String detailsJson = serializeDetails(
                redactor.redactFields(event.details(), allowedDetailKeys));
        return new SafeFields(safeActor, safeSession, safeTarget,
                safeCid, safeSummary, detailsJson);
    }

    private String computeEntryHash(
            long nextSeq, Instant now, AuditEvent.SiteScope site,
            SafeFields f) {
        return DerivationKey.of(
                "audit-v1", Long.toString(nextSeq), now.toString(),
                site.wireValue(), f.actor().type().name(),
                f.actor().actorId(), f.actor().actorRole(),
                f.actor().authMethod(), optStr(f.actor().clientId()),
                optStr(f.actor().clientProgram()),
                optStr(f.session().serverSessionId()),
                optStr(f.session().sessionLabel()),
                f.session().taintState().name(),
                optStr(f.session().approvalRequestId()),
                f.target().action(), f.target().targetType(),
                f.target().targetId(), f.target().outcome().name(),
                optStr(f.target().reason()), f.cid(), f.summary(),
                f.detailsJson(), previousHash).digest();
    }

    private static UUID deriveUuidV8(String hex64) {
        byte[] bytes = HexFormat.of().parseHex(hex64, 0, 32);
        ByteBuffer buf = ByteBuffer.wrap(bytes);
        long msb = (buf.getLong() & 0xFFFF_FFFF_FFFF_0FFFL)
                | 0x0000_0000_0000_8000L;
        long lsb = (buf.getLong() & 0x3FFF_FFFF_FFFF_FFFFL)
                | 0x8000_0000_0000_0000L;
        return new UUID(msb, lsb);
    }

    private String nonBlankRedact(String v) {
        String s = redactor.redactText(v);
        return s.isBlank() ? Redactor.REDACTED : s;
    }

    private @Nullable String optRedact(@Nullable String v) {
        return v == null ? null : redactor.redactText(v);
    }

    private static String optStr(@Nullable Object v) {
        return v == null ? "<null>" : "v:" + v;
    }

    private static String serializeDetails(Map<String, String> safe) {
        List<String> keys = new ArrayList<>(safe.keySet());
        Collections.sort(keys);
        StringBuilder sb = new StringBuilder(64).append('{');
        for (int i = 0; i < keys.size(); i++) {
            if (i > 0) { sb.append(','); }
            String k = keys.get(i);
            sb.append('"');
            escape(sb, k);
            sb.append("\":\"");
            escape(sb, Objects.requireNonNull(safe.get(k)));
            sb.append('"');
        }
        return sb.append('}').toString();
    }

    private static void escape(StringBuilder sb, String val) {
        for (int i = 0; i < val.length(); i++) {
            char c = val.charAt(i);
            if (Character.isHighSurrogate(c) && i + 1 < val.length()
                    && Character.isLowSurrogate(val.charAt(i + 1))) {
                sb.append(c).append(val.charAt(++i));
            } else if (Character.isSurrogate(c) || c == '\0') {
                sb.append('\uFFFD');
            } else if (c == '"' || c == '\\') {
                sb.append('\\').append(c);
            } else if (isControlEscape(c)) {
                sb.append(String.format(Locale.ROOT, "\\u%04x", (int) c));
            } else {
                sb.append(c);
            }
        }
    }

    private static boolean isControlEscape(char c) {
        return c < 0x20 || (c >= 0x7F && c <= 0x9F)
                || c == '\u2028' || c == '\u2029';
    }
}
