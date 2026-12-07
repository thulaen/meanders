// REQ: REQ-23-094
// REQ: REQ-29-006
package org.meanders.operations.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** Heavy-run store: atomic write, read-back. */
class HeavyRunStatusStoreTest {

    private static final Instant NOW =
            Instant.parse("2026-12-07T00:00:00Z");
    private static final Clock CLOCK = Clock.fixed(
            NOW, ZoneOffset.UTC);

    @TempDir
    private Path tmp;

    @Test
    @NullUnmarked
    void nullArgumentsFailFast() {
        assertThatThrownBy(() -> new HeavyRunStatusStore(
                null, CLOCK))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new HeavyRunStatusStore(
                tmp.resolve("s.json"), null))
                .isInstanceOf(NullPointerException.class);
        HeavyRunStatusStore store =
                new HeavyRunStatusStore(
                        tmp.resolve("s.json"), CLOCK);
        assertThatThrownBy(
                () -> store.markPass(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> store.markFail(
                "r", null))
                .isInstanceOf(NullPointerException.class);
    }

    @Test
    void passWritesZeroFaults() throws IOException {
        Path file = tmp.resolve("status.json");
        HeavyRunStatusStore store =
                new HeavyRunStatusStore(file, CLOCK);
        store.markPass("run-1");
        Map<String, Object> doc = store.readStatus();
        assertThat(doc.get("status"))
                .isEqualTo("PASS");
        assertThat(doc.get("open_faults"))
                .isEqualTo(0);
        assertThat(doc.get("unreviewed_findings"))
                .isEqualTo(0);
        assertThat(doc.get("fault_ids"))
                .isEqualTo(List.of());
        assertThat(doc.get("run_id"))
                .isEqualTo("run-1");
        assertThat(doc.get("updated_at"))
                .isEqualTo("2026-12-07T00:00:00Z");
        assertThat(doc.keySet()).containsExactlyInAnyOrder(
                "status", "open_faults",
                "unreviewed_findings", "fault_ids",
                "run_id", "updated_at");
    }

    @Test
    void failWritesFaultCounts() throws IOException {
        Path file = tmp.resolve("nested")
                .resolve("status.json");
        HeavyRunStatusStore store =
                new HeavyRunStatusStore(file, CLOCK);
        store.markFail("run-2", List.of("f1", "f2"));
        Map<String, Object> doc = store.readStatus();
        assertThat(doc.get("status"))
                .isEqualTo("FAIL");
        assertThat(doc.get("open_faults"))
                .isEqualTo(2);
        assertThat(doc.get("unreviewed_findings"))
                .isEqualTo(2);
        assertThat(doc.get("fault_ids"))
                .isEqualTo(List.of("f1", "f2"));
    }

    @Test
    void failedMoveLeavesNoTempFile() throws IOException {
        Path occupied = tmp.resolve("occupied");
        Files.createDirectory(occupied);
        Files.write(occupied.resolve("keep"),
                new byte[] {1});
        HeavyRunStatusStore store =
                new HeavyRunStatusStore(occupied, CLOCK);
        assertThatThrownBy(
                () -> store.markPass("run-3"))
                .isInstanceOf(IOException.class);
        try (var entries = Files.list(tmp)) {
            assertThat(entries.map(Path::getFileName)
                    .map(Path::toString).toList())
                    .containsExactly("occupied");
        }
    }

    @Test
    void malformedAndMissingFilesThrow() throws IOException {
        Path broken = tmp.resolve("broken.json");
        Files.write(broken, "{nope".getBytes(
                StandardCharsets.UTF_8));
        HeavyRunStatusStore brokenStore =
                new HeavyRunStatusStore(broken, CLOCK);
        assertThatThrownBy(brokenStore::readStatus)
                .isInstanceOf(IOException.class);
        Path array = tmp.resolve("array.json");
        Files.write(array, "[1, 2]".getBytes(
                StandardCharsets.UTF_8));
        HeavyRunStatusStore arrayStore =
                new HeavyRunStatusStore(array, CLOCK);
        assertThatThrownBy(arrayStore::readStatus)
                .isInstanceOf(IOException.class);
        HeavyRunStatusStore missing =
                new HeavyRunStatusStore(
                        tmp.resolve("absent.json"),
                        CLOCK);
        assertThatThrownBy(missing::readStatus)
                .isInstanceOf(IOException.class);
    }

    @Test
    void cleanupFailureIsSuppressedNotThrown()
            throws IOException {
        Path occupied = tmp.resolve("occupied2");
        Files.createDirectory(occupied);
        Files.write(occupied.resolve("keep"),
                new byte[] {1});
        IOException primary =
                new IOException("boom");
        HeavyRunStatusStore.discardTempFile(
                occupied, primary);
        assertThat(primary.getSuppressed())
                .hasSize(1);
        assertThat(primary.getSuppressed()[0])
                .isInstanceOf(IOException.class);
        assertThat(Files.exists(occupied)).isTrue();
    }
}
