// REQ: REQ-27-008
// REQ: REQ-32-006
package org.meanders.settings.api;

import java.time.LocalDate;
import java.util.Objects;
import java.util.regex.Pattern;
import org.jspecify.annotations.Nullable;

/** Canonical metadata and lifecycle rules for OpenFeature flags (Part 27). */
public record FeatureFlagMeta(
        String key,
        String ownerModule,
        String purpose,
        Lifecycle lifecycle) {

    /** OpenFeature flag graduation stage (Part 32). */
    public enum Stage {
        INTRODUCE,
        VERIFY,
        GRADUATE_AND_REMOVE
    }

    /** Lifecycle and mandatory removal/extension policy (REQ-32-006). */
    public record Lifecycle(
            Stage stage,
            boolean m110KillSwitchRequired,
            LocalDate removalDate,
            @Nullable String extensionAdr,
            @Nullable LocalDate extendedRemovalDate) {

        private static final Pattern ADR_RE = Pattern.compile("^ADR-[0-9]{4}$");

        public Lifecycle {
            Objects.requireNonNull(stage, "stage");
            Objects.requireNonNull(removalDate, "removalDate");
            if (extensionAdr != null) {
                if (!ADR_RE.matcher(extensionAdr).matches()) {
                    throw new IllegalArgumentException(
                            "invalid extension ADR: " + extensionAdr);
                }
                if (extendedRemovalDate == null
                        || !extendedRemovalDate.isAfter(removalDate)) {
                    throw new IllegalArgumentException(
                            "extendedRemovalDate must be after removalDate");
                }
            } else if (extendedRemovalDate != null) {
                throw new IllegalArgumentException(
                        "extendedRemovalDate requires extensionAdr");
            }
        }

        public LocalDate effectiveRemovalDate() {
            return extendedRemovalDate != null
                    ? extendedRemovalDate : removalDate;
        }
    }

    public FeatureFlagMeta {
        if (Objects.requireNonNull(key, "key").isBlank()
                || Objects.requireNonNull(ownerModule, "ownerModule").isBlank()
                || Objects.requireNonNull(purpose, "purpose").isBlank()) {
            throw new IllegalArgumentException("blank flag metadata field");
        }
        Objects.requireNonNull(lifecycle, "lifecycle");
    }
}
