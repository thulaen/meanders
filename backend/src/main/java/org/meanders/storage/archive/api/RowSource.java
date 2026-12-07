// REQ: REQ-05-058
package org.meanders.storage.archive.api;

import java.util.List;

/**
 * Bounded chunk source for one table (Part 5). The
 * exporters page through offset/limit windows so a
 * full table is never held in memory at once.
 */
public interface RowSource {

    /**
     * Up to limit rows from offset; empty when done.
     */
    List<ExportRow> readChunk(long offset, int limit);

    /**
     * Best-effort total row estimate for progress.
     */
    long estimateCount();
}
