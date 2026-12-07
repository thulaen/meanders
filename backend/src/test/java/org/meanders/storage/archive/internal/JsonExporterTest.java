// REQ: REQ-05-058
package org.meanders.storage.archive.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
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

/** Unit tests for the JSON streaming exporter. */
class JsonExporterTest {

    private static final List<String> COLUMNS =
            List.of("site_id", "content");

    private static final ObjectMapper MAPPER =
            new ObjectMapper();

    @Test
    void writesArrayOfObjects(@TempDir Path dir)
            throws Exception {
        JsonExporter exporter = new JsonExporter(2);
        CountingSource source = new CountingSource(
                ArchiveExportSupport.rows(COLUMNS, 5));
        Path file = dir.resolve("audit.json");
        ExportReceipt receipt =
                exporter.export(source, file);
        assertThat(receipt.rows()).isEqualTo(5);
        assertThat(receipt.files())
                .containsExactly("audit.json");
        assertThat(source.calls()).isEqualTo(4);
        JsonNode tree = MAPPER.readTree(file.toFile());
        assertThat(tree.isArray()).isTrue();
        assertThat(tree.size()).isEqualTo(5);
        assertThat(tree.get(0).get("site_id").asText())
                .isEqualTo("site_id-0");
        assertThat(tree.get(4).get("content").asText())
                .isEqualTo("content-4");
    }

    @Test
    void escapesSpecialCharacters(@TempDir Path dir)
            throws Exception {
        JsonExporter exporter = new JsonExporter(10);
        Path file = dir.resolve("esc.json");
        exporter.export(new CountingSource(List.of(
                new ExportRow(COLUMNS, List.of("s-1",
                        "quote \" back \\ slash")),
                new ExportRow(COLUMNS, List.of("s-2",
                        "caf\u00e9 \u2615\nnewline")))),
                file);
        JsonNode tree = MAPPER.readTree(file.toFile());
        assertThat(tree.size()).isEqualTo(2);
        assertThat(tree.get(0).get("content").asText())
                .isEqualTo("quote \" back \\ slash");
        assertThat(tree.get(1).get("content").asText())
                .isEqualTo("caf\u00e9 \u2615\nnewline");
    }

    @Test
    void writesEmptyArrayForEmptySource(@TempDir Path dir)
            throws Exception {
        JsonExporter exporter = new JsonExporter(10);
        Path file = dir.resolve("empty.json");
        ExportReceipt receipt = exporter.export(
                new CountingSource(List.of()), file);
        assertThat(receipt.rows()).isZero();
        JsonNode tree = MAPPER.readTree(file.toFile());
        assertThat(tree.isArray()).isTrue();
        assertThat(tree.size()).isZero();
    }

    @Test
    void rejectsNonPositiveChunkRows() {
        assertThatThrownBy(() -> new JsonExporter(0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new JsonExporter(-2))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void propagatesMidStreamFailure(@TempDir Path dir) {
        JsonExporter exporter = new JsonExporter(10);
        FlakySource source = new FlakySource(List.of(
                new ExportRow(COLUMNS,
                        List.of("s-1", "x"))));
        assertThatThrownBy(() -> exporter.export(source,
                dir.resolve("audit.json")))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining(
                        "injected read failure");
    }
}
