// REQ: REQ-30-007
// REQ: REQ-30-008
package org.meanders.operations.alerts.internal;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import org.meanders.operations.alerts.api.Alert;
import org.meanders.operations.alerts.api.AlertRule;

/**
 * In-process alert evaluator used while
 * prometheus is stopped (REQ-30-008). Pure
 * apart from the injected Clock timestamps.
 */
public final class InProcessAlertEvaluator {

    private final Clock clock;

    public InProcessAlertEvaluator(Clock clock) {
        this.clock = Objects.requireNonNull(clock,
                "clock");
    }

    /**
     * Fires when a gauge reads at or above its
     * threshold. Gauges with no reading are
     * skipped and never alert; NaN readings count
     * as no reading (unknown is not an alert).
     * Null rules fail fast with NullPointerException.
     */
    public List<Alert> evaluate(List<AlertRule> rules,
            Map<String, Double> gauges) {
        Objects.requireNonNull(rules, "rules");
        Objects.requireNonNull(gauges, "gauges");
        Instant now = Instant.now(clock);
        List<Alert> fired = new ArrayList<>();
        for (AlertRule rule : rules) {
            Objects.requireNonNull(rule, "rule");
            Double value = gauges.get(
                    rule.gaugeName());
            if (value == null || value.isNaN()) {
                continue;
            }
            if (value >= rule.threshold()) {
                fired.add(new Alert(rule.id(),
                        rule.severity(), value, now));
            }
        }
        return List.copyOf(fired);
    }
}
