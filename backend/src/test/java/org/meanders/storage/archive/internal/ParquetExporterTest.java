// REQ: REQ-05-058
// REQ: REQ-13-053
package org.meanders.storage.archive.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import org.apache.avro.Schema;
import org.apache.avro.generic.GenericData;
import org.apache.avro.generic.GenericRecord;
import org.apache.parquet.avro.AvroParquetReader;
import org.apache.parquet.hadoop.ParquetReader;
import org.apache.parquet.io.LocalInputFile;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.meanders.storage.archive.api.ExportReceipt;
import org.meanders.storage.archive.api.ExportRow;
import org.meanders.storage.archive.internal
        .ArchiveExportSupport.CountingSource;
import org.meanders.storage.archive.internal
        .ArchiveExportSupport.FlakySource;
import org.meanders.storage.archive.internal
        .ParquetExporter.ParquetExportOptions;

/** Unit tests for the Parquet exporter. */
class ParquetExporterTest {

    private static final List<String> COLUMNS =
            List.of("site_id", "content");

    private static final Schema SCHEMA =
            new Schema.Parser().parse("{\"type\":\"record\","
                    + "\"name\":\"AuditRow\",\"fields\":["
                    + "{\"name\":\"site_id\","
                    + "\"type\":\"string\"},"
                    + "{\"name\":\"content\","
                    + "\"type\":\"string\"}]}");

    private static GenericRecord recordOf(ExportRow row) {
        GenericRecord record =
                new GenericData.Record(SCHEMA);
        record.put("site_id", row.get("site_id"));
        record.put("content", row.get("content"));
        return record;
    }

    private static List<GenericRecord> readAll(Path file)
            throws Exception {
        List<GenericRecord> out = new ArrayList<>();
        try (ParquetReader<GenericRecord> reader =
                AvroParquetReader
                        .genericRecordReader(
                                new LocalInputFile(
                                        file))) {
            while (true) {
                GenericRecord record = reader.read();
                if (record == null) {
                    break;
                }
                out.add(record);
            }
        }
        return List.copyOf(out);
    }

    @Test
    void streamsChunksAndRoundTrips(@TempDir Path dir)
            throws Exception {
        ParquetExporter exporter = new ParquetExporter(
                SCHEMA, ParquetExporterTest::recordOf,
                new ParquetExportOptions(7, 4096, 1024));
        CountingSource source = new CountingSource(
                ArchiveExportSupport.rows(COLUMNS, 25));
        ExportReceipt receipt =
                exporter.export(source, dir, "audit");
        assertThat(receipt.rows()).isEqualTo(25);
        assertThat(receipt.bytes()).isPositive();
        assertThat(receipt.files())
                .containsExactly("audit.parquet");
        // 25 rows at chunk 7: offsets 0,7,14,21 plus
        // the terminal empty read.
        assertThat(source.calls()).isEqualTo(5);
        List<GenericRecord> read =
                readAll(dir.resolve("audit.parquet"));
        assertThat(read).hasSize(25);
        assertThat(read.get(0).get("site_id").toString())
                .isEqualTo("site_id-0");
        assertThat(read.get(24).get("content").toString())
                .isEqualTo("content-24");
    }

    @Test
    void writesEmptySource(@TempDir Path dir)
            throws Exception {
        ParquetExporter exporter = new ParquetExporter(
                SCHEMA, ParquetExporterTest::recordOf,
                new ParquetExportOptions(7, 4096, 1024));
        CountingSource source =
                new CountingSource(List.of());
        ExportReceipt receipt =
                exporter.export(source, dir, "empty");
        assertThat(receipt.rows()).isZero();
        assertThat(readAll(dir.resolve("empty.parquet")))
                .isEmpty();
    }

    @Test
    void rejectsBadOptionsAndNames(@TempDir Path dir) {
        assertThatThrownBy(() -> new ParquetExportOptions(
                0, 4096, 1024))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ParquetExportOptions(
                7, 0, 1024))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ParquetExportOptions(
                7, 4096, 0))
                .isInstanceOf(IllegalArgumentException.class);
        ParquetExporter exporter = new ParquetExporter(
                SCHEMA, ParquetExporterTest::recordOf,
                new ParquetExportOptions(7, 4096, 1024));
        CountingSource source = new CountingSource(
                ArchiveExportSupport.rows(COLUMNS, 1));
        assertThatThrownBy(() -> exporter.export(
                source, dir, " "))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void propagatesMidStreamFailure(@TempDir Path dir) {
        ParquetExporter exporter = new ParquetExporter(
                SCHEMA, ParquetExporterTest::recordOf,
                new ParquetExportOptions(7, 4096, 1024));
        FlakySource source = new FlakySource(List.of(
                new ExportRow(COLUMNS,
                        List.of("s-1", "x"))));
        assertThatThrownBy(() -> exporter.export(
                source, dir, "audit"))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining(
                        "injected read failure");
    }
}
