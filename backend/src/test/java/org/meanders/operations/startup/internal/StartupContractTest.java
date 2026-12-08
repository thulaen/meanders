// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.operations.startup.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;
import org.meanders.operations.startup.api.StartupReport;
import org.meanders.operations.startup.api.StartupRequest;
import org.meanders.security.api.SecretLoaders;
import org.meanders.settings.api.SettingRegistries;

/**
 * Startup value records and helpers reject blank,
 * out-of-range, and null input fail-fast.
 */
class StartupContractTest {

    @Test
    @NullUnmarked
    void recordsAndHelpersRejectBadInput() {
        var registry = SettingRegistries.defaults();
        var validator =
                SettingRegistries.validator(registry);
        var loader = SecretLoaders.tmpfs();
        assertThatThrownBy(() -> new StartupRequest(null,
                validator, loader, Map.of(), Map.of(),
                Map.of(), Map.of(), Path.of("secrets"),
                Set.of(), null)).isInstanceOf(
                        NullPointerException.class);
        assertThatThrownBy(() -> new StartupReport(null,
                List.of(), List.of()))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(
                () -> new StartupReport.ModuleMigration(
                        null, 0))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(
                () -> new StartupReport.ModuleMigration(
                        "settings", -1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThat(new StartupReport.ModuleMigration(
                "settings", 0).applied()).isZero();
        assertThat(new StartupGate()).isNotNull();
        assertThatThrownBy(() -> StartupGate
                .mapSecretError(null))
                .isInstanceOf(NullPointerException.class);
        assertThat(SettingRegistries.defaults()).isNotNull();
        assertThat(SecretLoaders.tmpfs()).isNotNull();
    }
}
