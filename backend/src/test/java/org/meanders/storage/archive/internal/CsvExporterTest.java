// REQ: REQ-05-058
package org.meanders.storage.archive.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.meanders.storage.archive.api.ExportReceipt;
import org.meanders.storage.archive.api.ExportRow;
import org.meanders.storage.archive.internal
        .ArchiveExportSupport.CountingSource;
import org.meanders.storage.archive.internal
        .ArchiveExportSupport.FlakySource;

/** Unit tests for the CSV exporter quoting rules. */
class CsvExporterTest {

    private static final List<String> COLUMNS =
            List.of("site_id", "content");

    @Test
    void quotesCommasQuotesAndNewlines(@TempDir Path dir)
            throws Exception {
        CsvExporter exporter =
                new CsvExporter(COLUMNS, 2);
        CountingSource source = new CountingSource(List.of(
                new ExportRow(COLUMNS,
                        List.of("s-1", "plain")),
                new ExportRow(COLUMNS,
                        List.of("s-2", "a,b")),
                new ExportRow(COLUMNS,
                        List.of("s-3", "say \"hi\"")),
                new ExportRow(COLUMNS,
                        List.of("s-4", "line1\nline2")),
                new ExportRow(COLUMNS,
                        List.of("s-5", "cr\rrlf"))));
        Path file = dir.resolve("audit.csv");
        ExportReceipt receipt = exporter.export(source, file);
        assertThat(receipt.rows()).isEqualTo(5);
        assertThat(receipt.files())
                .containsExactly("audit.csv");
        assertThat(source.calls()).isEqualTo(4);
        String text = Files.readString(
                file, StandardCharsets.UTF_8);
        assertThat(text).startsWith("site_id,content\r\n");
        assertThat(text).contains("s-1,plain\r\n");
        assertThat(text).contains("s-2,\"a,b\"\r\n");
        assertThat(text)
                .contains("s-3,\"say \"\"hi\"\"\"\r\n");
        assertThat(text)
                .contains("s-4,\"line1\nline2\"\r\n");
        assertThat(text).contains("s-5,\"cr\rrlf\"\r\n");
    }

    @Test
    void passesUnicodeThrough(@TempDir Path dir)
            throws Exception {
        CsvExporter exporter =
                new CsvExporter(COLUMNS, 10);
        Path file = dir.resolve("uni.csv");
        ExportReceipt receipt = exporter.export(
                new CountingSource(List.of(new ExportRow(
                        COLUMNS,
                        List.of("s-1", "caf\u00e9 \u2615")))),
                file);
        assertThat(receipt.rows()).isEqualTo(1);
        assertThat(Files.readString(
                file, StandardCharsets.UTF_8))
                .contains("caf\u00e9 \u2615");
    }

    @Test
    void writesHeaderOnlyForEmptySource(@TempDir Path dir)
            throws Exception {
        CsvExporter exporter =
                new CsvExporter(COLUMNS, 10);
        Path file = dir.resolve("empty.csv");
        ExportReceipt receipt = exporter.export(
                new CountingSource(List.of()), file);
        assertThat(receipt.rows()).isZero();
        assertThat(Files.readString(
                file, StandardCharsets.UTF_8))
                .isEqualTo("site_id,content\r\n");
    }

    @Test
    void rejectsBadShapes() {
        assertThatThrownBy(
                () -> new CsvExporter(List.of(), 10))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new CsvExporter(
                COLUMNS, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThat(CsvExporter.escape("plain"))
                .isEqualTo("plain");
    }

    @Test
    void propagatesMidStreamFailure(@TempDir Path dir) {
        CsvExporter exporter =
                new CsvExporter(COLUMNS, 10);
        FlakySource source = new FlakySource(List.of(
                new ExportRow(COLUMNS,
                        List.of("s-1", "x"))));
        assertThatThrownBy(() -> exporter.export(source,
                dir.resolve("audit.csv")))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining(
                        "injected read failure");
    }
}
