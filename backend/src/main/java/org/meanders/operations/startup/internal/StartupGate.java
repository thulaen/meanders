// REQ: REQ-29-002
// REQ: REQ-29-007
package org.meanders.operations.startup.internal;

import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import org.flywaydb.core.Flyway;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;
import org.meanders.operations.startup.api.StartupReport;
import org.meanders.operations.startup.api.StartupRequest;
import org.meanders.settings.api.StartupSettingsResolver;

/**
 * Walking-skeleton startup gate: resolve and validate settings,
 * load required secrets fail-closed, then migrate each module
 * schema in layer order. A resolve or secrets refusal returns
 * typed before any later phase runs, so a refused start leaves
 * zero migrations and opens zero listeners. (A mid-migration
 * failure keeps the applied prefix in Flyway history.)
 */
public final class StartupGate {

    /** Part 28 name for startup secret-decrypt failure. */
    static final String SECRET_DECRYPT_FAILED =
            "SecurityError.SecretDecryptFailed";

    /** Loader code meaning the file is still ciphertext. */
    static final String STILL_CIPHERTEXT = "security.secret.corrupted";

    /** Creates a stateless helper (all behaviour is static). */
    public StartupGate() {
    }

    /** Runs resolve, secrets, then migration, in that order. */
    public static Result<StartupReport> start(
            StartupRequest request) {
        Objects.requireNonNull(request, "request");
        return StartupSettingsResolver.resolve(
                request.registry(), request.validator(),
                request.envValues(), request.dbValues(),
                request.deprecatedToReplacement())
                .flatMap(resolution ->
                        loadSecrets(request, resolution))
                .flatMap(resolution ->
                        migrate(request, resolution));
    }

    private static Result<StartupSettingsResolver.Resolution>
            loadSecrets(StartupRequest request,
                    StartupSettingsResolver.Resolution resolution) {
        if (request.requiredSecrets().isEmpty()) {
            return Result.ok(resolution);
        }
        return request.secretLoader()
                .load(request.secretDir(),
                        request.requiredSecrets())
                .map(ignored -> resolution)
                .mapError(StartupGate::mapSecretError);
    }

    static DomainError mapSecretError(DomainError error) {
        Objects.requireNonNull(error, "error");
        if (STILL_CIPHERTEXT
                .equals(error.eventCode().value())) {
            return new DomainError.AuthFailed(
                    ErrorCode.of(SECRET_DECRYPT_FAILED),
                    "Startup secrets are undecryptable; "
                            + "refusing to start");
        }
        return error;
    }

    private static Result<StartupReport> migrate(
            StartupRequest request,
            StartupSettingsResolver.Resolution resolution) {
        if (!request.migrates()) {
            return Result.ok(new StartupReport(
                    resolution.settings(),
                    resolution.warnings(), List.of()));
        }
        List<StartupReport.ModuleMigration> applied =
                new ArrayList<>();
        for (var entry : request.moduleLocations().entrySet()) {
            int count = Flyway.configure()
                    .dataSource(request.dataSource())
                    .schemas(entry.getKey())
                    .locations(entry.getValue())
                    .load()
                    .migrate()
                    .migrationsExecuted;
            applied.add(new StartupReport.ModuleMigration(
                    entry.getKey(), count));
        }
        return Result.ok(new StartupReport(
                resolution.settings(), resolution.warnings(),
                List.copyOf(applied)));
    }
}
