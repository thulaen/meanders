// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.operations.startup.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.catchThrowable;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.PosixFilePermissions;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.meanders.MeandersApplication;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.bootstrap.DefaultBootstrapContext;
import org.springframework.mock.env.MockEnvironment;

/**
 * The startup listener fails fast on bad env values and
 * undecryptable secrets, and passes clean defaults through.
 */
class StartupListenerTest {

    @TempDir
    private Path tmp;

    private StartupApplicationListener listener() {
        return new StartupApplicationListener(
                new SpringApplication(
                        MeandersApplication.class),
                new String[0]);
    }

    private DefaultBootstrapContext bootstrap() {
        return new DefaultBootstrapContext();
    }

    private Path secretDir(String name, String secret)
            throws Exception {
        Path dir = tmp.resolve(name);
        Files.createDirectory(dir,
                PosixFilePermissions.asFileAttribute(
                        PosixFilePermissions.fromString(
                                "rwx------")));
        Path file = dir.resolve("pg_password");
        Files.write(file,
                secret.getBytes(StandardCharsets.UTF_8));
        Files.setPosixFilePermissions(file,
                PosixFilePermissions.fromString("rw-------"));
        return dir;
    }

    @Test
    void invalidEnvValueRefusesToStartNamingTheKey() {
        MockEnvironment env = new MockEnvironment()
                .withProperty("lease.heartbeat_seconds",
                        "not-a-number");
        assertThatThrownBy(() -> listener()
                .environmentPrepared(bootstrap(), env))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("SETTINGS.BAD_ENV_VALUE")
                .hasMessageContaining(
                        "lease.heartbeat_seconds");
    }

    @Test
    void invalidCrossFieldEnvRefusesToStartNamingBoth() {
        MockEnvironment env = new MockEnvironment()
                .withProperty("lease.heartbeat_seconds",
                        "35")
                .withProperty("lease.duration_seconds",
                        "60");
        assertThatThrownBy(() -> listener()
                .environmentPrepared(bootstrap(), env))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining(
                        "lease.heartbeat_seconds")
                .hasMessageContaining("duration_seconds");
    }

    @Test
    void corruptedSecretRefusesToStartWithoutLeak()
            throws Exception {
        String canary = "CANARY-SECRET-99-DO-NOT-LOG";
        Path dir = secretDir("tampered",
                "ENC[AES256_GCM," + canary);
        MockEnvironment env = new MockEnvironment()
                .withProperty(
                        StartupApplicationListener
                                .SECRETS_DIR_PROPERTY,
                        dir.toString())
                .withProperty(
                        StartupApplicationListener
                                .REQUIRED_SECRETS_PROPERTY,
                        "pg_password");
        Throwable thrown = catchThrowable(() -> listener()
                .environmentPrepared(bootstrap(), env));
        assertThat(thrown)
                .isInstanceOf(IllegalStateException.class);
        assertThat(thrown.getMessage()).contains(
                "SecurityError.SecretDecryptFailed");
        assertThat(thrown.getMessage())
                .doesNotContain(canary);
    }

    @Test
    void cleanDefaultsPassWithoutSecrets() {
        listener().environmentPrepared(bootstrap(),
                new MockEnvironment());
    }
}
