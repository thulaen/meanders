// REQ: REQ-05-058
package org.meanders.storage.archive.internal;

import static java.nio.charset.StandardCharsets.UTF_8;
import static java.nio.file.StandardOpenOption.CREATE;
import static java.nio.file.StandardOpenOption.TRUNCATE_EXISTING;

import java.io.BufferedWriter;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Objects;
import org.meanders.storage.archive.api.ExportReceipt;
import org.meanders.storage.archive.api.ExportRow;
import org.meanders.storage.archive.api.RowSource;

/**
 * Pure-JDK CSV writer (Part 5, open export): header
 * row, UTF-8, ISO-8601 times passed through as
 * strings, RFC-4180 quoting, chunked append so a
 * full table is never held in memory. Callers must
 * run TombstoneReplayVerifier.filterExport first so
 * deleted rows never reach the file.
 */
public final class CsvExporter {

    private final List<String> columns;
    private final int chunkRows;

    /**
     * Creates a writer for fixed columns and a chunk
     * size (both validated).
     */
    public CsvExporter(List<String> columns, int chunkRows) {
        Objects.requireNonNull(columns, "columns");
        if (columns.isEmpty()) {
            throw new IllegalArgumentException(
                    "columns must be non-empty");
        }
        if (chunkRows <= 0) {
            throw new IllegalArgumentException(
                    "chunkRows must be > 0");
        }
        this.columns = List.copyOf(columns);
        this.chunkRows = chunkRows;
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
        try (BufferedWriter out = Files
                .newBufferedWriter(
                        file, UTF_8, CREATE,
                        TRUNCATE_EXISTING)) {
            out.write(header());
            out.write("\r\n");
            rows = writeChunks(source, out);
        }
        return new ExportReceipt(
                List.of(file.getFileName().toString()),
                rows, Files.size(file));
    }

    private long writeChunks(
            RowSource source, BufferedWriter out)
            throws IOException {
        long rows = 0;
        long offset = 0;
        while (true) {
            List<ExportRow> chunk =
                    source.readChunk(offset, chunkRows);
            if (chunk.isEmpty()) {
                break;
            }
            writeChunk(out, chunk);
            offset += chunk.size();
            rows += chunk.size();
        }
        return rows;
    }

    private void writeChunk(
            BufferedWriter out, List<ExportRow> chunk)
            throws IOException {
        for (ExportRow row : chunk) {
            out.write(line(row));
            out.write("\r\n");
        }
    }

    private String header() {
        StringBuilder head = new StringBuilder();
        for (int i = 0; i < columns.size(); i++) {
            if (i > 0) {
                head.append(',');
            }
            head.append(escape(columns.get(i)));
        }
        return head.toString();
    }

    private String line(ExportRow row) {
        StringBuilder line = new StringBuilder();
        for (int i = 0; i < columns.size(); i++) {
            if (i > 0) {
                line.append(',');
            }
            line.append(escape(row.get(columns.get(i))));
        }
        return line.toString();
    }

    static String escape(String value) {
        Objects.requireNonNull(value, "value");
        if (value.contains("\"") || value.contains(",")
                || value.contains("\n")
                || value.contains("\r")) {
            return "\""
                    + value.replace("\"", "\"\"") + "\"";
        }
        return value;
    }
}
