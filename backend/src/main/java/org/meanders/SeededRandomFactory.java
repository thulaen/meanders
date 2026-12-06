// REQ: REQ-25-013
package org.meanders;

import java.util.*;
import java.util.random.RandomGenerator;
import org.meanders.kernel.core.*;

/** Factory for deterministic seeded random sources scoped to a run. */
@FunctionalInterface
public interface SeededRandomFactory {
    RandomGenerator.SplittableGenerator forSeed(long seed);
    default RandomGenerator.SplittableGenerator forRun(RunId runId) {
        Objects.requireNonNull(runId, "runId");
        String hex = DerivationKey.of("rng", runId.value().toString()).digest();
        return forSeed(Long.parseUnsignedLong(hex.substring(0, 16), 16));
    }
    static SeededRandomFactory splittable() { return SplittableRandom::new; }
}
