// REQ: REQ-05-058
package org.meanders.storage.archive.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;

/** Unit tests for ExportRow and ExportReceipt. */
class ExportRowTest {

    @Test
    void readsValuesByColumnName() {
        ExportRow row = new ExportRow(
                List.of("site_id", "content"),
                List.of("site-1", "hello"));
        assertThat(row.get("site_id")).isEqualTo("site-1");
        assertThat(row.get("content")).isEqualTo("hello");
    }

    @Test
    void rejectsBadShapes() {
        assertThatThrownBy(() -> new ExportRow(
                List.of(), List.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ExportRow(
                List.of("a"), List.of("1", "2")))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ExportRow(
                List.of("a"), List.of("1")).get("zzz"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void copiesInputLists() {
        List<String> names = new ArrayList<>();
        names.add("a");
        List<String> values = new ArrayList<>();
        values.add("1");
        ExportRow row = new ExportRow(names, values);
        names.add("b");
        values.add("2");
        assertThat(row.columnNames()).containsExactly("a");
        assertThat(row.values()).containsExactly("1");
    }

    @Test
    void acceptsValidReceipt() {
        ExportReceipt receipt = new ExportReceipt(
                List.of("audit.parquet"), 25, 1024);
        assertThat(receipt.rows()).isEqualTo(25);
        assertThat(receipt.bytes()).isEqualTo(1024);
        assertThat(receipt.files())
                .containsExactly("audit.parquet");
        ExportReceipt empty = new ExportReceipt(
                List.of("empty.json"), 0, 0);
        assertThat(empty.rows()).isZero();
        assertThat(empty.bytes()).isZero();
    }

    @Test
    void rejectsNegativeReceiptCounts() {
        assertThatThrownBy(() -> new ExportReceipt(
                List.of("f"), -1, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ExportReceipt(
                List.of("f"), 0, -1))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
