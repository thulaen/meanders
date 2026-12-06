// REQ: REQ-30-006
package org.meanders.observability.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.lang.reflect.Method;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.*;
import java.util.concurrent.*;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.core.SiteId;
import org.meanders.observability.api.AuditEvent;
import org.meanders.observability.api.AuditEvent.*;
import org.meanders.observability.api.AuditLogWriter;
import org.meanders.observability.api.AuditLogWriter.AuditRecord;
import org.meanders.observability.api.AuditLogWriter.ChainCursor;
import org.meanders.observability.api.Redactor;
import org.meanders.security.api.SecretStore;

class AppendOnlyAuditLogWriterTest {

    private static final Instant T0 = Instant.parse("2026-12-06T10:00:00Z");
    private static final Clock FIXED_CLOCK = Clock.fixed(T0, ZoneOffset.UTC);
    private static final SiteScope SITE = SiteScope.of(new SiteId(
            UUID.fromString("11111111-2222-3333-4444-555555555555")));
    private static final CorrelationId CID = new CorrelationId(
            "66666666-7777-8888-9999-aaaaaaaaaaaa");
    private static final Redactor EMPTY_REDACTOR = new AllowlistRedactor(
            SecretStore.of(Map.of(), Set.of()));

    @Test
    void chainsHashesMonotonicallyAndCoversGap258AndSystemSite() {
        Redactor redactor = new AllowlistRedactor(
                SecretStore.of(Map.of(), Set.of("secret-site.test")));
        List<AuditRecord> written = new ArrayList<>();
        AppendOnlyAuditLogWriter writer = new AppendOnlyAuditLogWriter(
                written::add, redactor, FIXED_CLOCK,
                Set.of("before", "after", "note"));
        assertThat(writer.lastSequence()).isZero();
        assertThat(writer.lastHash()).isEqualTo(AuditLogWriter.GENESIS_HASH);

        UUID sessId = UUID.fromString("aaaaaaaa-1111-2222-3333-bbbbbbbbbbbb");
        UUID apprId = UUID.fromString("cccccccc-1111-2222-3333-dddddddddddd");
        AuditRecord r1 = writer.record(new AuditEvent(SITE,
                new Actor(ActorType.AGENT, "agent-1", "operator",
                        "oauth_pkce", "cli-secret-site.test", "antigravity"),
                new Session(sessId, "lbl-secret-site.test",
                        TaintState.UNTRUSTED_TEXT_READ, apprId),
                new Target("mcp.ledger.approve", "plan", "plan-42",
                        Outcome.DENIED, "Bearer example-bearer-val"),
                CID, Map.of("before", "off", "after", "on \"quoted\"\\x",
                        "note", "user@secret-site.test",
                        "raw_body", "must-be-dropped")),
                "Denied token=example-bearer-val on secret-site.test");
        verifyFirstRecord(r1, sessId, apprId);

        AuditRecord r2 = writer.record(new AuditEvent(SiteScope.system(),
                new Actor(ActorType.OWNER, "owner-1", "owner",
                        "passkey", null, null), Session.clean(),
                new Target("window.transition", "window", "heavy-1",
                        Outcome.ALLOWED, null), CID, Map.of()), "Entered");
        assertThat(r2.sequence()).isEqualTo(2L);
        assertThat(r2.site().wireValue()).isEqualTo("SYSTEM");
        assertThat(r2.previousHash()).isEqualTo(r1.entryHash());
        assertThat(r2.auditId()).isNotEqualTo(r1.auditId());
        assertThat(r2.auditId().version()).isEqualTo(8);
        assertThat(r2.auditId().variant()).isEqualTo(2);
        assertThat(r2.session().tainted()).isFalse();
        assertThat(r2.detailsJson()).isEqualTo("{}");
        assertThat(written).containsExactly(r1, r2);
    }

