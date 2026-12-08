// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.operations.startup.internal;

import com.google.common.base.Splitter;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeSet;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.operations.startup.api.StartupRequest;
import org.meanders.security.api.SecretLoaders;
import org.meanders.settings.api.SettingRegistries;
import org.meanders.settings.api.SettingValue;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.SpringApplicationRunListener;
import org.springframework.boot.bootstrap.ConfigurableBootstrapContext;
import org.springframework.core.env.ConfigurableEnvironment;

/**
 * Fail-fast startup listener: resolves and validates settings
 * plus required secrets before any context, migration, or HTTP
 * listener exists. A refusal throws, so the JVM exits non-zero
 * with zero partial migrations and zero open ports.
 */
public final class StartupApplicationListener
        implements SpringApplicationRunListener {

    /** System property naming the tmpfs secrets directory. */
    static final String SECRETS_DIR_PROPERTY = "meanders.secrets.dir";

    /** Comma-separated required secret names (empty means none). */
    static final String REQUIRED_SECRETS_PROPERTY =
            "meanders.required.secrets";

    /** Fallback tmpfs secrets directory (matches compose). */
    static final String DEFAULT_SECRETS_DIR = "/run/secrets";

    /**
     * Listener constructor required by the Spring Boot SPI.
     * Neither argument is retained; validation needs only the
     * environment passed to {@link #environmentPrepared}.
     */
    public StartupApplicationListener(SpringApplication application,
            String[] args) {
        Objects.requireNonNull(application, "application");
        Objects.requireNonNull(args, "args");
    }

    @Override
    public void environmentPrepared(
            ConfigurableBootstrapContext bootstrapContext,
            ConfigurableEnvironment environment) {
        Objects.requireNonNull(environment, "environment");
        var registry = SettingRegistries.defaults();
        var validator = SettingRegistries.validator(registry);
        Result<Map<String, SettingValue>> env =
                EnvSettingsReader.read(registry,
                        key -> environment.getProperty(key,
                                String.class, ""));
        if (env.isErr()) {
            DomainError envErr =
                    env.errorOption().orElseThrow();
            throw failure(envErr.eventCode().value()
                    + ": " + envErr.summary());
        }
        Map<String, SettingValue> merged = new HashMap<>(
                registry.defaults());
        merged.putAll(env.valueOption().orElseThrow());
        var request = new StartupRequest(registry, validator,
                SecretLoaders.tmpfs(), merged, Map.of(),
                Map.of(), Map.of(), secretsDir(environment),
                requiredSecrets(environment), null);
        Result<?> report = StartupGate.start(request);
        if (report.isErr()) {
            DomainError reportErr =
                    report.errorOption().orElseThrow();
            throw failure(reportErr.eventCode().value()
                    + ": " + reportErr.summary());
        }
    }

    private static Path secretsDir(
            ConfigurableEnvironment environment) {
        String dir = environment.getProperty(
                SECRETS_DIR_PROPERTY, DEFAULT_SECRETS_DIR);
        return Path.of(Objects.requireNonNull(dir, "dir"));
    }

    private static Set<String> requiredSecrets(
            ConfigurableEnvironment environment) {
        String raw = Objects.requireNonNullElse(
                environment.getProperty(
                        REQUIRED_SECRETS_PROPERTY, ""),
                "");
        Set<String> out = new TreeSet<>();
        for (String part : Splitter.on(',').trimResults()
                .omitEmptyStrings().split(raw)) {
            out.add(part);
        }
        return Set.copyOf(out);
    }

    private static IllegalStateException failure(String detail) {
        return new IllegalStateException(
                "Meanders startup refused: " + detail);
    }
}
