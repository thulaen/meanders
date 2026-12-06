// REQ: REQ-27-002
package org.meanders.settings.api;

import java.util.Objects;

/** Authority, restart, and range provenance metadata (Part 27). */
public record SettingPolicy(
        ChangeAuthority authority,
        RestartPolicy restart,
        RangeStatus rangeStatus) {

    /** Who may change a setting or its range (Part 27). */
    public enum ChangeAuthority {
        OWNER_ADR("Owner (ADR)"),
        OWNER("Owner"),
        OPERATOR("Operator");

        private final String label;

        ChangeAuthority(String label) {
            this.label = label;
        }

        public String label() {
            return label;
        }
    }

    /** Whether changing a setting takes effect hot or requires restart. */
    public enum RestartPolicy {
        HOT,
        RESTART_REQUIRED
    }

    /** Provenance status of the allowed range in Part 27. */
    public enum RangeStatus {
        APPROVED("approved"),
        STATED("stated"),
        PROPOSED("proposed");

        private final String label;

        RangeStatus(String label) {
            this.label = label;
        }

        public String label() {
            return label;
        }
    }

    public SettingPolicy {
        Objects.requireNonNull(authority, "authority");
        Objects.requireNonNull(restart, "restart");
        Objects.requireNonNull(rangeStatus, "rangeStatus");
    }

    /** Unit and policy metadata attached to a setting specification. */
    public record Meta(String unit, SettingPolicy policy) {
        public Meta {
            if (Objects.requireNonNull(unit, "unit").isBlank()) {
                throw new IllegalArgumentException("unit must not be blank");
            }
            Objects.requireNonNull(policy, "policy");
        }
    }
}
