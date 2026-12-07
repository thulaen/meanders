// REQ: REQ-30-007
// REQ: REQ-30-008
package org.meanders.operations.alerts.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import java.util.Map;
import java.util.concurrent.atomic.AtomicReference;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;

/** Micrometer snapshot: gauge round trip. */
class MicrometerSnapshotTest {

    @Test
    void helperIsInstantiable() {
        assertThat(new MicrometerSnapshot()).isNotNull();
    }

    @Test
    void gaugesRoundTripKeyedByName() {
        SimpleMeterRegistry registry =
                new SimpleMeterRegistry();
        try {
            AtomicReference<Double> free =
                    new AtomicReference<>(0.42);
            io.micrometer.core.instrument.Gauge
                    .builder("storage.free_ratio",
                            free, AtomicReference::get)
                    .register(registry);
            Counter.builder("http.requests.total")
                    .register(registry).increment();
            Map<String, Double> shot =
                    MicrometerSnapshot
                            .snapshot(registry);
            assertThat(shot)
                    .containsEntry(
                            "storage.free_ratio",
                            0.42);
            assertThat(shot)
                    .doesNotContainKey(
                            "http.requests.total");
        } finally {
            registry.close();
        }
    }

    @Test
    void emptyRegistrySnapshotsEmpty() {
        SimpleMeterRegistry registry =
                new SimpleMeterRegistry();
        try {
            assertThat(MicrometerSnapshot.snapshot(
                    registry)).isEmpty();
        } finally {
            registry.close();
        }
    }

    @Test
    @NullUnmarked
    void nullRegistryIsRejected() {
        assertThatThrownBy(() -> MicrometerSnapshot
                .snapshot(null)).isInstanceOf(
                        NullPointerException.class);
    }
}
