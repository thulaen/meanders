// REQ: REQ-14-028
// REQ: REQ-15-124
// REQ: REQ-30-005
package org.meanders.observability.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.stream.Stream;
import jdk.jfr.FlightRecorder;
import jdk.jfr.Recording;
import jdk.jfr.consumer.RecordedEvent;
import jdk.jfr.consumer.RecordingFile;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.api.parallel.*;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.FailureClass;
import org.meanders.kernel.error.Result;
import org.meanders.observability.api.IncidentKey;
import org.meanders.observability.api.JfrRingBufferRecorder.Config;
import org.meanders.observability.internal.JdkJfrRingBufferRecorder.DumpEntry;
@Execution(ExecutionMode.SAME_THREAD)
@ResourceLock(Resources.SYSTEM_PROPERTIES)
class JdkJfrRingBufferRecorderTest {

    private static final Clock FIXED_CLOCK = Clock.fixed(
            Instant.parse("2026-12-06T10:00:00Z"), ZoneOffset.UTC);
    private static final IncidentKey INCIDENT = IncidentKey.of(
            "observability", ErrorCode.of("observability.test.err"),
            FailureClass.INTERNAL_DEFECT, "boom");

    @TempDir Path workspace;
    private Path dataRoot;
    private Path outsideDir;

    @BeforeEach void setUp() throws IOException {
        dataRoot = Files.createDirectories(workspace.resolve("data"));
        outsideDir = Files.createDirectories(workspace.resolve("outside"));
    }

    @Test
    void configAcceptsValidMinMaxBounds() {
        Path validDir = dataRoot.resolve("nested/../dumps");
        Config min = new Config(dataRoot, validDir, "app", Duration.ofNanos(1),
                1_048_576L, 1);
        assertThat(min.dataRoot()).isEqualTo(dataRoot);
        assertThat(min.dumpDirectory()).isEqualTo(dataRoot.resolve("dumps"));
        assertThat(min.serviceName()).isEqualTo("app");
        assertThat(min.maxAge()).isEqualTo(Duration.ofNanos(1));
        assertThat(min.maxSizeBytes()).isEqualTo(1_048_576L);
        assertThat(min.maxRetainedDumps()).isEqualTo(1);
        Config max = new Config(dataRoot, dataRoot, "worker_1-a",
                Duration.ofMinutes(30), 104_857_600L, 32);
        assertThat(max.maxRetainedDumps()).isEqualTo(32);
    }

    @Test
    void configRejectsInvalidArguments() {
        Duration d1 = Duration.ofMinutes(1);
        long min = 1_048_576L;
        bad(() -> new Config(Path.of("rel-root"), dataRoot, "app", d1, min, 1));
        bad(() -> new Config(dataRoot, Path.of("rel"), "app", d1, min, 1));
        bad(() -> new Config(dataRoot, outsideDir, "app", d1, min, 1));
        bad(() -> new Config(dataRoot, dataRoot.resolve("../outside"),
                "app", d1, min, 1));
        bad(() -> new Config(dataRoot, dataRoot, "BadSvc", d1, min, 1));
        bad(() -> new Config(dataRoot, dataRoot, "app", Duration.ZERO, min, 1));
        bad(() -> new Config(dataRoot, dataRoot, "app",
                Duration.ofSeconds(-1), min, 1));
        bad(() -> new Config(dataRoot, dataRoot, "app",
                Duration.ofMinutes(31), min, 1));
        bad(() -> new Config(dataRoot, dataRoot, "app", d1, 1_048_575L, 1));
        bad(() -> new Config(dataRoot, dataRoot, "app", d1, 104_857_601L, 1));
        bad(() -> new Config(dataRoot, dataRoot, "app", d1, min, 0));
        bad(() -> new Config(dataRoot, dataRoot, "app", d1, min, 33));
    }

    @Test
    void lifecycleDisablesSensitiveEventsRotatesAndCloses() throws IOException {
        Path dumpDir = dataRoot.resolve("sub/dumps");
        Config cfg = new Config(dataRoot, dumpDir, "app",
                Duration.ofMinutes(5), 2_097_152L, 2);
        String canaryKey = "meanders.test.jfr.canary";
        String canaryVal = "synthetic-jfr-canary-value";
        System.setProperty(canaryKey, canaryVal);
        JdkJfrRingBufferRecorder rec =
                new JdkJfrRingBufferRecorder(cfg, FIXED_CLOCK);
        try {
            assertThat(rec.isRunning()).isFalse();
            assertThat(rec.dump(INCIDENT)).isInstanceOf(Result.Err.class);
            assertThat(rec.start()).isEqualTo(Result.ok(true));
            assertThat(rec.start()).isEqualTo(Result.ok(false));
            verifyLiveSettings("meanders-app", Duration.ofMinutes(5), 2097152L);

            Path p1 = ((Result.Ok<Path>) rec.dump(INCIDENT)).value();
            Path p2 = ((Result.Ok<Path>) rec.dump(INCIDENT)).value();
            Path p3 = ((Result.Ok<Path>) rec.dump(INCIDENT)).value();
            assertThat(Files.exists(p1)).isFalse();
            assertThat(Files.exists(p2)).isTrue();
            assertThat(Files.exists(p3)).isTrue();
            verifyDumpHasNoSensitiveEvents(p3, canaryVal);
        } finally {
            rec.close();
            System.clearProperty(canaryKey);
        }
        assertThat(rec.isRunning()).isFalse();
        assertThat(findRecording("meanders-app")).isEmpty();
        rec.close();
        assertThat(((Result.Err<Boolean>) rec.start()).error())
                .isInstanceOf(DomainError.Conflict.class);
    }

