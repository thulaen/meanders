// REQ: REQ-30-001
// REQ: REQ-30-009
package org.meanders.observability.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;
import org.meanders.observability.api.LogContext;
import org.meanders.observability.api.OtlpLogExporter;
import org.meanders.observability.api.OtlpLogExporter.Config;
import org.meanders.observability.api.OtlpLogExporter.DropPolicy;
import org.meanders.observability.api.StructuredLogRecord;
import org.meanders.observability.api.StructuredLogRecord.Level;
import org.meanders.observability.api.StructuredLogRecord.Service;

/** Tests for bounded non-blocking AsyncOtlpLogExporter and rate shedding. */
class AsyncOtlpLogExporterTest {

    private static StructuredLogRecord rec(String eventCode, String msg) {
        LogContext ctx = new LogContext(
                "site-1", "obs", eventCode,
                LogContext.ZERO_TRACE_ID, LogContext.ZERO_SPAN_ID,
                null, null, null, null);
        return new StructuredLogRecord(
                Instant.parse("2026-12-06T09:30:00Z"),
                Level.INFO, Service.APP, ctx, null, msg);
    }

    @Test
    void enforcesDropNewestAndDropOldestWithoutBlocking() {
        SimpleMeterRegistry reg = new SimpleMeterRegistry();
        Clock clock = Clock.fixed(
                Instant.parse("2026-12-06T09:30:00Z"), ZoneOffset.UTC);
        List<StructuredLogRecord> sent = new ArrayList<>();
        Config cfg = new Config(2, DropPolicy.DROP_NEWEST, 100);
        try (AsyncOtlpLogExporter exp = new AsyncOtlpLogExporter(
                cfg, sent::addAll, reg, clock)) {
            assertThat(exp.enqueue(rec("obs.a", "m1"))).isTrue();
            assertThat(exp.enqueue(rec("obs.a", "m2"))).isTrue();
            assertThat(exp.enqueue(rec("obs.a", "m3"))).isFalse();
            assertThat(exp.queueSize()).isEqualTo(2);
            assertThat(reg.get("meanders.observability.otlp.logs.queue_size")
                    .gauge().value()).isEqualTo(2.0);
            assertThat(exp.drainBatch(1)).isEqualTo(1);
            assertThat(exp.drainBatch(10)).isEqualTo(1);
            assertThat(exp.drainBatch(10)).isZero();
            assertThat(sent).extracting(StructuredLogRecord::message)
                    .containsExactly("m1", "m2");
        }
        assertThat(reg.get("meanders.observability.otlp.logs.emitted")
                .counter().count()).isEqualTo(3.0);
        assertThat(reg.get("meanders.observability.otlp.logs.exported")
                .counter().count()).isEqualTo(2.0);
        assertThat(reg.get("meanders.observability.otlp.logs.dropped")
                .tag("reason", "queue_full").counter().count()).isEqualTo(1.0);
    }

    @Test
    void enforcesDropOldestWithoutBlocking() {
        Clock clock = Clock.fixed(
                Instant.parse("2026-12-06T09:30:00Z"), ZoneOffset.UTC);
        SimpleMeterRegistry reg2 = new SimpleMeterRegistry();
        List<StructuredLogRecord> sent2 = new ArrayList<>();
        try (AsyncOtlpLogExporter exp2 = new AsyncOtlpLogExporter(
                new Config(2, DropPolicy.DROP_OLDEST, 100),
                sent2::addAll, reg2, clock)) {
            assertThat(exp2.enqueue(rec("obs.b", "m1"))).isTrue();
            assertThat(exp2.enqueue(rec("obs.b", "m2"))).isTrue();
            assertThat(exp2.enqueue(rec("obs.b", "m3"))).isTrue();
            assertThat(exp2.drainBatch(10)).isEqualTo(2);
            assertThat(sent2).extracting(StructuredLogRecord::message)
                    .containsExactly("m2", "m3");
        }
        assertThat(reg2.get("meanders.observability.otlp.logs.dropped")
                .tag("reason", "queue_full").counter().count()).isEqualTo(1.0);
    }

