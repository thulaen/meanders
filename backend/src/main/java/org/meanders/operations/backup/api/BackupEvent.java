// REQ: REQ-26-009
package org.meanders.operations.backup.api;

import java.time.Instant;
import java.util.Objects;

/** Closed backup-run event set for transition. */
public sealed interface BackupEvent
        permits BackupEvent.Start,
        BackupEvent.VerifyOk, BackupEvent.VerifyFail,
        BackupEvent.Finish, BackupEvent.Fail {

    /** A backup run starts. */
    record Start(Instant at)
            implements BackupEvent {
        public Start {
            Objects.requireNonNull(at, "at");
        }
    }

    /** The backup committed; verification begins. */
    record VerifyOk(Instant at)
            implements BackupEvent {
        public VerifyOk {
            Objects.requireNonNull(at, "at");
        }
    }

    /** Verification found a corrupt backup. */
    record VerifyFail(String reason, Instant at)
            implements BackupEvent {
        public VerifyFail {
            checkReason(reason);
            Objects.requireNonNull(at, "at");
        }
    }

    /** Verification passed; the run is done. */
    record Finish(Instant at)
            implements BackupEvent {
        public Finish {
            Objects.requireNonNull(at, "at");
        }
    }

    /** The run or verification failed outright. */
    record Fail(String errorCode, Instant at)
            implements BackupEvent {
        public Fail {
            checkCode(errorCode);
            Objects.requireNonNull(at, "at");
        }
    }

    private static void checkReason(String reason) {
        Objects.requireNonNull(reason, "reason");
        if (reason.isBlank()) {
            throw new IllegalArgumentException(
                    "reason must be non-blank");
        }
    }

    private static void checkCode(String errorCode) {
        Objects.requireNonNull(errorCode, "errorCode");
        if (errorCode.isBlank()) {
            throw new IllegalArgumentException(
                    "errorCode must be non-blank");
        }
    }
}