    @Test
    void isolatesOtherServicesIgnoresNonRegularAndHandlesNegativeEpoch()
            throws IOException {
        Path dumpDir = dataRoot;
        Path otherSvc = Files.write(dumpDir.resolve(
                "jfr-app-worker-9999999999999-0000000000000000001-"
                        + INCIDENT.shortId() + ".jfr"), new byte[128]);
        Path overflow = Files.write(dumpDir.resolve(
                "jfr-app-9999999999999999999-0000000000000000001-"
                        + INCIDENT.shortId() + ".jfr"), new byte[64]);
        Path subdir = Files.createDirectory(dumpDir.resolve("jfr-app-dir.jfr"));
        Path brokenLink = Files.createSymbolicLink(
                dumpDir.resolve("jfr-app-broken.jfr"),
                dataRoot.resolve("nonexistent"));
        Path negOlder = Files.write(dumpDir.resolve(
                "jfr-app--2000-0000000000000000001-" + INCIDENT.shortId()
                        + ".jfr"), new byte[64]);
        Path negNewer = Files.write(dumpDir.resolve(
                "jfr-app--1000-0000000000000000001-" + INCIDENT.shortId()
                        + ".jfr"), new byte[64]);

        Clock negClock = Clock.fixed(Instant.ofEpochMilli(-500L),
                ZoneOffset.UTC);
        Config cfg = new Config(dataRoot, dumpDir, "app",
                Duration.ofMinutes(5), 1_048_576L, 2);
        try (JdkJfrRingBufferRecorder rec =
                     new JdkJfrRingBufferRecorder(cfg, negClock)) {
            assertThat(rec.start()).isEqualTo(Result.ok(true));
            Path newest = ((Result.Ok<Path>) rec.dump(INCIDENT)).value();
            assertThat(Files.exists(newest)).isTrue();
            assertThat(Files.exists(negNewer)).isTrue();
            assertThat(Files.exists(negOlder)).isFalse();
            assertThat(Files.exists(otherSvc)).isTrue();
            assertThat(Files.exists(overflow)).isTrue();
            assertThat(Files.isDirectory(subdir)).isTrue();
            assertThat(Files.isSymbolicLink(brokenLink)).isTrue();
        }
    }

    @Test
    void enforcesContiguousByteCapNoClobberAndConcurrentDelete()
            throws IOException {
        Path dumpDir = Files.createDirectories(dataRoot.resolve("bytecap"));
        Path oldBig = Files.write(dumpDir.resolve(
                "jfr-app-1000-0000000000000000002-" + INCIDENT.shortId()
                        + ".jfr"), new byte[1_048_500]);
        Path olderSmall = Files.write(dumpDir.resolve(
                "jfr-app-1000-0000000000000000001-" + INCIDENT.shortId()
                        + ".jfr"), new byte[64]);
        Config cfg = new Config(dataRoot, dumpDir, "app",
                Duration.ofMinutes(5), 1_048_576L, 5);
        Path firstDump;
        try (JdkJfrRingBufferRecorder r1 =
                     new JdkJfrRingBufferRecorder(cfg, FIXED_CLOCK)) {
            assertThat(r1.start()).isEqualTo(Result.ok(true));
            firstDump = ((Result.Ok<Path>) r1.dump(INCIDENT)).value();
            assertThat(Files.exists(firstDump)).isTrue();
            assertThat(Files.exists(oldBig)).isFalse();
            assertThat(Files.exists(olderSmall)).isFalse();
            r1.pruneEntries(List.of(new DumpEntry(
                    dumpDir.resolve("gone.jfr"), 1L, 1L)), firstDump);
        }
        try (JdkJfrRingBufferRecorder r2 =
                     new JdkJfrRingBufferRecorder(cfg, FIXED_CLOCK)) {
            assertThat(r2.start()).isEqualTo(Result.ok(true));
            Path secondDump = ((Result.Ok<Path>) r2.dump(INCIDENT)).value();
            assertThat(secondDump).isNotEqualTo(firstDump);
            assertThat(Files.exists(firstDump)).isTrue();
            assertThat(Files.exists(secondDump)).isTrue();
        }
    }

