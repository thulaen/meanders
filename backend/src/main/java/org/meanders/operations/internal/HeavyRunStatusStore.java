// REQ: REQ-23-094
// REQ: REQ-29-006
package org.meanders.operations.internal;

import static java.nio.file.StandardCopyOption.ATOMIC_MOVE;
import static java.nio.file.StandardCopyOption.REPLACE_EXISTING;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * Atomic heavy-run status store (ADR-0100).
 * Writes temp file plus atomic move with keys
 * status, open_faults, unreviewed_findings,
 * fault_ids, run_id and updated_at.
 */
public final class HeavyRunStatusStore {

    private final Path file;
    private final Clock clock;
    private final ObjectMapper mapper;

    public HeavyRunStatusStore(Path file, Clock clock) {
        this.file = Objects.requireNonNull(file,
                "file");
        this.clock = Objects.requireNonNull(clock,
                "clock");
        this.mapper = new ObjectMapper();
    }

    public void markPass(String runId)
            throws IOException {
        Objects.requireNonNull(runId, "runId");
        writeStatus("PASS", runId, List.of());
    }

    public void markFail(String runId,
            List<String> faultIds) throws IOException {
        Objects.requireNonNull(runId, "runId");
        Objects.requireNonNull(faultIds,
                "faultIds");
        writeStatus("FAIL", runId,
                List.copyOf(faultIds));
    }

    /** Reads the stored status back for tests. */
    public Map<String, Object> readStatus()
            throws IOException {
        byte[] raw = Files.readAllBytes(file);
        Object parsed =
                mapper.readValue(raw, Object.class);
        if (!(parsed instanceof Map<?, ?> map)) {
            throw new IOException("Heavy-run status"
                    + " is not a JSON object");
        }
        Map<String, Object> out =
                new LinkedHashMap<>();
        for (var entry : map.entrySet()) {
            out.put(String.valueOf(entry.getKey()),
                    entry.getValue());
        }
        return out;
    }

    private void writeStatus(String status,
            String runId, List<String> faultIds)
            throws IOException {
        Map<String, Object> doc =
                new LinkedHashMap<>();
        doc.put("status", status);
        doc.put("open_faults", faultIds.size());
        doc.put("unreviewed_findings",
                faultIds.size());
        doc.put("fault_ids", faultIds);
        doc.put("run_id", runId);
        doc.put("updated_at",
                Instant.now(clock).toString());
        Path target = file.toAbsolutePath();
        Path dir = Objects.requireNonNull(
                target.getParent(), "parent");
        Files.createDirectories(dir);
        Path tmp = Files.createTempFile(dir,
                "heavy-", ".json");
        try {
            mapper.writerWithDefaultPrettyPrinter()
                    .writeValue(tmp.toFile(), doc);
            Files.move(tmp, target, ATOMIC_MOVE,
                    REPLACE_EXISTING);
        } catch (IOException | RuntimeException e) {
            discardTempFile(tmp, e);
            throw e;
        }
    }

    /**
     * Best-effort temp cleanup that never masks the
     * original failure: cleanup errors ride along
     * as suppressed exceptions instead.
     */
    static void discardTempFile(
            Path tmp, Throwable primary) {
        try {
            Files.deleteIfExists(tmp);
        } catch (IOException | RuntimeException
                cleanup) {
            primary.addSuppressed(cleanup);
        }
    }
}
