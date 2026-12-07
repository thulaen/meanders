// REQ: REQ-05-058
package org.meanders.storage.archive.api;

import java.util.List;
import java.util.Objects;

/**
 * One exportable row: ordered column names with the
 * positional values for one table row. Times travel
 * as ISO-8601 strings; the caller maps them onward.
 */
public record ExportRow(
        List<String> columnNames,
        List<String> values) {

    public ExportRow {
        Objects.requireNonNull(columnNames, "columnNames");
        Objects.requireNonNull(values, "values");
        if (columnNames.isEmpty()) {
            throw new IllegalArgumentException(
                    "columnNames must be non-empty");
        }
        if (columnNames.size() != values.size()) {
            throw new IllegalArgumentException(
                    "values must match columnNames");
        }
        columnNames = List.copyOf(columnNames);
        values = List.copyOf(values);
    }

    /**
     * Value under the named column.
     */
    public String get(String name) {
        Objects.requireNonNull(name, "name");
        int index = columnNames.indexOf(name);
        if (index < 0) {
            throw new IllegalArgumentException(
                    "unknown column: " + name);
        }
        return values.get(index);
    }
}
