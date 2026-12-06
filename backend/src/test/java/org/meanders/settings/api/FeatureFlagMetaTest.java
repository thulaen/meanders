// REQ: REQ-27-008
// REQ: REQ-32-006
package org.meanders.settings.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;
import org.meanders.settings.api.FeatureFlagMeta.Lifecycle;
import org.meanders.settings.api.FeatureFlagMeta.Stage;

/** Unit tests for FeatureFlagMeta and Lifecycle invariants. */
class FeatureFlagMetaTest {

    @Test
    void validatesLifecycleDatesExtensionsAndBlankMetadataFields() {
        var baseDate = LocalDate.of(2027, 3, 31);
        var extDate = LocalDate.of(2027, 6, 30);

        var basic = new Lifecycle(Stage.INTRODUCE, true, baseDate, null, null);
        assertThat(basic.effectiveRemovalDate()).isEqualTo(baseDate);
        assertThat(basic.m110KillSwitchRequired()).isTrue();
        assertThat(Stage.values()).containsExactly(
                Stage.INTRODUCE, Stage.VERIFY, Stage.GRADUATE_AND_REMOVE);

        var extended = new Lifecycle(
                Stage.VERIFY, false, baseDate, "ADR-0099", extDate);
        assertThat(extended.effectiveRemovalDate()).isEqualTo(extDate);

        var meta = new FeatureFlagMeta(
                "knowledge.graphrag", "knowledge", "GraphRAG", extended);
        assertThat(meta.key()).isEqualTo("knowledge.graphrag");
        assertThat(meta.ownerModule()).isEqualTo("knowledge");
        assertThat(meta.purpose()).isEqualTo("GraphRAG");

        assertThatThrownBy(() -> new Lifecycle(
                Stage.VERIFY, false, baseDate, "bad-adr", extDate))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Lifecycle(
                Stage.VERIFY, false, baseDate, "ADR-0099", null))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Lifecycle(
                Stage.VERIFY, false, baseDate, "ADR-0099", baseDate))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Lifecycle(
                Stage.VERIFY, false, baseDate, null, extDate))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new FeatureFlagMeta(" ", "k", "p", basic))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new FeatureFlagMeta("k", " ", "p", basic))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new FeatureFlagMeta("k", "k", " ", basic))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
