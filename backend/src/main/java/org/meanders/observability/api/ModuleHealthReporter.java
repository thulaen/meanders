// REQ: REQ-30-002
// REQ: REQ-30-009
package org.meanders.observability.api;

import java.time.Instant;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.regex.Pattern;

/** Push SPI for module health/lag metrics and hot config reload (Gap 238). */
public interface ModuleHealthReporter {

    Set<String> FORBIDDEN_METRIC_TAGS = Set.of(
            "page_id", "thread_id", "post_id", "url", "token",
            "raw_error", "user_id", "email", "session_id", "query", "body");

    enum HealthState {
        HEALTHY(0), DEGRADED(1), UNHEALTHY(2), STOPPED(3);
        private final int code;
        HealthState(int code) { this.code = code; }
        public int code() { return code; }
    }

    /** Immutable redacted module health snapshot for heavy-window fallback. */
    record HealthSnapshot(
            String module, HealthState state, long lagSeconds,
            long backlogCount, Instant updatedAt, String detail) {

        private static final Pattern MOD_RE = Pattern.compile(
                "[a-z][a-z0-9_-]{0,31}");

        public HealthSnapshot {
            if (!MOD_RE.matcher(Objects.requireNonNull(module, "module"))
                    .matches()) {
                throw new IllegalArgumentException("invalid module name");
            }
            Objects.requireNonNull(state, "state");
            if (lagSeconds < 0L || backlogCount < 0L) {
                throw new IllegalArgumentException("negative lag or backlog");
            }
            Objects.requireNonNull(updatedAt, "updatedAt");
            Objects.requireNonNull(detail, "detail");
        }
    }

    /** Hot-reloaded observability settings pushed from settings (Part 27). */
    record HotConfig(
            int logsRetentionDays, int tracesSamplingRatePct,
            int aegisLessonsCacheTtlMinutes) {
        public HotConfig {
            if (logsRetentionDays < 7 || logsRetentionDays > 90) {
                throw new IllegalArgumentException("logsRetentionDays 7..90");
            }
            if (tracesSamplingRatePct < 1 || tracesSamplingRatePct > 100) {
                throw new IllegalArgumentException("samplingRatePct 1..100");
            }
            if (aegisLessonsCacheTtlMinutes < 1
                    || aegisLessonsCacheTtlMinutes > 60) {
                throw new IllegalArgumentException("lessonsCacheTtl 1..60");
            }
        }

        public static HotConfig defaults() {
            return new HotConfig(14, 10, 15);
        }
    }

    void reportHealth(
            String module, HealthState state, long lagSeconds,
            long backlogCount, String rawDetail);

    Map<String, HealthSnapshot> snapshots();

    void pushConfig(HotConfig config);

    HotConfig currentConfig();
}
