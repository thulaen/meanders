// REQ: REQ-29-002
// REQ: REQ-29-007
// REQ: REQ-29-020
// REQ: REQ-26-009
// REQ: REQ-34-005
// REQ: REQ-34-017
package org.meanders.bdd;

import static org.assertj.core.api.Assertions.assertThat;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.Set;
import javax.sql.DataSource;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.meanders.MeandersApplication;
import org.meanders.jobs.window.api.WindowEvent;
import org.meanders.jobs.window.api.WindowTarget;
import org.meanders.jobs.window.api.WindowTransition;
import org.meanders.jobs.window.internal.DegradationLadder;
import org.meanders.jobs.window.internal.DegradationLadder.LadderLevel;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.operations.startup.api.StartupReport;
import org.meanders.operations.startup.internal.StartupGate;
import org.meanders.settings.api.SettingValue;
import org.meanders.storage.internal.FlywayLocations;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.SpringBootTest.WebEnvironment;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.modulith.core.ApplicationModules;
import org.springframework.test.context.DynamicPropertySource;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;

/**
 * Slice 1 walking-skeleton BDD scenarios (Part 29 Journey 1 and
 * the Journey 14 ladder skeleton). Each scenario names its
 * Given/When/Then steps and runs against an isolated database
 * inside one shared PostgreSQL Testcontainer, so scenarios
 * stay order-independent.
 */
@Testcontainers
class Slice1WalkingSkeletonBddTest {

    /** Pinned postgres image, same digest as compose/data.yml. */
    static final DockerImageName POSTGRES_IMAGE_NAME =
            DockerImageName.parse("postgres:19@sha256:"
                    + "4ea94de574c17f0372722806c949757050fbb1cd7648410"
                    + "fe45d6bba275cc00e")
                    .asCompatibleSubstituteFor("postgres");

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");
    private static final Clock CLOCK =
            Clock.fixed(NOW, ZoneOffset.UTC);
    private static final Instant LATER = NOW.plusSeconds(30);

    @Container
    static final PostgreSQLContainer POSTGRES =
            new PostgreSQLContainer(POSTGRES_IMAGE_NAME);

    @TempDir
    static Path secretsHome;

    @Test
    void happyPath_startsThroughGateWithLayerOrderMigrations()
            throws Exception {
        // Given a valid settings file, a fresh database, and
        // every module registered in backend.
        Path secrets = Slice1Harness.secretDir(secretsHome,
                "happy", "smoke-secret");
        DataSource ds =
                Slice1Harness.freshDb(POSTGRES, "slic1happy");

        // When the startup gate runs.
        var res = StartupGate.start(Slice1Harness.request(Map.of(), secrets,
                Set.of("pg_password"), ds));

        // Then layer-order migrations applied per module and
        // module boundaries verify with zero cycles.
        assertThat(res.isOk()).isTrue();
        StartupReport report =
                res.valueOption().orElseThrow();
        assertThat(report.applied())
                .extracting(StartupReport.ModuleMigration::module)
                .containsExactlyElementsOf(FlywayLocations.MODULES);
        assertThat(FlywayLocations.MODULES).containsExactly(
                "settings", "observability", "outbox", "jobs",
                "operations");
        assertThat(Slice1Harness.moduleTableCount(ds)).isPositive();
        ApplicationModules modules = ApplicationModules
                .of(MeandersApplication.class);
        modules.verify();
    }

    @Test
    void invalidConfig_failsFastNamingBothSettingsWithZeroMigrations()
            throws Exception {
        // Given heartbeat 35 with duration 60, violating the
        // part 27 cross-field invariant, on a fresh database.
        DataSource ds = Slice1Harness.freshDb(POSTGRES, "slic1invalid");
        Map<String, SettingValue> env = Map.of(
                "lease.heartbeat_seconds",
                new SettingValue.IntVal(35),
                "lease.duration_seconds",
                new SettingValue.IntVal(60));

        // When the startup gate runs.
        var res = StartupGate.start(Slice1Harness.request(env,
                secretsHome, Set.of(), ds));

        // Then startup fails immediately with a typed error
        // naming both settings and zero migrations ran.
        assertThat(res.isErr()).isTrue();
        String summary = res.errorOption().orElseThrow()
                .summary();
        assertThat(summary)
                .contains("lease.heartbeat_seconds")
                .contains("duration_seconds");
        assertThat(Slice1Harness.moduleTableCount(ds)).isZero();
    }

    @Test
    void corruptedSecrets_failClosedWithSecretDecryptFailed()
            throws Exception {
        // Given a tampered SOPS/age file that is still
        // ciphertext on a fresh database.
        String canary = "CANARY-SECRET-BYTES-DO-NOT-LOG";
        Path secrets = Slice1Harness.secretDir(secretsHome, "tampered",
                "ENC[AES256_GCM," + canary);
        DataSource ds = Slice1Harness.freshDb(POSTGRES, "slic1corrupt");

        // When the startup gate runs.
        var res = StartupGate.start(Slice1Harness.request(Map.of(),
                secrets, Set.of("pg_password"), ds));

        // Then startup exits non-zero with
        // SecurityError.SecretDecryptFailed and zero secret
        // bytes in the failure, and zero migrations ran.
        assertThat(res.isErr()).isTrue();
        var err = res.errorOption().orElseThrow();
        assertThat(err.eventCode()).isEqualTo(ErrorCode.of(
                "SecurityError.SecretDecryptFailed"));
        assertThat(err.summary()).doesNotContain(canary);
        assertThat(Slice1Harness.moduleTableCount(ds)).isZero();
    }

