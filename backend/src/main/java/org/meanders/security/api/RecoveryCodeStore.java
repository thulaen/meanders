// REQ: REQ-13-067
// REQ: REQ-28-001
package org.meanders.security.api;

import java.util.List;
import java.util.Objects;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.OwnerAuthModels.SaltedDigest;

/** Offline single-use recovery code generator and verifier (ADR-0041). */
public interface RecoveryCodeStore {
    /** Policy for offline recovery codes (Part 13 / ADR-0041 defaults). */
    record Policy(int count, int length, int warnBelow) {
        public static final int DEFAULT_COUNT = 10;
        public static final int DEFAULT_LENGTH = 20;
        public static final int DEFAULT_WARN_BELOW = 3;
        public Policy {
            if (count < 8 || count > 20 || length < 16 || length > 64
                    || warnBelow < 1 || warnBelow > 5) {
                throw new IllegalArgumentException("Invalid recovery policy");
            }
        }
        public static Policy defaults() {
            return new Policy(
                    DEFAULT_COUNT, DEFAULT_LENGTH, DEFAULT_WARN_BELOW);
        }
    }
    /** Immutable hashed set of remaining single-use recovery codes. */
    record CodeSet(String setId, Policy policy, List<SaltedDigest> entries) {
        public CodeSet {
            Objects.requireNonNull(setId, "setId");
            Objects.requireNonNull(policy, "policy");
            entries = List.copyOf(Objects.requireNonNull(entries, "entries"));
            if (!SecretStore.isValidName(setId)) {
                throw new IllegalArgumentException("Invalid recovery setId");
            }
        }
        public int remaining() { return entries.size(); }
        public boolean isLow() { return entries.size() < policy.warnBelow(); }
        @Override public String toString() {
            return "RecoveryCodeSet[setId=" + setId
                    + ",remaining=" + entries.size() + "]";
        }
    }
    /** Plaintext codes shown once at generation plus the stored hashed set. */
    record GeneratedSet(
            List<RedactedSecret> plaintextCodes, CodeSet codeSet) {
        public GeneratedSet {
            plaintextCodes = List.copyOf(Objects.requireNonNull(
                    plaintextCodes, "plaintextCodes"));
            Objects.requireNonNull(codeSet, "codeSet");
        }
        @Override public String toString() {
            return "GeneratedRecoverySet[setId=" + codeSet.setId()
                    + ",count=" + plaintextCodes.size() + "]";
        }
    }
    /** Outcome of consuming a single-use recovery code. */
    record Consumption(CodeSet updatedSet, int remaining, boolean lowWarning) {
        public Consumption { Objects.requireNonNull(updatedSet, "updatedSet"); }
    }
    Result<GeneratedSet> generateSet(Policy policy);
    Result<Consumption> consume(CodeSet codeSet, RedactedSecret candidateCode);
}
