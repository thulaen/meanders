// REQ: REQ-04-069
// REQ: REQ-15-010
// REQ: REQ-15-113
// REQ: REQ-28-009
package org.meanders.storage.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.Map;
import org.junit.jupiter.api.Test;

/** Unit tests for the canonical 30-connection budget. */
class DefaultConnectionBudgetTest {

    @Test
    void canonicalMatchesPart34Proof() {
        assertThat(new DefaultConnectionBudget()).isNotNull();
        var canonical = DefaultConnectionBudget.canonical();
        assertThat(canonical.total()).isEqualTo(30);
        assertThat(canonical.maxConnections()).isEqualTo(30);
        assertThat(canonical.shareFor("app")).isEqualTo(8);
        assertThat(canonical.shareFor("worker")).isEqualTo(4);
        assertThat(canonical.shareFor("temporal_default"))
                .isEqualTo(6);
        assertThat(canonical.shareFor("temporal_visibility"))
                .isEqualTo(6);
        assertThat(canonical.shareFor("aegis")).isEqualTo(2);
        assertThat(canonical.shareFor("backup")).isEqualTo(2);
        assertThat(canonical.shareFor("admin")).isEqualTo(2);
    }

    @Test
    void validateAcceptsCanonicalBudget() {
        var result = DefaultConnectionBudget.validate(
                DefaultConnectionBudget.canonical().maxima(), 30);
        assertThat(result.isOk()).isTrue();
        assertThat(result.isErr()).isFalse();
        assertThat(result.orElseThrow().total()).isEqualTo(30);
    }

    @Test
    void validateReportsViolationAsError() {
        var result = DefaultConnectionBudget.validate(
                Map.of("a", 20, "b", 11), 32);
        assertThat(result.isErr()).isTrue();
        assertThat(result.isOk()).isFalse();
        assertThat(result.errorOption()).isPresent();
        assertThat(result.errorOption().orElseThrow()
                .eventCode().value())
                .isEqualTo("STORAGE.INVALID_BUDGET");
    }

    @Test
    void validateMapsEmptyAndBlankToError() {
        var empty = DefaultConnectionBudget.validate(
                Map.of(), 30);
        assertThat(empty.isErr()).isTrue();
        Map<String, Integer> blank = new java.util.LinkedHashMap<>();
        blank.put("  ", 8);
        assertThat(DefaultConnectionBudget.validate(
                blank, 30).isErr()).isTrue();
        Map<String, Integer> nullShare = new java.util.LinkedHashMap<>();
        nullShare.put("app", null);
        assertThat(DefaultConnectionBudget.validate(
                nullShare, 30).isErr()).isTrue();
    }

    @Test
    void validateMapsNullToError() {
        var result = DefaultConnectionBudget.validate(null, 30);
        assertThat(result.isErr()).isTrue();
        assertThat(result.errorOption().orElseThrow()
                .eventCode().value())
                .isEqualTo("STORAGE.INVALID_BUDGET");
    }
}
