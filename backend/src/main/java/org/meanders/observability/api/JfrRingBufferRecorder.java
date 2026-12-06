// REQ: REQ-14-028
// REQ: REQ-30-005
package org.meanders.observability.api;

import java.nio.file.Path;
import java.time.Duration;
import java.util.Objects;
import java.util.regex.Pattern;
import org.meanders.kernel.error.Result;

/**
 * Bounded JFR ring-buffer recorder under configured data root (Parts 14, 30).
 *
 * <p>Container runtimes must also configure
 * {@code -XX:FlightRecorderOptions=repository=<dataRoot>/jfr-repo} (or
 * {@code -Djava.io.tmpdir=<dataRoot>/tmp}) so live JFR chunks stay off the OS
 * drive per Rule 5 and Part 30.
 */
public interface JfrRingBufferRecorder extends AutoCloseable {

    Duration MAX_RING_AGE = Duration.ofMinutes(30);
    long MIN_RING_BYTES = 1_048_576L;
    long MAX_RING_BYTES = 104_857_600L;
    int MAX_RETAINED_DUMPS = 32;

    /** Validated JFR ring-buffer settings bounded by Part 30 caps. */
    record Config(
            Path dataRoot, Path dumpDirectory, String serviceName,
            Duration maxAge, long maxSizeBytes, int maxRetainedDumps) {

        private static final Pattern SVC_RE =
                Pattern.compile("[a-z][a-z0-9_-]{0,31}");

        public Config {
            Path normRoot = Objects.requireNonNull(dataRoot, "dataRoot")
                    .normalize();
            if (!normRoot.isAbsolute()) {
                throw new IllegalArgumentException("dataRoot must be absolute");
            }
            Path normDump = Objects.requireNonNull(dumpDirectory,
                    "dumpDirectory").normalize();
            if (!normDump.startsWith(normRoot)) {
                throw new IllegalArgumentException(
                        "dumpDirectory must stay inside dataRoot");
            }
            dataRoot = normRoot;
            dumpDirectory = normDump;
            if (!SVC_RE.matcher(Objects.requireNonNull(serviceName, "svc"))
                    .matches()) {
                throw new IllegalArgumentException("invalid serviceName");
            }
            Objects.requireNonNull(maxAge, "maxAge");
            validateBounds(maxAge, maxSizeBytes, maxRetainedDumps);
        }

        private static void validateBounds(
                Duration maxAge, long maxSizeBytes, int maxRetainedDumps) {
            if (maxAge.isZero() || maxAge.isNegative()
                    || maxAge.compareTo(MAX_RING_AGE) > 0) {
                throw new IllegalArgumentException("maxAge 1ns..30m");
            }
            if (maxSizeBytes < MIN_RING_BYTES
                    || maxSizeBytes > MAX_RING_BYTES) {
                throw new IllegalArgumentException("maxSizeBytes 1MB..100MB");
            }
            if (maxRetainedDumps < 1 || maxRetainedDumps > MAX_RETAINED_DUMPS) {
                throw new IllegalArgumentException("maxRetainedDumps 1..32");
            }
        }
    }

    Result<Boolean> start();

    Result<Path> dump(IncidentKey incidentKey);

    boolean isRunning();

    @Override void close();
}
