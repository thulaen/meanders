// REQ: REQ-05-058
// REQ: REQ-13-053
package org.meanders.storage.archive.internal;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Objects;
import java.util.function.Function;
import org.apache.avro.Schema;
import org.apache.avro.generic.GenericRecord;
import org.apache.parquet.avro.AvroParquetWriter;
import org.apache.parquet.hadoop.ParquetWriter;
import org.apache.parquet.io.LocalOutputFile;
import org.meanders.storage.archive.api.ExportReceipt;
import org.meanders.storage.archive.api.ExportRow;
import org.meanders.storage.archive.api.RowSource;

/**
 * Bounded-memory Parquet writer for aged partitions
 * (Part 5, open export). Rows stream chunk by chunk
 * from the RowSource through a caller-supplied Avro
 * schema and row mapper, so a full table is never
 * held in memory. No static state: the target
 * directory is injected per call. Callers must run
 * TombstoneReplayVerifier.filterExport first so
 * deleted rows never reach the file.
 */
public final class ParquetExporter {

    /** Chunk and file-layout tuning, all > 0. */
    public record ParquetExportOptions(
            int chunkRows,
            int rowGroupSize,
            int pageSize) {
        public ParquetExportOptions {
            if (chunkRows <= 0) {
                throw new IllegalArgumentException(
                        "chunkRows must be > 0");
            }
            if (rowGroupSize <= 0) {
                throw new IllegalArgumentException(
                        "rowGroupSize must be > 0");
            }
            if (pageSize <= 0) {
                throw new IllegalArgumentException(
                        "pageSize must be > 0");
            }
        }
    }

    private final Schema schema;
    private final Function<ExportRow, GenericRecord>
            mapper;
    private final ParquetExportOptions options;

    /**
     * Creates an exporter for one Avro schema.
     */
    public ParquetExporter(
            Schema schema,
            Function<ExportRow, GenericRecord> mapper,
            ParquetExportOptions options) {
        this.schema =
                Objects.requireNonNull(schema, "schema");
        this.mapper =
                Objects.requireNonNull(mapper, "mapper");
        this.options = Objects.requireNonNull(
                options, "options");
    }

    /**
     * Streams every chunk into dir/name.parquet and
     * returns the receipt (file name, rows, bytes).
     */
    public ExportReceipt export(
            RowSource source, Path dir, String name)
            throws IOException {
        Objects.requireNonNull(source, "source");
        Objects.requireNonNull(dir, "dir");
        checkName(name);
        Files.createDirectories(dir);
        Path target = dir.resolve(name + ".parquet");
        LocalOutputFile output =
                new LocalOutputFile(target);
        long rows = writeChunks(source, output);
        return new ExportReceipt(
                List.of(target.getFileName().toString()),
                rows, Files.size(target));
    }

    private long writeChunks(
            RowSource source, LocalOutputFile output)
            throws IOException {
        long rows = 0;
        long offset = 0;
        try (ParquetWriter<GenericRecord> writer =
                AvroParquetWriter
                        .<GenericRecord>builder(output)
                        .withSchema(schema)
                        .withRowGroupSize(
                                (long) options
                                        .rowGroupSize())
                        .withPageSize(options.pageSize())
                        .build()) {
            while (true) {
                List<ExportRow> chunk = source
                        .readChunk(offset,
                                options.chunkRows());
                if (chunk.isEmpty()) {
                    break;
                }
                writeChunk(writer, chunk);
                offset += chunk.size();
                rows += chunk.size();
            }
        }
        return rows;
    }

    private void writeChunk(
            ParquetWriter<GenericRecord> writer,
            List<ExportRow> chunk) throws IOException {
        for (ExportRow row : chunk) {
            writer.write(mapper.apply(row));
        }
    }

    private static void checkName(String name) {
        Objects.requireNonNull(name, "name");
        if (name.isBlank()) {
            throw new IllegalArgumentException(
                    "name must be non-blank");
        }
    }
}
