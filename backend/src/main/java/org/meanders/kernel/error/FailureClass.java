// REQ: REQ-25-006
// REQ: REQ-28-001
package org.meanders.kernel.error;

/** Canonical retry/failure categories from Parts 22 and 28. */
public enum FailureClass {
    TRANSIENT("transient", true),
    SOURCE_GONE("source_gone", false),
    AUTH_OR_PERMISSION("auth_or_permission", false),
    INVALID_INPUT("invalid_input", false),
    POLICY_MISMATCH("policy_mismatch", false),
    RESOURCE_EXHAUSTION("resource_exhaustion", true),
    INTERNAL_DEFECT("internal_defect", false),
    UNKNOWN("unknown", false);

    private final String wireName;
    private final boolean retryable;

    FailureClass(String wireName, boolean retryable) {
        this.wireName = wireName;
        this.retryable = retryable;
    }

    public String wireName() { return wireName; }
    public boolean isRetryable() { return retryable; }
}