    @Test
    void rejectsSymlinksCleansPartialDumpsAndRecoversExternalStop()
            throws IOException {
        Path escape = Files.createSymbolicLink(
                dataRoot.resolve("escape"), outsideDir);
        Config symCfg = new Config(dataRoot, escape.resolve("child"), "app",
                Duration.ofMinutes(5), 1_048_576L, 2);
        try (JdkJfrRingBufferRecorder rec =
                     new JdkJfrRingBufferRecorder(symCfg, FIXED_CLOCK)) {
            assertThat(rec.start()).isEqualTo(Result.ok(true));
            assertThat(((Result.Err<Path>) rec.dump(INCIDENT)).error())
                    .isInstanceOf(DomainError.PolicyDenied.class);
        }

        Path dangling = Files.createSymbolicLink(
                dataRoot.resolve("dangling"), outsideDir.resolve("missing"));
        Config dangCfg = new Config(dataRoot, dangling, "app",
                Duration.ofMinutes(5), 1_048_576L, 2);
        try (JdkJfrRingBufferRecorder rec =
                     new JdkJfrRingBufferRecorder(dangCfg, FIXED_CLOCK)) {
            assertThat(rec.start()).isEqualTo(Result.ok(true));
            assertThat(((Result.Err<Path>) rec.dump(INCIDENT)).error())
                    .isInstanceOf(DomainError.PolicyDenied.class);
        }

        Path failDir = Files.createDirectories(dataRoot.resolve("faildump"));
        Config failCfg = new Config(dataRoot, failDir, "app",
                Duration.ofMinutes(5), 1_048_576L, 2);
        try (JdkJfrRingBufferRecorder rec = new JdkJfrRingBufferRecorder(
                failCfg, FIXED_CLOCK, "default", Recording::start, (r, p) -> {
                    Files.writeString(p, "partial");
                    throw new IOException("ENOSPC");
                })) {
            assertThat(rec.start()).isEqualTo(Result.ok(true));
            assertThat(((Result.Err<Path>) rec.dump(INCIDENT)).error())
                    .isInstanceOf(DomainError.Internal.class);
            try (Stream<Path> left = Files.list(failDir)) {
                assertThat(left.toList()).isEmpty();
            }
        }
    }

    @Test
    void handlesProfileStartFailureWithoutLeakAndExternalClose() {
        Config cfg = new Config(dataRoot, dataRoot, "app-err",
                Duration.ofMinutes(5), 1_048_576L, 2);
        try (JdkJfrRingBufferRecorder badProf = new JdkJfrRingBufferRecorder(
                cfg, FIXED_CLOCK, "nonexistent-jfr-profile",
                Recording::start, Recording::dump)) {
            assertThat(((Result.Err<Boolean>) badProf.start()).error())
                    .isInstanceOf(DomainError.Internal.class);
        }
        try (JdkJfrRingBufferRecorder badStart = new JdkJfrRingBufferRecorder(
                cfg, FIXED_CLOCK, "default", r -> {
                    throw new IllegalStateException("repo unavailable");
                }, Recording::dump)) {
            assertThat(((Result.Err<Boolean>) badStart.start()).error())
                    .isInstanceOf(DomainError.Internal.class);
            assertThat(findRecording("meanders-app-err")).isEmpty();
        }
        try (JdkJfrRingBufferRecorder ext = new JdkJfrRingBufferRecorder(
                cfg, FIXED_CLOCK)) {
            assertThat(ext.start()).isEqualTo(Result.ok(true));
            findRecording("meanders-app-err").orElseThrow().close();
            assertThat(ext.isRunning()).isFalse();
            assertThat(((Result.Err<Path>) ext.dump(INCIDENT)).error())
                    .isInstanceOf(DomainError.Conflict.class);
            assertThat(ext.start()).isEqualTo(Result.ok(true));
            assertThat(ext.isRunning()).isTrue();
        }
    }

    private static void verifyLiveSettings(
            String name, Duration maxAge, long maxSize) {
        Recording live = findRecording(name).orElseThrow();
        assertThat(live.isToDisk()).isTrue();
        assertThat(live.getMaxAge()).isEqualTo(maxAge);
        assertThat(live.getMaxSize()).isEqualTo(maxSize);
        for (String ev : JdkJfrRingBufferRecorder.REDACTED_EVENTS) {
            assertThat(live.getSettings().get(ev + "#enabled"))
                    .isEqualTo("false");
        }
    }

    private static void verifyDumpHasNoSensitiveEvents(
            Path dumpFile, String canaryVal) throws IOException {
        assertThat(Files.size(dumpFile)).isGreaterThan(0L);
        List<RecordedEvent> events = RecordingFile.readAllEvents(dumpFile);
        for (RecordedEvent ev : events) {
            assertThat(JdkJfrRingBufferRecorder.REDACTED_EVENTS)
                    .doesNotContain(ev.getEventType().getName());
            assertThat(ev.toString()).doesNotContain(canaryVal);
        }
    }

    private static void bad(Runnable fn) {
        assertThatThrownBy(fn::run).isInstanceOf(
                IllegalArgumentException.class);
    }
    private static Optional<Recording> findRecording(String name) {
        return FlightRecorder.getFlightRecorder().getRecordings().stream()
                .filter(r -> name.equals(r.getName())).findFirst();
    }
}
