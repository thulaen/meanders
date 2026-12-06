// REQ: REQ-30-001
// REQ: REQ-30-009
package org.meanders.observability.api;

import java.util.List;
import java.util.Objects;

/** Bounded non-blocking OTLP async log exporter (Gap 249, Part 30). */
public interface OtlpLogExporter extends AutoCloseable {

    int DEFAULT_CAPACITY = 1024;
    int MAX_CAPACITY = 16_384;
    int DEFAULT_MAX_PER_MINUTE = 100;

    enum DropPolicy { DROP_NEWEST, DROP_OLDEST }

    /** Validated bounded queue and sampling settings. */
    record Config(int capacity, DropPolicy dropPolicy, int maxPerMinute) {
        public Config {
            if (capacity < 1 || capacity > MAX_CAPACITY) {
                throw new IllegalArgumentException("capacity out of range");
            }
            Objects.requireNonNull(dropPolicy, "dropPolicy");
            if (maxPerMinute < 1) {
                throw new IllegalArgumentException("maxPerMinute must be >= 1");
            }
        }

        public static Config defaults() {
            return new Config(DEFAULT_CAPACITY, DropPolicy.DROP_NEWEST,
                    DEFAULT_MAX_PER_MINUTE);
        }
    }

    @FunctionalInterface
    interface Transport {
        void exportBatch(List<StructuredLogRecord> batch);
    }

    /** Enqueues without blocking callers; false if dropped or sampled. */
    boolean enqueue(StructuredLogRecord record);

    /** Drains up to {@code maxBatch} queued records to transport. */
    int drainBatch(int maxBatch);

    int queueSize();

    @Override void close();
}
