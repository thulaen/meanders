// REQ: REQ-27-009
package org.meanders.settings.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.meanders.settings.api.CheckpointRetentionPolicy.Entry;
import org.meanders.settings.internal.DefaultSettingRegistry;
import org.meanders.settings.internal.DefaultSettingsValidator;

/** Tests for CheckpointRetentionPolicy (Part 27 Test case 16, Edge case 7). */
class CheckpointRetentionPolicyTest {

    private static final Instant NOW = Instant.parse("2026-12-06T12:00:00Z");

    private static ValidatedSettings defaultSettings() {
        var reg = new DefaultSettingRegistry();
        return new DefaultSettingsValidator(reg)
                .validateAll(reg.defaults()).orElseThrow();
    }

    @Test
    void keepsLatestMinRunsWhenAllCheckpointsAreOlderThanRetentionDays() {
        ValidatedSettings settings = defaultSettings();
        List<Entry> entries = List.of(
                new Entry("cp-old-1", Instant.parse("2026-09-01T00:00:00Z"),
                        true),
                new Entry("cp-old-2", Instant.parse("2026-09-10T00:00:00Z"),
                        true),
                new Entry("cp-old-fail",
                        Instant.parse("2026-10-05T00:00:00Z"), false),
                new Entry("cp-old-3", Instant.parse("2026-10-01T00:00:00Z"),
                        true),
                new Entry("cp-old-4", Instant.parse("2026-10-10T00:00:00Z"),
                        true));

        var decision = CheckpointRetentionPolicy.evaluate(
                entries, settings, NOW);

        assertThat(decision.keepIds())
                .containsExactlyInAnyOrder("cp-old-2", "cp-old-3", "cp-old-4");
        assertThat(decision.deleteIds())
                .containsExactlyInAnyOrder("cp-old-1", "cp-old-fail");
    }

    @Test
    void keepsAllCheckpointsWithinRetentionWindowAndFewerThanMinRuns() {
        ValidatedSettings settings = defaultSettings();
        List<Entry> entries = List.of(
                new Entry("cp-recent", Instant.parse("2026-11-15T00:00:00Z"),
                        false),
                new Entry("cp-old-ok", Instant.parse("2026-08-01T00:00:00Z"),
                        true),
                new Entry("cp-boundary",
                        Instant.parse("2026-11-06T12:00:00Z"), false));

        var decision = CheckpointRetentionPolicy.evaluate(
                entries, settings, NOW);

        assertThat(decision.keepIds()).containsExactlyInAnyOrder(
                "cp-recent", "cp-old-ok", "cp-boundary");
        assertThat(decision.deleteIds()).isEmpty();
        assertThatThrownBy(() -> new Entry("  ", NOW, true))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
