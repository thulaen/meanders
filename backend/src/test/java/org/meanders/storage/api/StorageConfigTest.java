// REQ: REQ-04-069
// REQ: REQ-04-075
// REQ: REQ-15-118
// REQ: REQ-32-001
// REQ: REQ-33-002
// REQ: REQ-33-007
package org.meanders.storage.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.meanders.storage.internal.DefaultConnectionBudget;
import org.meanders.storage.internal.FlywayLocations;

/** Unit tests for StorageConfig validation. */
class StorageConfigTest {

    private static StorageConfig valid() {
        return new StorageConfig(
                DefaultConnectionBudget.canonical(),
                30_000, 5_000, 60_000, FlywayLocations.all());
    }

    @Test
    void acceptsCanonicalBudgetAndLocations() {
        StorageConfig config = valid();
        assertThat(config.statementTimeoutMs()).isEqualTo(30_000);
        assertThat(config.lockTimeoutMs()).isEqualTo(5_000);
        assertThat(config.idleInTxnTimeoutMs()).isEqualTo(60_000);
        assertThat(config.flywayLocations()).hasSize(5);
        assertThat(config.budget().total()).isEqualTo(30);
    }

    @Test
    void recordsCompareByValue() {
        assertThat(valid()).isEqualTo(valid());
        assertThat(valid().hashCode()).isEqualTo(valid().hashCode());
        assertThat(valid().toString())
                .contains("statementTimeoutMs");
        assertThat(valid()).isNotEqualTo(new StorageConfig(
                DefaultConnectionBudget.canonical(),
                30_001, 5_000, 60_000, FlywayLocations.all()));
        assertThat(valid()).isNotEqualTo("other");
    }

    @Test
    void rejectsTimeoutsOutside1To600000() {
        assertThatThrownBy(() -> new StorageConfig(
                DefaultConnectionBudget.canonical(),
                0, 5_000, 60_000, FlywayLocations.all()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new StorageConfig(
                DefaultConnectionBudget.canonical(),
                30_000, 600_001, 60_000, FlywayLocations.all()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new StorageConfig(
                DefaultConnectionBudget.canonical(),
                30_000, 5_000, -1, FlywayLocations.all()))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void acceptsBoundaryTimeouts() {
        StorageConfig config = new StorageConfig(
                DefaultConnectionBudget.canonical(),
                1, 600_000, 1, FlywayLocations.all());
        assertThat(config.statementTimeoutMs()).isEqualTo(1);
        assertThat(config.lockTimeoutMs()).isEqualTo(600_000);
        assertThat(config.idleInTxnTimeoutMs()).isEqualTo(1);
    }

    @Test
    void rejectsEmptyLocations() {
        assertThatThrownBy(() -> new StorageConfig(
                DefaultConnectionBudget.canonical(),
                30_000, 5_000, 60_000, List.of()))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBadLocationEntries() {
        List<String> nullEntry = new ArrayList<>();
        nullEntry.add(null);
        assertThatThrownBy(() -> new StorageConfig(
                DefaultConnectionBudget.canonical(),
                30_000, 5_000, 60_000, nullEntry))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new StorageConfig(
                DefaultConnectionBudget.canonical(),
                30_000, 5_000, 60_000, List.of("   ")))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new StorageConfig(
                DefaultConnectionBudget.canonical(),
                30_000, 5_000, 60_000,
                List.of("db/migration/settings")))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