    @Test
    void missingSecret_failsClosedWithOriginalCode()
            throws Exception {
        // Given a valid config but a required secret file
        // that does not exist, on a fresh database.
        Path secrets = Slice1Harness.secretDir(secretsHome,
                "empty", "unrelated-content");
        Files.delete(secrets.resolve("pg_password"));
        DataSource ds = Slice1Harness.freshDb(POSTGRES,
                "slic1missing");

        // When the startup gate runs.
        var res = StartupGate.start(Slice1Harness.request(
                Map.of(), secrets, Set.of("pg_password"),
                ds));

        // Then startup refuses without decrypting anything,
        // keeping the loader error code, and migrates nothing.
        assertThat(res.isErr()).isTrue();
        assertThat(res.errorOption().orElseThrow()
                .eventCode().value())
                .isEqualTo("security.secret.missing");
        assertThat(Slice1Harness.moduleTableCount(ds)).isZero();
    }

    @Test
    void noDataSource_reportsWithoutMigrating() throws Exception {
        // Given valid settings and secrets but no database.
        Path secrets = Slice1Harness.secretDir(secretsHome,
                "nodb", "smoke-secret");

        // When the startup gate runs without a DataSource.
        var request = Slice1Harness.request(Map.of(),
                secrets, Set.of("pg_password"), null);
        var res = StartupGate.start(request);

        // Then validation and secrets pass, nothing migrates.
        assertThat(res.isOk()).isTrue();
        assertThat(res.valueOption().orElseThrow()
                .applied()).isEmpty();
    }

    @Test
    void ladder_skeletonStepsUpAndRecovers() {
        // Given a healthy day ladder at L0_FULL.
        DegradationLadder ladder =
                new DegradationLadder(CLOCK);
        assertThat(ladder.current())
                .isEqualTo(LadderLevel.L0_FULL);

        // When PSI breaches sustain, then clear.
        assertThat(ladder.evaluate(0.9, 0.9, true, 3))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        assertThat(ladder.evaluate(0.9, 0.9, true, 3))
                .isEqualTo(LadderLevel.L2_REDUCE_CANDIDATES);
        for (int i = 0; i < 5; i++) {
            assertThat(ladder.evaluate(0.0, 0.0, true, 0))
                    .isEqualTo(
                            LadderLevel.L2_REDUCE_CANDIDATES);
        }

        // Then six clears step back down one rung at a time.
        assertThat(ladder.evaluate(0.0, 0.0, true, 0))
                .isEqualTo(LadderLevel.L1_DEFER_HEAVY);
        assertThat(ladder.auditTrail()).isNotEmpty();
    }

    @Test
    void window_skeletonSwapsToHeavyNativeAndBack() {
        // Given an active heavy-capable window.
        WindowTransition active = new WindowTransition.ACTIVE(
                WindowTarget.HEAVY_JVM, NOW, "probes pass");

        // When a native job requests the heavy swap and its
        // probes pass.
        var swapping = WindowTransition.transition(active,
                new WindowEvent.SwitchHeavy(
                        WindowTarget.HEAVY_NATIVE, LATER,
                        "swap to native"));
        assertThat(swapping.valueOption()).contains(
                new WindowTransition.SWITCHING_HEAVY(
                        WindowTarget.HEAVY_NATIVE, LATER,
                        "swap to native"));

        // Then the window serves the native target.
        var back = WindowTransition.transition(
                swapping.orElseThrow(), new WindowEvent.Activate(
                        LATER.plusSeconds(10),
                        "native probes pass"));
        assertThat(back.valueOption()).contains(
                new WindowTransition.ACTIVE(
                        WindowTarget.HEAVY_NATIVE,
                        LATER.plusSeconds(10),
                        "native probes pass"));
    }

    /** HTTP readiness proven against the really booted app. */
    @Nested
    @SpringBootTest(webEnvironment = WebEnvironment.RANDOM_PORT,
            properties = {
                    "management.endpoint.health.probes.enabled=true"})
    class HttpReadiness {

        @DynamicPropertySource
        static void postgres(
                org.springframework.test.context.DynamicPropertyRegistry r) {
            // The default Testcontainers database is enough:
            // readiness only proves the app booted and wired.
            r.add("spring.datasource.url", POSTGRES::getJdbcUrl);
            r.add("spring.datasource.username",
                    POSTGRES::getUsername);
            r.add("spring.datasource.password",
                    POSTGRES::getPassword);
        }

        @Test
        void readiness_returns200(@LocalServerPort int port)
                throws Exception {
            // Given the app booted against migrated postgres.
            Slice1Harness.migrateDefault(POSTGRES);
            // When readiness is probed.
            HttpResponse<String> res;
            try (var http = HttpClient.newHttpClient()) {
                res = http.send(
                        HttpRequest.newBuilder(URI.create(
                                "http://localhost:" + port
                                        + "/actuator/health/readiness"))
                                .GET().build(),
                        HttpResponse.BodyHandlers.ofString(
                                StandardCharsets.UTF_8));
            }

            // Then it reports UP.
            assertThat(res.statusCode()).isEqualTo(200);
            assertThat(res.body()).contains("UP");
        }
    }
}
