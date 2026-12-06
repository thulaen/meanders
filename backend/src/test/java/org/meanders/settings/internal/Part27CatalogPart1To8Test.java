// REQ: REQ-27-001
package org.meanders.settings.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.List;
import java.util.Objects;
import org.junit.jupiter.api.Test;
import org.meanders.settings.api.SettingConstraint.IntListRange;
import org.meanders.settings.api.SettingPolicy.ChangeAuthority;
import org.meanders.settings.api.SettingPolicy.Meta;
import org.meanders.settings.api.SettingPolicy.RangeStatus;
import org.meanders.settings.api.SettingPolicy.RestartPolicy;
import org.meanders.settings.api.SettingSpec;
import org.meanders.settings.api.SettingValue.BoolVal;
import org.meanders.settings.api.SettingValue.FlagVal;
import org.meanders.settings.api.SettingValue.IntListVal;

/** Verifies Part 1-8 catalog entries and SettingBuilder invariants. */
class Part27CatalogPart1To8Test {

    @Test
    void registersAll81Part1To8SettingsWithValidDefaultsAndMetadata() {
        var builder = new SettingBuilder();
        Part27CatalogPart1To8.register(builder);
        var map = builder.build();

        assertThat(map).hasSize(81);
        long flagCount = map.values().stream()
                .filter(SettingSpec::isFlag).count();
        assertThat(flagCount).isEqualTo(14L);
        for (SettingSpec spec : map.values()) {
            assertThat(spec.ownerPart()).isBetween(1, 8);
            assertThat(spec.constraint().accepts(spec.defaultValue())).isTrue();
            if (spec.isFlag()) {
                assertThat(spec.defaultValue()).isEqualTo(new FlagVal(false));
                assertThat(spec.meta().unit()).isEqualTo("flag");
            }
        }
        assertCriticalAuthoritiesAndStatuses(map);
    }

    private static void assertCriticalAuthoritiesAndStatuses(
            java.util.Map<String, SettingSpec> map) {
        var dim = Objects.requireNonNull(map.get("knowledge.embeddings.dim"));
        assertThat(dim.meta().policy().authority())
                .isEqualTo(ChangeAuthority.OWNER_ADR);
        assertThat(dim.meta().policy().restart())
                .isEqualTo(RestartPolicy.RESTART_REQUIRED);
        var skew = Objects.requireNonNull(
                map.get("worker.clock_skew_max_seconds"));
        assertThat(skew.meta().policy().authority())
                .isEqualTo(ChangeAuthority.OPERATOR);
        var did = Objects.requireNonNull(map.get("evidence.did.window_weeks"));
        assertThat(did.meta().policy().rangeStatus())
                .isEqualTo(RangeStatus.STATED);
        assertThat(Objects.requireNonNull(
                map.get("ranking.autotuner.pareto_point")).meta().unit())
                .isEqualTo("preset");
        assertThat(Objects.requireNonNull(
                map.get("retrieval.sparse.batch_mode")).meta().unit())
                .isEqualTo("mode");
    }

    @Test
    void builderSupportsBoolCustomAndRejectsDuplicates() {
        var builder = new SettingBuilder();
        builder.bool("resources.agent_active_pause_extra_jobs", 34, true,
                SettingBuilder.O_H_A);
        builder.custom("retry.delays_seconds", 22,
                new IntListVal(List.of(5, 15, 45, 120)),
                new IntListRange(0, 9, 1, 3600, false),
                new Meta("seconds", SettingBuilder.O_H_P));
        var map = builder.build();
        assertThat(Objects.requireNonNull(
                map.get("resources.agent_active_pause_extra_jobs"))
                .defaultValue()).isEqualTo(new BoolVal(true));

        assertThatThrownBy(() -> builder.bool(
                "resources.agent_active_pause_extra_jobs", 34, false,
                SettingBuilder.O_H_A))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("duplicate key");
    }
}