    @Test
    void rollsBackOnSinkFailureAndGuardsSequenceOverflow() {
        AppendOnlyAuditLogWriter failing = new AppendOnlyAuditLogWriter(
                rec -> { throw new IllegalStateException("db down"); },
                EMPTY_REDACTOR, FIXED_CLOCK, Set.of());
        AuditEvent ev = new AuditEvent(SiteScope.system(),
                new Actor(ActorType.SYSTEM, "sys", "system", "internal",
                        null, null),
                new Session(null, null, TaintState.CONFIRMED_CLEAN, null),
                new Target("window.transition", "window", "w1",
                        Outcome.FAILED, "timeout"), CID, Map.of());
        assertThatThrownBy(() -> failing.record(ev, "failed"))
                .isInstanceOf(IllegalStateException.class);
        assertThat(failing.lastSequence()).isZero();
        assertThat(failing.lastHash()).isEqualTo(AuditLogWriter.GENESIS_HASH);

        AppendOnlyAuditLogWriter maxed = new AppendOnlyAuditLogWriter(
                r -> { }, EMPTY_REDACTOR, FIXED_CLOCK, Set.of(),
                new ChainCursor(Long.MAX_VALUE, "a".repeat(64)));
        assertThatThrownBy(() -> maxed.record(ev, "overflow"))
                .isInstanceOf(ArithmeticException.class);
    }

    @Test
    void resumesFromCursorAndEmitsPostgresSafeJsonb() {
        Redactor custom = new Redactor() {
            @Override public String redactText(String in) {
                return in.equals("blank-me") ? "   " : in;
            }
            @Override public Map<String, String> redactFields(
                    Map<String, String> f, Set<String> allow) { return f; }
        };
        String prev = "a".repeat(64);
        AppendOnlyAuditLogWriter resumed = new AppendOnlyAuditLogWriter(
                r -> { }, custom, FIXED_CLOCK, Set.of("k"),
                new ChainCursor(10L, prev));
        String tricky = "\0\u001f b~\u007f\u009f\u00a0\u2028\u2029"
                + "\uD83D\uDE00\uD800x\uDC00\uD800";
        AuditRecord rec = resumed.record(new AuditEvent(SITE,
                new Actor(ActorType.SYSTEM, "blank-me", "sys", "internal",
                        null, null), Session.clean(),
                new Target("a", "t", "id", Outcome.ALLOWED, null), CID,
                Map.of("k", tricky)), "ok");
        assertThat(rec.sequence()).isEqualTo(11L);
        assertThat(rec.previousHash()).isEqualTo(prev);
        assertThat(rec.actor().actorId()).isEqualTo(Redactor.REDACTED);
        assertThat(rec.detailsJson()).isEqualTo(
                "{\"k\":\"\uFFFD\\u001f b~\\u007f\\u009f\u00a0"
                        + "\\u2028\\u2029\uD83D\uDE00\uFFFDx\uFFFD\uFFFD\"}");
    }

