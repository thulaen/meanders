// REQ: REQ-27-009
package org.meanders.settings.api;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Comparator;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Objects;
import java.util.Set;

/** Checkpoint retention evaluator per Part 14 and Part 27 (REQ-27-009). */
public interface CheckpointRetentionPolicy {

    /** Checkpoint metadata needed for retention classification. */
    record Entry(
            String checkpointId, Instant createdAt, boolean successful) {
        public Entry {
            if (Objects.requireNonNull(checkpointId, "checkpointId")
                    .isBlank()) {
                throw new IllegalArgumentException("blank checkpointId");
            }
            Objects.requireNonNull(createdAt, "createdAt");
        }
    }

    /** Partition of checkpoint IDs into kept vs eligible for deletion. */
    record Decision(Set<String> keepIds, Set<String> deleteIds) {
        public Decision {
            keepIds = Set.copyOf(Objects.requireNonNull(keepIds, "keepIds"));
            deleteIds = Set.copyOf(
                    Objects.requireNonNull(deleteIds, "deleteIds"));
        }
    }

    /** Evaluates which checkpoints to keep vs delete for one job. */
    static Decision evaluate(
            List<Entry> entries, ValidatedSettings settings, Instant now) {
        Objects.requireNonNull(entries, "entries");
        Objects.requireNonNull(settings, "settings");
        Objects.requireNonNull(now, "now");
        int days = settings.intValue("checkpoint.retention_days");
        int minRuns = settings.intValue("checkpoint.retention_min_runs");
        Instant cutoff = now.minus(days, ChronoUnit.DAYS);

        Set<String> keep = new LinkedHashSet<>();
        for (Entry e : entries) {
            if (!e.createdAt().isBefore(cutoff)) {
                keep.add(e.checkpointId());
            }
        }
        entries.stream().filter(Entry::successful)
                .sorted(Comparator.comparing(Entry::createdAt).reversed()
                        .thenComparing(Entry::checkpointId))
                .limit(minRuns)
                .forEach(e -> keep.add(e.checkpointId()));

        Set<String> delete = new LinkedHashSet<>();
        for (Entry e : entries) {
            if (!keep.contains(e.checkpointId())) {
                delete.add(e.checkpointId());
            }
        }
        return new Decision(keep, delete);
    }
}
