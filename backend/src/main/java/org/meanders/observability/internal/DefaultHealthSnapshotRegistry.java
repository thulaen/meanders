// REQ: REQ-30-002
// REQ: REQ-30-009
package org.meanders.observability.internal;

import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.Meter;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.Tag;
import io.micrometer.core.instrument.config.MeterFilter;
import io.micrometer.core.instrument.config.MeterFilterReply;
import java.time.Clock;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicReference;
import java.util.function.BiConsumer;
import org.meanders.observability.api.ModuleHealthReporter;
import org.meanders.observability.api.Redactor;

/** Micrometer-backed module health push registry & tag guard (Gap 238). */
public final class DefaultHealthSnapshotRegistry
        implements ModuleHealthReporter {

    public static final int MAX_MODULES = 64;

    private final BiConsumer<String, AtomicReference<HealthSnapshot>> binder;
    private final Redactor redactor;
    private final Clock clock;
    private final ConcurrentHashMap<String, AtomicReference<HealthSnapshot>>
            entries = new ConcurrentHashMap<>();
    private final AtomicReference<HotConfig> config =
            new AtomicReference<>(HotConfig.defaults());

    public DefaultHealthSnapshotRegistry(
            MeterRegistry registry, Redactor redactor, Clock clock) {
        MeterRegistry reg = Objects.requireNonNull(registry, "registry");
        this.redactor = Objects.requireNonNull(redactor, "redactor");
        this.clock = Objects.requireNonNull(clock, "clock");
        reg.config().meterFilter(highCardinalityTagGuard());
        this.binder = (mod, ref) -> bindGauges(reg, mod, ref);
    }

    /** Part 30 Micrometer filter rejecting forbidden high-cardinality tags. */
    public static MeterFilter highCardinalityTagGuard() {
        return new MeterFilter() {
            @Override
            public MeterFilterReply accept(Meter.Id id) {
                for (Tag tag : id.getTags()) {
                    String key = tag.getKey().toLowerCase(Locale.ROOT);
                    if (FORBIDDEN_METRIC_TAGS.contains(key)) {
                        throw new IllegalArgumentException(
                                "Forbidden high-cardinality metric tag: "
                                        + key);
                    }
                }
                return MeterFilterReply.NEUTRAL;
            }
        };
    }

    @Override
    public synchronized void reportHealth(
            String module, HealthState state, long lagSeconds,
            long backlogCount, String rawDetail) {
        String safeDetail = redactor.redactText(
                Objects.requireNonNull(rawDetail, "rawDetail"));
        HealthSnapshot snap = new HealthSnapshot(
                module, state, lagSeconds, backlogCount,
                clock.instant(), safeDetail);
        AtomicReference<HealthSnapshot> existing = entries.get(module);
        if (existing != null) {
            existing.set(snap);
            return;
        }
        if (entries.size() >= MAX_MODULES) {
            throw new IllegalStateException("module health registry full");
        }
        AtomicReference<HealthSnapshot> ref = new AtomicReference<>(snap);
        entries.put(module, ref);
        binder.accept(module, ref);
    }

    private static void bindGauges(
            MeterRegistry reg, String mod,
            AtomicReference<HealthSnapshot> ref) {
        Gauge.builder("meanders.observability.module.health.state", ref,
                r -> r.get().state().code())
                .tag("module", mod).register(reg);
        Gauge.builder("meanders.observability.module.lag.seconds", ref,
                r -> r.get().lagSeconds())
                .tag("module", mod).register(reg);
        Gauge.builder("meanders.observability.module.backlog.count", ref,
                r -> r.get().backlogCount())
                .tag("module", mod).register(reg);
    }

    @Override
    public Map<String, HealthSnapshot> snapshots() {
        Map<String, HealthSnapshot> copy = new HashMap<>();
        entries.forEach((k, v) -> copy.put(k, v.get()));
        return Map.copyOf(copy);
    }

    @Override
    public void pushConfig(HotConfig next) {
        config.set(Objects.requireNonNull(next, "next"));
    }

    @Override
    public HotConfig currentConfig() { return config.get(); }
}
