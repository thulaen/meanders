// REQ: REQ-15-010
// REQ: REQ-15-113
// REQ: REQ-15-116
// REQ: REQ-15-118
// REQ: REQ-15-124
// REQ: REQ-25-001
// REQ: REQ-25-004
// REQ: REQ-33-002
package org.meanders;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.parallel.Execution;
import org.junit.jupiter.api.parallel.ExecutionMode;
import org.junit.jupiter.api.parallel.ResourceLock;
import org.junit.jupiter.api.parallel.Resources;
import org.springframework.context.support.GenericApplicationContext;

/** Verifies root entry point, Corretto 25 runtime, tmpdir, and stack locks. */
@Execution(ExecutionMode.SAME_THREAD)
@ResourceLock(Resources.SYSTEM_PROPERTIES)
class MeandersApplicationTest {

    @Test
    void startDelegatesToLauncherWithExpectedRootClassAndArgs() {
        AtomicReference<Class<?>> capturedClass = new AtomicReference<>();
        AtomicReference<String[]> capturedArgs = new AtomicReference<>();
        String[] args = {"--spring.main.banner-mode=off"};
        try (var stub = new GenericApplicationContext()) {
            var ctx = MeandersApplication.start(args, (cls, passed) -> {
                capturedClass.set(cls);
                capturedArgs.set(passed);
                return stub;
            });
            assertThat(ctx).isSameAs(stub);
            assertThat(capturedClass.get())
                    .isEqualTo(MeandersApplication.class);
            assertThat(capturedArgs.get()).containsExactly(args);
        }
    }

    /** Auto-configurations that need a live database to boot. */
    private static final String NEEDS_DB =
            "org.springframework.boot.jdbc.autoconfigure"
                    + ".DataSourceAutoConfiguration,"
                    + "org.springframework.boot.jdbc.autoconfigure"
                    + ".health.DataSourceHealthContributorAutoConfiguration";

    @Test
    void mainBootsNonWebSpringContextCleanly() {
        // No datasource here by design: this test proves the
        // context boots without a database when DataSource
        // auto-configuration is explicitly excluded. Boot with
        // a URL and without the exclusion is covered by the
        // Slice 1 BDD scenario (production boots with a URL).
        MeandersApplication.main(new String[]{
            "--spring.main.web-application-type=none",
            "--spring.main.banner-mode=off",
            "--spring.main.register-shutdown-hook=false",
            "--spring.autoconfigure.exclude=" + NEEDS_DB,
        });
        assertThat(Runtime.version().feature()).isEqualTo(25);
    }

    @Test
    void runtimeUsesCorretto25AndNonOsDriveTmpDir() {
        assertThat(Runtime.version().feature()).isEqualTo(25);
        assertThat(System.getProperty("java.vendor"))
                .contains("Amazon");
        String jvmTmp = System.getProperty("java.io.tmpdir");
        assertThat(jvmTmp).isNotBlank();
        assertThat(jvmTmp).isNotEqualTo("/tmp");
        assertThat(jvmTmp).doesNotStartWith("/tmp/");
        String envTmp = System.getenv("TMPDIR");
        if (envTmp != null && !envTmp.isBlank()
                && !envTmp.equals("/tmp") && !envTmp.startsWith("/tmp/")) {
            assertThat(jvmTmp).isEqualTo(envTmp);
        } else {
            assertThat(jvmTmp).startsWith("/srv/data/");
        }
    }

    @Test
    void versionCatalogPinsPart33VersionsWithNoDynamicRanges()
            throws IOException {
        Path toml = Path.of("gradle/libs.versions.toml");
        String content = Files.readString(toml);
        assertThat(content).contains("java = \"25\"");
        assertThat(content).contains("spring-boot = \"4.2.0\"");
        assertThat(content).contains("spring-modulith = \"2.");
        assertThat(content).contains("kafka = \"4.");
        assertThat(content).doesNotContain("SNAPSHOT");
    }
}