    @Test
    void rateShedsAfterLimitPerMinuteAndResetsNextMinuteAndBoundsKeys() {
        AtomicReference<Instant> now = new AtomicReference<>(
                Instant.parse("2026-12-06T09:30:00Z"));
        Clock mutableClock = new Clock() {
            @Override public ZoneId getZone() { return ZoneOffset.UTC; }
            @Override public Clock withZone(ZoneId z) { return this; }
            @Override public Instant instant() { return now.get(); }
        };
        SimpleMeterRegistry reg = new SimpleMeterRegistry();
        List<StructuredLogRecord> sent = new ArrayList<>();
        try (AsyncOtlpLogExporter exp = new AsyncOtlpLogExporter(
                new Config(512, DropPolicy.DROP_NEWEST, 2),
                sent::addAll, reg, mutableClock)) {
            assertThat(exp.enqueue(rec("obs.hot", "1"))).isTrue();
            assertThat(exp.enqueue(rec("obs.hot", "2"))).isTrue();
            assertThat(exp.enqueue(rec("obs.hot", "3"))).isFalse();
            now.set(Instant.parse("2026-12-06T09:30:59Z"));
            assertThat(exp.enqueue(rec("obs.hot", "4"))).isFalse();
            for (int i = 0; i < 255; i++) {
                assertThat(exp.enqueue(rec("obs.k." + i, "ok"))).isTrue();
            }
            assertThat(exp.enqueue(rec("obs.k.0", "2nd"))).isTrue();
            assertThat(exp.enqueue(rec("obs.overflow.key", "shed"))).isFalse();
            now.set(Instant.parse("2026-12-06T09:31:00Z"));
            assertThat(exp.enqueue(rec("obs.hot", "next-min"))).isTrue();
        }
        assertThat(sent).hasSize(259);
        assertThat(reg.get("meanders.observability.otlp.logs.emitted")
                .counter().count()).isEqualTo(262.0);
        assertThat(reg.get("meanders.observability.otlp.logs.dropped")
                .tag("reason", "sampled").counter().count()).isEqualTo(3.0);
    }

    @Test
    void handlesTransportErrorsCloseIdempotencyAndInvalidConfigs() {
        SimpleMeterRegistry reg = new SimpleMeterRegistry();
        Clock clock = Clock.fixed(
                Instant.parse("2026-12-06T09:30:00Z"), ZoneOffset.UTC);
        AsyncOtlpLogExporter exp = new AsyncOtlpLogExporter(
                Config.defaults(),
                batch -> { throw new IllegalStateException("offline"); },
                reg, clock);
        assertThat(exp.enqueue(rec("obs.a", "m1"))).isTrue();
        assertThat(exp.drainBatch(Integer.MAX_VALUE)).isZero();
        assertThat(reg.get("meanders.observability.otlp.logs.dropped")
                .tag("reason", "transport_error").counter().count())
                .isEqualTo(1.0);
        assertThat(exp.enqueue(rec("obs.a", "m2"))).isTrue();
        exp.close();
        exp.close();
        assertThat(exp.queueSize()).isZero();
        assertThat(reg.get("meanders.observability.otlp.logs.dropped")
                .tag("reason", "transport_error").counter().count())
                .isEqualTo(2.0);
        assertThat(exp.enqueue(rec("obs.a", "m3"))).isFalse();
        assertThatThrownBy(() -> exp.drainBatch(0))
                .isInstanceOf(IllegalArgumentException.class);

        assertThat(new Config(1, DropPolicy.DROP_NEWEST, 1).capacity())
                .isEqualTo(1);
        assertThat(new Config(OtlpLogExporter.MAX_CAPACITY,
                DropPolicy.DROP_OLDEST, 1).capacity())
                .isEqualTo(OtlpLogExporter.MAX_CAPACITY);
        assertThatThrownBy(() -> new Config(0, DropPolicy.DROP_NEWEST, 1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Config(
                OtlpLogExporter.MAX_CAPACITY + 1, DropPolicy.DROP_NEWEST, 1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Config(10, DropPolicy.DROP_NEWEST, 0))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void preservesExactCounterInvariantUnderConcurrentLoad() {
        for (DropPolicy policy : DropPolicy.values()) {
            SimpleMeterRegistry reg = new SimpleMeterRegistry();
            Clock clock = Clock.fixed(
                    Instant.parse("2026-12-06T09:30:00Z"), ZoneOffset.UTC);
            AtomicInteger exported = new AtomicInteger();
            AsyncOtlpLogExporter exp = new AsyncOtlpLogExporter(
                    new Config(16, policy, 10_000),
                    b -> exported.addAndGet(b.size()), reg, clock);
            CountDownLatch start = new CountDownLatch(1);
            try (ExecutorService pool = Executors.newFixedThreadPool(4)) {
                for (int t = 0; t < 4; t++) {
                    int id = t;
                    pool.execute(() -> {
                        await(start);
                        for (int i = 0; i < 60; i++) {
                            exp.enqueue(rec("obs.c." + id, "m" + i));
                            if (i % 5 == 0) { exp.drainBatch(8); }
                        }
                    });
                }
                start.countDown();
            }
            exp.close();
            double emit = reg.get("meanders.observability.otlp.logs.emitted")
                    .counter().count();
            double done = reg.get("meanders.observability.otlp.logs.exported")
                    .counter().count();
            double drop = reg.get("meanders.observability.otlp.logs.dropped")
                    .tag("reason", "queue_full").counter().count();
            assertThat(exp.queueSize()).isZero();
            assertThat(done).isEqualTo(exported.get());
            assertThat(emit).isEqualTo(240.0);
            assertThat(done + drop).isEqualTo(emit);
        }
    }

    private static void await(CountDownLatch latch) {
        try { latch.await(); }
        catch (InterruptedException e) { Thread.currentThread().interrupt(); }
    }
}