    @Test
    void entryHashCoversOptionalColumnsAndSerializesConcurrentAppends()
            throws InterruptedException, ExecutionException {
        Actor a0 = new Actor(ActorType.AGENT, "a", "r", "m", "c1", "prog1");
        Session s0 = new Session(null, "s1", TaintState.CLEAN, null);
        Target t0 = new Target("act", "type", "id", Outcome.ALLOWED, "r1");
        AuditRecord r0 = recordOne(a0, s0, t0);
        assertThat(recordOne(a0, s0, t0).auditId()).isEqualTo(r0.auditId());
        String h0 = r0.entryHash();
        assertThat(recordOne(new Actor(ActorType.AGENT, "a", "r", "m",
                "c2", "prog1"), s0, t0).entryHash()).isNotEqualTo(h0);
        assertThat(recordOne(new Actor(ActorType.AGENT, "a", "r", "m",
                "c1", "prog2"), s0, t0).entryHash()).isNotEqualTo(h0);
        assertThat(recordOne(a0, new Session(
                UUID.fromString("00000000-0000-0000-0000-000000000001"),
                "s1", TaintState.CLEAN, null), t0).entryHash())
                .isNotEqualTo(h0);
        assertThat(recordOne(a0, new Session(null, "s2", TaintState.CLEAN,
                null), t0).entryHash()).isNotEqualTo(h0);
        assertThat(recordOne(a0, new Session(null, "s1", TaintState.CLEAN,
                UUID.fromString("00000000-0000-0000-0000-000000000002")), t0)
                .entryHash()).isNotEqualTo(h0);
        assertThat(recordOne(a0, s0, new Target("act", "type", "id",
                Outcome.ALLOWED, "r2")).entryHash()).isNotEqualTo(h0);
        assertThat(recordOne(new Actor(ActorType.AGENT, "a", "r", "m",
                null, "prog1"), s0, t0).entryHash()).isNotEqualTo(
                recordOne(new Actor(ActorType.AGENT, "a", "r", "m",
                        "", "prog1"), s0, t0).entryHash());
        verifyConcurrentChain(a0, s0, t0);
    }

    @Test
    void enforcesAppendOnlySpiAndValidatesInputs() {
        for (Method m : AuditLogWriter.class.getMethods()) {
            assertThat(m.getName().toLowerCase(Locale.ROOT))
                    .doesNotContain("update").doesNotContain("delete");
        }
        for (Method m : AuditLogWriter.Sink.class.getMethods()) {
            assertThat(m.getName().toLowerCase(Locale.ROOT))
                    .doesNotContain("update").doesNotContain("delete");
        }
        bad(() -> new Actor(ActorType.OWNER, " ", "r", "m", null, null));
        bad(() -> new Actor(ActorType.OWNER, "a", " ", "m", null, null));
        bad(() -> new Actor(ActorType.OWNER, "a", "r", " ", null, null));
        bad(() -> new Target(" ", "t", "i", Outcome.ALLOWED, null));
        bad(() -> new Target("a", " ", "i", Outcome.ALLOWED, null));
        bad(() -> new Target("a", "t", " ", Outcome.ALLOWED, null));
        bad(() -> new ChainCursor(-1L, AuditLogWriter.GENESIS_HASH));
        bad(() -> new ChainCursor(1L, "not-hex"));
        bad(() -> new ChainCursor(0L, "a".repeat(64)));
        bad(() -> new ChainCursor(5L, AuditLogWriter.GENESIS_HASH));
        bad(() -> new AppendOnlyAuditLogWriter(
                r -> { }, EMPTY_REDACTOR, FIXED_CLOCK, Set.of("bad key!")));
        verifyInvalidAuditRecords();
    }

    private static void verifyInvalidAuditRecords() {
        Actor a = new Actor(ActorType.SYSTEM, "s", "r", "m", null, null);
        Target t = new Target("a", "t", "i", Outcome.ALLOWED, null);
        String g = AuditLogWriter.GENESIS_HASH;
        String h = "b".repeat(64);
        bad(() -> new AuditRecord(UUID.randomUUID(), 0L, T0, SITE, a,
                Session.clean(), t, "c", "s", "{}", g, h));
        bad(() -> new AuditRecord(UUID.randomUUID(), 1L, T0, SITE, a,
                Session.clean(), t, " ", "s", "{}", g, h));
        bad(() -> new AuditRecord(UUID.randomUUID(), 1L, T0, SITE, a,
                Session.clean(), t, "c", "s", " ", g, h));
        bad(() -> new AuditRecord(UUID.randomUUID(), 1L, T0, SITE, a,
                Session.clean(), t, "c", "s", "{}", "bad", h));
        bad(() -> new AuditRecord(UUID.randomUUID(), 1L, T0, SITE, a,
                Session.clean(), t, "c", "s", "{}", g, "bad"));
        bad(() -> new AuditRecord(UUID.randomUUID(), 1L, T0, SITE, a,
                Session.clean(), t, "c", "s", "{}", h, h));
        bad(() -> new AuditRecord(UUID.randomUUID(), 2L, T0, SITE, a,
                Session.clean(), t, "c", "s", "{}", g, h));
        bad(() -> new AuditRecord(UUID.randomUUID(), 1L, T0, SITE, a,
                Session.clean(), t, "c", "s", "{}", g, g));
    }

