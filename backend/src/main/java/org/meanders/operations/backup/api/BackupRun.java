// REQ: REQ-26-009
package org.meanders.operations.backup.api;

import java.util.Objects;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;

/** Sealed 5-state backup run lifecycle (Part 26). */
public sealed interface BackupRun
        permits BackupRun.IDLE, BackupRun.RUNNING,
        BackupRun.VERIFYING, BackupRun.DONE,
        BackupRun.FAILED {

    /** Retry budget for starts from IDLE. */
    int MAX_ATTEMPTS = 3;

    int attempts();

    record IDLE(int attempts) implements BackupRun {
        public IDLE {
            checkAttempts(attempts);
        }
    }

    record RUNNING(int attempts)
            implements BackupRun {
        public RUNNING {
            checkAttempts(attempts);
        }
    }

    record VERIFYING(int attempts)
            implements BackupRun {
        public VERIFYING {
            checkAttempts(attempts);
        }
    }

    record DONE(int attempts) implements BackupRun {
        public DONE {
            checkAttempts(attempts);
        }
    }

    record FAILED(int attempts, String errorCode)
            implements BackupRun {
        public FAILED {
            checkAttempts(attempts);
            checkCode(errorCode);
        }
    }

    /**
     * Applies one event; illegal pairs return a
     * typed Conflict and change nothing (Part 26).
     */
    static Result<BackupRun> transition(BackupRun run,
            BackupEvent event) {
        Objects.requireNonNull(run, "run");
        Objects.requireNonNull(event, "event");
        return switch (run) {
            case IDLE r -> fromIdle(r, event);
            case RUNNING r -> fromRunning(r, event);
            case VERIFYING r -> fromVerifying(r,
                    event);
            case DONE r -> fromTerminal(r, event);
            case FAILED r -> fromTerminal(r, event);
        };
    }

    private static Result<BackupRun> fromIdle(IDLE run,
            BackupEvent event) {
        return switch (event) {
            case BackupEvent.Start _ -> start(run);
            case BackupEvent.VerifyOk _ -> illegal(
                    run, event);
            case BackupEvent.VerifyFail _ -> illegal(
                    run, event);
            case BackupEvent.Finish _ -> illegal(run,
                    event);
            case BackupEvent.Fail _ -> illegal(run,
                    event);
        };
    }

    private static Result<BackupRun> start(IDLE run) {
        if (run.attempts() >= MAX_ATTEMPTS) {
            return Result.err(new DomainError.Conflict(
                    ErrorCode.of(
                            "operations.backup.busy"),
                    "Backup retry budget spent"));
        }
        return Result.ok(
                new RUNNING(run.attempts() + 1));
    }

    private static Result<BackupRun> fromRunning(
            RUNNING run, BackupEvent event) {
        return switch (event) {
            case BackupEvent.Start _ -> illegal(run,
                    event);
            case BackupEvent.VerifyOk _ -> Result.ok(
                    new VERIFYING(run.attempts()));
            case BackupEvent.VerifyFail _ -> Result.ok(
                    new FAILED(run.attempts(),
                            "operations.backup"
                                    + ".verify-failed"));
            case BackupEvent.Finish _ -> illegal(run,
                    event);
            case BackupEvent.Fail f -> Result.ok(
                    new FAILED(run.attempts(),
                            f.errorCode()));
        };
    }

    private static Result<BackupRun> fromVerifying(
            VERIFYING run, BackupEvent event) {
        return switch (event) {
            case BackupEvent.Start _ -> illegal(run,
                    event);
            case BackupEvent.VerifyOk _ -> illegal(run,
                    event);
            case BackupEvent.VerifyFail _ -> Result.ok(
                    new FAILED(run.attempts(),
                            "operations.backup"
                                    + ".verify-failed"));
            case BackupEvent.Finish _ -> Result.ok(
                    new DONE(run.attempts()));
            case BackupEvent.Fail f -> Result.ok(
                    new FAILED(run.attempts(),
                            f.errorCode()));
        };
    }

    private static Result<BackupRun> fromTerminal(
            BackupRun run, BackupEvent event) {
        return switch (event) {
            case BackupEvent.Start _ -> Result.ok(
                    new IDLE(0));
            case BackupEvent.VerifyOk _ -> illegal(
                    run, event);
            case BackupEvent.VerifyFail _ -> illegal(
                    run, event);
            case BackupEvent.Finish _ -> illegal(run,
                    event);
            case BackupEvent.Fail _ -> illegal(run,
                    event);
        };
    }

    private static Result<BackupRun> illegal(
            BackupRun run, BackupEvent event) {
        return Result.err(new DomainError.Conflict(
                ErrorCode.of(
                        "operations.backup.illegal"),
                "Illegal "
                        + event.getClass().getSimpleName()
                        + " for "
                        + run.getClass().getSimpleName()));
    }

    private static void checkAttempts(int attempts) {
        if (attempts < 0 || attempts > MAX_ATTEMPTS) {
            throw new IllegalArgumentException(
                    "attempts must be 0.."
                            + MAX_ATTEMPTS);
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
