// REQ: REQ-05-058
// REQ: REQ-13-053
// REQ: REQ-14-063
package org.meanders.storage.archive.api;

import java.util.List;
import java.util.Objects;

/**
 * Receipt for one finished export file set: file
 * names written, rows exported, bytes on disk.
 */
public record ExportReceipt(
        List<String> files,
        long rows,
        long bytes) {

    public ExportReceipt {
        Objects.requireNonNull(files, "files");
        if (rows < 0) {
            throw new IllegalArgumentException(
                    "rows must be >= 0");
        }
        if (bytes < 0) {
            throw new IllegalArgumentException(
                    "bytes must be >= 0");
        }
        files = List.copyOf(files);
    }
}
