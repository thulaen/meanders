// REQ: REQ-30-001
// REQ: REQ-30-009
package org.meanders.observability.internal;

import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.MeterRegistry;
import java.time.Clock;
import java.util.*;
import org.meanders.observability.api.OtlpLogExporter;
import org.meanders.observability.api.StructuredLogRecord;

/** Bounded non-blocking OTLP async log exporter with 100/min sampling. */
public final class AsyncOtlpLogExporter implements OtlpLogExporter {

    private static final int MAX_RATE_KEYS = 256;

    private final int capacity;
    private final ArrayDeque<StructuredLogRecord> queue;
    private final DropPolicy dropPolicy;
    private final Transport transport;
    private final Clock clock;
    private final int maxPerMinute;
    private final Counter emittedCounter;
    private final Counter exportedCounter;
    private final Counter droppedFullCounter;
    private final Counter droppedSampledCounter;
    private final Counter droppedTransportCounter;
    private final Map<String, Integer> minuteCounts = new HashMap<>();
    private long currentMinute = Long.MIN_VALUE;
    private boolean closed;

    public AsyncOtlpLogExporter(
            Config config, Transport transport,
            MeterRegistry registry, Clock clock) {
        Objects.requireNonNull(config, "config");
        this.capacity = config.capacity();
        this.queue = new ArrayDeque<>(Math.min(capacity, 256));
        this.dropPolicy = config.dropPolicy();
        this.maxPerMinute = config.maxPerMinute();
        this.transport = Objects.requireNonNull(transport, "transport");
        this.clock = Objects.requireNonNull(clock, "clock");
        Objects.requireNonNull(registry, "registry");
        this.emittedCounter = registry.counter(
                "meanders.observability.otlp.logs.emitted");
        this.exportedCounter = registry.counter(
                "meanders.observability.otlp.logs.exported");
        this.droppedFullCounter = registry.counter(
                "meanders.observability.otlp.logs.dropped",
                "reason", "queue_full");
        this.droppedSampledCounter = registry.counter(
                "meanders.observability.otlp.logs.dropped",
                "reason", "sampled");
        this.droppedTransportCounter = registry.counter(
                "meanders.observability.otlp.logs.dropped",
                "reason", "transport_error");
        Gauge.builder("meanders.observability.otlp.logs.queue_size",
                this, AsyncOtlpLogExporter::queueSize).register(registry);
    }

    @Override
    public synchronized boolean enqueue(StructuredLogRecord record) {
        Objects.requireNonNull(record, "record");
        if (closed) { return false; }
        emittedCounter.increment();
        if (isRateShed(record.context().eventCode())) {
            droppedSampledCounter.increment();
            return false;
        }
        if (queue.size() < capacity) {
            queue.addLast(record);
            return true;
        }
        if (dropPolicy == DropPolicy.DROP_OLDEST) {
            queue.removeFirst();
            droppedFullCounter.increment();
            queue.addLast(record);
            return true;
        }
        droppedFullCounter.increment();
        return false;
    }

    private boolean isRateShed(String eventCode) {
        long minute = Math.floorDiv(clock.instant().getEpochSecond(), 60L);
        if (minute != currentMinute) {
            currentMinute = minute;
            minuteCounts.clear();
        }
        Integer prev = minuteCounts.get(eventCode);
        if (prev != null && prev >= maxPerMinute) { return true; }
        if (prev == null && minuteCounts.size() >= MAX_RATE_KEYS) {
            return true;
        }
        minuteCounts.put(eventCode, prev == null ? 1 : prev + 1);
        return false;
    }

    @Override
    public int drainBatch(int maxBatch) {
        if (maxBatch < 1) {
            throw new IllegalArgumentException("maxBatch must be >= 1");
        }
        List<StructuredLogRecord> batch = takeBatch(
                Math.min(maxBatch, capacity));
        if (batch.isEmpty()) { return 0; }
        try {
            transport.exportBatch(batch);
            exportedCounter.increment(batch.size());
            return batch.size();
        } catch (RuntimeException ex) {
            droppedTransportCounter.increment(batch.size());
            return 0;
        }
    }

    private synchronized List<StructuredLogRecord> takeBatch(int limit) {
        int n = Math.min(limit, queue.size());
        if (n == 0) { return List.of(); }
        List<StructuredLogRecord> batch = new ArrayList<>(n);
        for (int i = 0; i < n; i++) {
            batch.add(queue.removeFirst());
        }
        return List.copyOf(batch);
    }

    @Override public synchronized int queueSize() { return queue.size(); }

    @Override
    public void close() {
        if (markClosed()) { drainBatch(capacity); }
    }

    private synchronized boolean markClosed() {
        if (closed) { return false; }
        closed = true;
        return true;
    }
}
