// REQ: REQ-13-020
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.api;

import java.time.Duration;
import java.time.Instant;
import java.util.Objects;
import java.util.function.Consumer;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.OwnerAuthModels.*;

/** Console-only first-boot owner enrollment token service (Gap 201). */
public interface FirstBootEnrollment {
    /** State of a pending or spent console-only enrollment token. */
    record Pending(
            SaltedDigest tokenHash, Instant expiresAt, boolean completed) {
        public Pending {
            Objects.requireNonNull(tokenHash, "tokenHash");
            Objects.requireNonNull(expiresAt, "expiresAt");
        }
        public Pending markCompleted() {
            return new Pending(tokenHash, expiresAt, true);
        }
        @Override public String toString() {
            return "PendingEnrollment[expiresAt=" + expiresAt
                    + ",completed=" + completed + "]";
        }
    }
    /** Complete first-boot enrollment submission (Gap 201). */
    record Submission(
            RedactedSecret token, RedactedSecret password,
            RedactedSecret totpSecret, String totpCode,
            boolean recoveryCodesDownloaded) {
        public Submission {
            Objects.requireNonNull(token, "token");
            Objects.requireNonNull(password, "password");
            Objects.requireNonNull(totpSecret, "totpSecret");
            Objects.requireNonNull(totpCode, "totpCode");
        }
        @Override public String toString() {
            return "EnrollmentSubmission[recoveryCodesDownloaded="
                    + recoveryCodesDownloaded + "]";
        }
    }
    /** Result of completed first-boot enrollment (marks token single-use). */
    record Completed(
            Pending spentEnrollment,
            PasswordHash passwordHash, long acceptedTotpStep) {
        public Completed {
            Objects.requireNonNull(spentEnrollment, "spentEnrollment");
            Objects.requireNonNull(passwordHash, "passwordHash");
        }
    }
    Result<Pending> issue(Duration ttl, Consumer<String> consoleSink);
    Result<Completed> complete(Pending pending, Submission submission);
}