    private static void verifyConcurrentChain(
            Actor a0, Session s0, Target t0)
            throws InterruptedException, ExecutionException {
        List<AuditRecord> out = new ArrayList<>();
        AppendOnlyAuditLogWriter w = new AppendOnlyAuditLogWriter(
                out::add, EMPTY_REDACTOR, FIXED_CLOCK, Set.of());
        AuditEvent ev = new AuditEvent(SITE, a0, s0, t0, CID, Map.of());
        try (ExecutorService pool = Executors.newFixedThreadPool(4)) {
            List<Future<?>> futs = new ArrayList<>();
            for (int t = 0; t < 4; t++) {
                futs.add(pool.submit(() -> {
                    for (int i = 0; i < 10; i++) { w.record(ev, "sum"); }
                }));
            }
            for (Future<?> f : futs) { f.get(); }
        }
        assertThat(out).hasSize(40);
        String expectedPrev = AuditLogWriter.GENESIS_HASH;
        for (int i = 0; i < 40; i++) {
            assertThat(out.get(i).sequence()).isEqualTo(i + 1L);
            assertThat(out.get(i).previousHash()).isEqualTo(expectedPrev);
            expectedPrev = out.get(i).entryHash();
        }
        assertThat(w.lastSequence()).isEqualTo(40L);
        assertThat(w.lastHash()).isEqualTo(expectedPrev);
    }

    private static void verifyFirstRecord(
            AuditRecord r1, UUID sessId, UUID apprId) {
        assertThat(r1.sequence()).isEqualTo(1L);
        assertThat(r1.occurredAt()).isEqualTo(T0);
        assertThat(r1.site()).isEqualTo(SITE);
        assertThat(r1.site().wireValue())
                .isEqualTo("11111111-2222-3333-4444-555555555555");
        assertThat(r1.correlationId()).isEqualTo(CID.value());
        assertThat(r1.previousHash()).isEqualTo(AuditLogWriter.GENESIS_HASH);
        assertThat(r1.entryHash()).matches("[0-9a-f]{64}");
        assertThat(r1.session().tainted()).isTrue();
        assertThat(r1.session().serverSessionId()).isEqualTo(sessId);
        assertThat(r1.session().approvalRequestId()).isEqualTo(apprId);
        assertThat(r1.session().sessionLabel())
                .doesNotContain("secret-site.test");
        assertThat(r1.actor().clientId()).doesNotContain("secret-site.test");
        assertThat(r1.actor().clientProgram()).isEqualTo("antigravity");
        assertThat(r1.target().reason()).doesNotContain("example-bearer-val");
        assertThat(r1.redactedSummary())
                .doesNotContain("example-bearer-val")
                .doesNotContain("secret-site.test");
        assertThat(r1.detailsJson()).isEqualTo(
                "{\"after\":\"on \\\"quoted\\\"\\\\x\","
                        + "\"before\":\"off\",\"note\":\"user@[REDACTED]\"}");
    }

    private static AuditRecord recordOne(
            Actor actor, Session session, Target target) {
        AppendOnlyAuditLogWriter w = new AppendOnlyAuditLogWriter(
                r -> { }, EMPTY_REDACTOR, FIXED_CLOCK, Set.of());
        return w.record(new AuditEvent(
                SITE, actor, session, target, CID, Map.of()), "sum");
    }

    private static void bad(Runnable fn) {
        assertThatThrownBy(fn::run)
                .isInstanceOf(IllegalArgumentException.class);
    }
}
