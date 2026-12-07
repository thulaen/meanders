// REQ: REQ-14-078
// REQ: REQ-34-005
package org.meanders.jobs.window.internal;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Objects;
import java.util.OptionalDouble;
import org.jspecify.annotations.Nullable;

/**
 * Best-effort kernel PSI and cgroup memory reader. Missing
 * or unreadable files degrade to empty and UNKNOWN_BYTES
 * and never throw, so the ladder sees gaps as no signal.
 */
@FunctionalInterface
public interface PsiProbe {

    /** Reads one sample now; never throws. */
    Sample read();

    /** One PSI plus non-reclaimable memory sample. */
    record Sample(OptionalDouble someAvg10,
            OptionalDouble fullAvg10,
            long nonReclaimableBytes) {
        /** Sentinel when memory.stat is missing. */
        public static final long UNKNOWN_BYTES = -1L;

        public Sample {
            Objects.requireNonNull(someAvg10, "someAvg10");
            Objects.requireNonNull(fullAvg10, "fullAvg10");
            if (nonReclaimableBytes < UNKNOWN_BYTES) {
                throw new IllegalArgumentException(
                        "nonReclaimableBytes must be >= -1");
            }
        }
    }

    /** Production probe on the live kernel files. */
    static PsiProbe system() {
        return ofPaths(Path.of("/proc/pressure/memory"),
                Path.of("/sys/fs/cgroup/memory.stat"));
    }

    /** Probe on explicit files; tests pass temp files. */
    static PsiProbe ofPaths(Path pressure, Path stat) {
        Objects.requireNonNull(pressure, "pressure");
        Objects.requireNonNull(stat, "stat");
        return () -> readSample(pressure, stat);
    }

    private static Sample readSample(Path pressure,
            Path stat) {
        String psi = readAll(pressure);
        return new Sample(parseAvg(psi, "some"),
                parseAvg(psi, "full"),
                nonReclaimable(readAll(stat)));
    }

    private static long nonReclaimable(
            @Nullable String body) {
        if (body == null) {
            return Sample.UNKNOWN_BYTES;
        }
        return memValue(body, "anon")
                + memValue(body, "slab_unreclaimable");
    }

    /** Parses the avg10 percent of one PSI line kind. */
    private static OptionalDouble parseAvg(
            @Nullable String body, String kind) {
        if (body == null) {
            return OptionalDouble.empty();
        }
        String prefix = kind + " ";
        for (String line : body.lines().toList()) {
            OptionalDouble hit = avgFrom(line, prefix);
            if (hit.isPresent()) {
                return hit;
            }
        }
        return OptionalDouble.empty();
    }

    private static OptionalDouble avgFrom(String line,
            String prefix) {
        if (!line.startsWith(prefix)) {
            return OptionalDouble.empty();
        }
        int start = line.indexOf("avg10=",
                prefix.length());
        if (start < 0) {
            return OptionalDouble.empty();
        }
        start += "avg10=".length();
        int end = start;
        while (end < line.length()
                && !isBlank(line.charAt(end))) {
            end++;
        }
        return fraction(line.substring(start, end));
    }

    private static OptionalDouble fraction(String raw) {
        double pct;
        try {
            pct = Double.parseDouble(raw);
        } catch (NumberFormatException ex) {
            return OptionalDouble.empty();
        }
        if (!(pct >= 0.0) || pct > 100.0) {
            return OptionalDouble.empty();
        }
        return OptionalDouble.of(pct / 100.0);
    }

    /** Sums non-negative values of one memory.stat key. */
    private static long memValue(String body, String key) {
        long total = 0L;
        for (String line : body.lines().toList()) {
            int gap = firstBlank(line);
            if (gap < 0) {
                continue;
            }
            if (!line.substring(0, gap).equals(key)) {
                continue;
            }
            String rest = line.substring(gap).trim();
            if (hasBlank(rest)) {
                continue;
            }
            total += nonNegative(rest);
        }
        return total;
    }

    private static int firstBlank(String line) {
        for (int i = 0; i < line.length(); i++) {
            if (isBlank(line.charAt(i))) {
                return i;
            }
        }
        return -1;
    }

    private static boolean hasBlank(String text) {
        return firstBlank(text) >= 0;
    }

    private static boolean isBlank(char c) {
        return c == ' ' || c == '\t';
    }

    private static long nonNegative(String raw) {
        try {
            return Math.max(0L, Long.parseLong(raw));
        } catch (NumberFormatException ex) {
            return 0L;
        }
    }

    private static @Nullable String readAll(Path file) {
        try {
            byte[] raw = Files.readAllBytes(file);
            return new String(raw, StandardCharsets.UTF_8);
        } catch (IOException | RuntimeException ex) {
            return null;
        }
    }
}
