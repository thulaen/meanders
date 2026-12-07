// REQ: REQ-23-078
// REQ: REQ-23-079
// REQ: REQ-23-080
// REQ: REQ-23-094
// REQ: REQ-29-006
package org.meanders.operations.weekend.internal;

import java.util.EnumSet;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import org.meanders.operations.weekend.api.WeekendStage;

/** In-memory weekend stage checkpoint (Part 26). */
public final class StageCheckpointer {

    private final EnumSet<WeekendStage> done =
            EnumSet.noneOf(WeekendStage.class);

    public void markDone(WeekendStage stage) {
        Objects.requireNonNull(stage, "stage");
        done.add(stage);
    }

    public boolean isDone(WeekendStage stage) {
        Objects.requireNonNull(stage, "stage");
        return done.contains(stage);
    }

    /** Next unfinished stage in S1 to S6 order. */
    public Optional<WeekendStage> resumeFrom() {
        for (WeekendStage stage
                : WeekendStage.values()) {
            if (!done.contains(stage)) {
                return Optional.of(stage);
            }
        }
        return Optional.empty();
    }

    public Set<WeekendStage> finished() {
        return Set.copyOf(done);
    }

    public void reset() {
        done.clear();
    }
}
