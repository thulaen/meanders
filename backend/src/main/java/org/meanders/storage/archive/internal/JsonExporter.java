// REQ: REQ-05-058
package org.meanders.storage.archive.internal;

import static java.nio.file.StandardOpenOption.CREATE;
import static java.nio.file.StandardOpenOption.TRUNCATE_EXISTING;

import com.fasterxml.jackson.core.JsonEncoding;
import com.fasterxml.jackson.core.JsonFactory;
import com.fasterxml.jackson.core.JsonGenerator;
import java.io.IOException;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Objects;
import org.meanders.storage.archive.api.ExportReceipt;
import org.meanders.storage.archive.api.ExportRow;
import org.meanders.storage.archive.api.RowSource;

/**
 * Jackson streaming JSON writer (Part 5, open
 * export): one top-level array of row objects,
 * chunked so a full table is never held in memory.
 * Uses the Spring Boot managed Jackson (no new dep).
 * Callers must first run the tombstone filter
 * (TombstoneReplayVerifier.filterExport) so deleted
 * rows never reach the file.
 */
public final class JsonExporter {

    private final int chunkRows;
    private final JsonFactory factory;

    /**
     * Creates a writer for the given chunk size.
     */
    public JsonExporter(int chunkRows) {
        if (chunkRows <= 0) {
            throw new IllegalArgumentException(
                    "chunkRows must be > 0");
        }
        this.chunkRows = chunkRows;
        this.factory = new JsonFactory();
    }

    /**
     * Streams every chunk into file and returns the
     * receipt (file name, rows, bytes).
     */
    public ExportReceipt export(
            RowSource source, Path file)
            throws IOException {
        Objects.requireNonNull(source, "source");
        Objects.requireNonNull(file, "file");
        long rows;
        try (OutputStream raw = Files.newOutputStream(
                file, CREATE, TRUNCATE_EXISTING);
                JsonGenerator gen = factory
                        .createGenerator(raw,
                                JsonEncoding.UTF8)) {
            gen.writeStartArray();
            rows = writeChunks(source, gen);
            gen.writeEndArray();
        }
        return new ExportReceipt(
                List.of(file.getFileName().toString()),
                rows, Files.size(file));
    }

    private long writeChunks(
            RowSource source, JsonGenerator gen)
            throws IOException {
        long rows = 0;
        long offset = 0;
        while (true) {
            List<ExportRow> chunk =
                    source.readChunk(offset, chunkRows);
            if (chunk.isEmpty()) {
                break;
            }
            writeChunk(gen, chunk);
            offset += chunk.size();
            rows += chunk.size();
        }
        return rows;
    }

    private static void writeChunk(
            JsonGenerator gen, List<ExportRow> chunk)
            throws IOException {
        for (ExportRow row : chunk) {
            gen.writeStartObject();
            for (String column : row.columnNames()) {
                gen.writeStringField(column,
                        row.get(column));
            }
            gen.writeEndObject();
        }
    }
}
