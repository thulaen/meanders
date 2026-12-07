// REQ: REQ-30-007
// REQ: REQ-30-008
package org.meanders.operations.alerts.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;
import org.meanders.operations.alerts.api.Alert;
import org.meanders.operations.alerts.api.AlertRule;
import org.meanders.operations.alerts.api.AlertRule.Severity;

/** In-process evaluator: breach, skip, stamp. */
class InProcessAlertEvaluatorTest {

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");
    private static final Clock CLOCK = Clock.fixed(
            NOW, ZoneOffset.UTC);

    private static final AlertRule RULE = new AlertRule(
            "DiskSpaceStop", "storage.free_ratio",
            0.05, Severity.P0, "runbook-disk");

    @Test
    void breachAtOrAboveThresholdFires() {
        InProcessAlertEvaluator evaluator =
                new InProcessAlertEvaluator(CLOCK);
        List<Alert> fired = evaluator.evaluate(
                List.of(RULE),
                Map.of("storage.free_ratio", 0.05));
        assertThat(fired).hasSize(1);
        Alert alert = fired.get(0);
        assertThat(alert.ruleId())
                .isEqualTo("DiskSpaceStop");
        assertThat(alert.severity())
                .isEqualTo(Severity.P0);
        assertThat(alert.observedValue())
                .isEqualTo(0.05);
        assertThat(alert.evaluatedAt()).isEqualTo(NOW);
    }

    @Test
    void belowThresholdStaysSilent() {
        InProcessAlertEvaluator evaluator =
                new InProcessAlertEvaluator(CLOCK);
        assertThat(evaluator.evaluate(List.of(RULE),
                Map.of("storage.free_ratio", 0.04)))
                .isEmpty();
    }

    @Test
    void missingGaugeSkipsWithoutAlert() {
        InProcessAlertEvaluator evaluator =
                new InProcessAlertEvaluator(CLOCK);
        assertThat(evaluator.evaluate(List.of(RULE),
                Map.of("other.gauge", 99.0))).isEmpty();
        assertThat(evaluator.evaluate(List.of(),
                Map.of("storage.free_ratio", 1.0)))
                .isEmpty();
    }

    @Test
    @NullUnmarked
    void nullRuleFailsFast() {
        InProcessAlertEvaluator evaluator =
                new InProcessAlertEvaluator(CLOCK);
        List<AlertRule> rules = new ArrayList<>(
                List.of(RULE));
        rules.add(null);
        assertThatThrownBy(() -> evaluator.evaluate(
                rules,
                Map.of("storage.free_ratio", 1.0)))
                .isInstanceOf(
                        NullPointerException.class);
        assertThatThrownBy(() -> evaluator.evaluate(
                null, Map.of("storage.free_ratio",
                        1.0)))
                .isInstanceOf(
                        NullPointerException.class);
        assertThatThrownBy(() -> evaluator.evaluate(
                List.of(RULE), null))
                .isInstanceOf(
                        NullPointerException.class);
    }

    @Test
    void severitiesMapOntoFiredAlerts() {
        AlertRule warning = new AlertRule("w", "g",
                1.0, Severity.WARNING, "rb");
        AlertRule critical = new AlertRule("c", "g",
                1.0, Severity.P1, "rb");
        InProcessAlertEvaluator evaluator =
                new InProcessAlertEvaluator(CLOCK);
        List<Alert> fired = evaluator.evaluate(
                List.of(warning, critical),
                Map.of("g", 2.0));
        assertThat(fired)
                .extracting(Alert::severity)
                .containsExactly(Severity.WARNING,
                        Severity.P1);
    }

    @Test
    @NullUnmarked
    void rulesRejectInvalidConstruction() {
        assertThatThrownBy(() -> new AlertRule("",
                "g", 1.0, Severity.P0, "rb"))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(() -> new AlertRule("r",
                " ", 1.0, Severity.P0, "rb"))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(() -> new AlertRule("r",
                "g", Double.NaN, Severity.P0, "rb"))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(() -> new AlertRule("r",
                "g", 1.0, Severity.P0, ""))
                .isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(() -> new Alert("",
                Severity.P0, 1.0, NOW)).isInstanceOf(
                        IllegalArgumentException.class);
        assertThatThrownBy(
                () -> new InProcessAlertEvaluator(
                        null))
                .isInstanceOf(
                        NullPointerException.class);
    }

    @Test
    void nanGaugeReadsAsNoSignal() {
        InProcessAlertEvaluator evaluator =
                new InProcessAlertEvaluator(CLOCK);
        assertThat(evaluator.evaluate(List.of(RULE),
                Map.of("storage.free_ratio",
                        Double.NaN)))
                .isEmpty();
    }
}
