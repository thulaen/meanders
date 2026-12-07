// REQ: REQ-30-007
// REQ: REQ-30-008
package org.meanders.operations.alerts.internal;

import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.Meter;
import io.micrometer.core.instrument.MeterRegistry;
import java.util.HashMap;
import java.util.Map;
import java.util.Objects;

/** Reads gauge values out of a MeterRegistry. */
public final class MicrometerSnapshot {

    /** Creates a stateless helper (all members are static). */
    public MicrometerSnapshot() {
    }

    /**
     * Copies every gauge value keyed by meter
     * name for the in-process evaluator.
     */
    public static Map<String, Double> snapshot(
            MeterRegistry registry) {
        Objects.requireNonNull(registry, "registry");
        Map<String, Double> out = new HashMap<>();
        for (Meter meter : registry.getMeters()) {
            if (meter instanceof Gauge gauge) {
                out.put(meter.getId().getName(),
                        gauge.value());
            }
        }
        return Map.copyOf(out);
    }
}
