// REQ: REQ-04-069
// REQ: REQ-04-075
// REQ: REQ-15-122
// REQ: REQ-29-023
package org.meanders.storage.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.LinkedHashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;

/** Unit tests for ConnectionBudget validation and shares. */
class ConnectionBudgetTest {

    private static Map<String, Integer> part34Map() {
        Map<String, Integer> maxima = new LinkedHashMap<>();
        maxima.put("app", 8);
        maxima.put("worker", 4);
        maxima.put("temporal_default", 6);
        maxima.put("temporal_visibility", 6);
        maxima.put("aegis", 2);
        maxima.put("backup", 2);
        maxima.put("admin", 2);
        return maxima;
    }

    @Test
    void canonicalSplitTotalsThirty() {
        var budget = new ConnectionBudget(part34Map(), 30);
        assertThat(budget.total()).isEqualTo(30);
        assertThat(budget.shareFor("app")).isEqualTo(8);
        assertThat(budget.shareFor("worker")).isEqualTo(4);
        assertThat(budget.shareFor("temporal_default"))
                .isEqualTo(6);
        assertThat(budget.shareFor("temporal_visibility"))
                .isEqualTo(6);
        assertThat(budget.shareFor("aegis")).isEqualTo(2);
        assertThat(budget.shareFor("backup")).isEqualTo(2);
        assertThat(budget.shareFor("admin")).isEqualTo(2);
        assertThat(budget.maxConnections()).isEqualTo(30);
    }

    @Test
    void recordsCompareByValue() {
        var budget = new ConnectionBudget(part34Map(), 30);
        assertThat(budget)
                .isEqualTo(new ConnectionBudget(part34Map(), 30));
        assertThat(budget.hashCode()).isEqualTo(
                new ConnectionBudget(part34Map(), 30).hashCode());
        assertThat(budget.toString()).contains("app");
        assertThat(budget).isNotEqualTo(
                new ConnectionBudget(Map.of("app", 8), 30));
        assertThat(budget).isNotEqualTo(
                new ConnectionBudget(part34Map(), 31));
        assertThat(budget).isNotEqualTo("other");
    }

    @Test
    void rejectsEmptyMaxima() {
        assertThatThrownBy(
                () -> new ConnectionBudget(Map.of(), 30))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBlankClientNames() {
        Map<String, Integer> nullKey = new LinkedHashMap<>();
        nullKey.put(null, 8);
        assertThatThrownBy(
                () -> new ConnectionBudget(nullKey, 30))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ConnectionBudget(
                Map.of("  ", 8), 30))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsNonPositiveShares() {
        Map<String, Integer> nullShare = new LinkedHashMap<>();
        nullShare.put("app", null);
        assertThatThrownBy(
                () -> new ConnectionBudget(nullShare, 30))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ConnectionBudget(
                Map.of("app", 0), 30))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ConnectionBudget(
                Map.of("app", -1), 30))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsMaxConnectionsOutside28To32() {
        assertThatThrownBy(() -> new ConnectionBudget(
                part34Map(), 27))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ConnectionBudget(
                part34Map(), 33))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsTotalsAboveBudgetOrMaximum() {
        assertThatThrownBy(() -> new ConnectionBudget(
                Map.of("a", 20, "b", 11), 32))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ConnectionBudget(
                Map.of("a", 20, "b", 9), 28))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsUnknownShareClient() {
        var budget = new ConnectionBudget(part34Map(), 30);
        assertThatThrownBy(() -> budget.shareFor("nope"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void acceptsBoundaryMaxConnections() {
        assertThat(new ConnectionBudget(
                Map.of("app", 20, "worker", 8), 28).total())
                .isEqualTo(28);
        assertThat(new ConnectionBudget(part34Map(), 32)
                .maxConnections()).isEqualTo(32);
    }
}
