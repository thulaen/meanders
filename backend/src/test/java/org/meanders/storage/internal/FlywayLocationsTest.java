// REQ: REQ-25-001
// REQ: REQ-29-021
// REQ: REQ-32-001
package org.meanders.storage.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;

/** Unit tests for per-module Flyway locations. */
class FlywayLocationsTest {

    @Test
    void listsAllModuleLocationsInLayerOrder() {
        assertThat(new FlywayLocations()).isNotNull();
        assertThat(FlywayLocations.all()).containsExactly(
                "classpath:db/migration/settings",
                "classpath:db/migration/observability",
                "classpath:db/migration/outbox",
                "classpath:db/migration/jobs",
                "classpath:db/migration/operations");
    }

    @Test
    void buildsSingleModuleLocation() {
        assertThat(FlywayLocations.forModule("settings"))
                .isEqualTo("classpath:db/migration/settings");
        assertThat(FlywayLocations.forModule("outbox"))
                .startsWith(FlywayLocations.PREFIX);
    }

    @Test
    void rejectsBlankModule() {
        assertThatThrownBy(
                () -> FlywayLocations.forModule("  "))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsBadModuleShapes() {
        // Null modules are rejected by requireNonNull; direct-null
        // calls do not compile under NullAway, so only the
        // testable shapes are asserted here.
        assertThatThrownBy(
                () -> FlywayLocations.forModule("Settings"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> FlywayLocations.forModule("1x"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsTraversalModule() {
        assertThatThrownBy(
                () -> FlywayLocations.forModule("../evil"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(
                () -> FlywayLocations.forModule("a b"))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
