// REQ: REQ-05-058
package org.meanders.storage.archive.internal;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import org.meanders.storage.archive.api.ExportRow;
import org.meanders.storage.archive.api.RowSource;

/** List-backed chunk sources for exporter tests. */
final class ArchiveExportSupport {

    /** Counts readChunk calls to prove chunking. */
    static final class CountingSource
            implements RowSource {
        private final List<ExportRow> rows;
        private final AtomicInteger calls =
                new AtomicInteger();

        CountingSource(List<ExportRow> rows) {
            this.rows = List.copyOf(rows);
        }

        int calls() {
            return calls.get();
        }

        @Override
        public List<ExportRow> readChunk(
                long offset, int limit) {
            calls.incrementAndGet();
            if (offset < 0 || limit <= 0) {
                throw new IllegalArgumentException(
                        "bad window");
            }
            if (offset >= rows.size()) {
                return List.of();
            }
            int end = (int) Math.min(rows.size(),
                    offset + limit);
            return new ArrayList<>(
                    rows.subList((int) offset, end));
        }

        @Override
        public long estimateCount() {
            return rows.size();
        }
    }

    private ArchiveExportSupport() {
    }

    /** Fails on the second readChunk to prove propagation. */
    static final class FlakySource implements RowSource {
        private final List<ExportRow> rows;
        private final AtomicInteger calls =
                new AtomicInteger();

        FlakySource(List<ExportRow> rows) {
            this.rows = List.copyOf(rows);
        }

        @Override
        public List<ExportRow> readChunk(
                long offset, int limit) {
            if (calls.incrementAndGet() > 1) {
                throw new IllegalStateException(
                        "injected read failure");
            }
            int end = (int) Math.min(rows.size(),
                    offset + limit);
            return new ArrayList<>(rows.subList(
                    (int) offset, end));
        }

        @Override
        public long estimateCount() {
            return rows.size();
        }
    }

    static List<ExportRow> rows(
            List<String> columns, int count) {
        List<ExportRow> out = new ArrayList<>();
        for (int i = 0; i < count; i++) {
            List<String> values = new ArrayList<>();
            for (String column : columns) {
                values.add(column + "-" + i);
            }
            out.add(new ExportRow(columns, values));
        }
        return List.copyOf(out);
    }
}
