// REQ: REQ-26-009
// REQ: REQ-26-010
package org.meanders.jobs.api;

import java.time.Instant;
import java.util.Objects;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;

/** Sealed 8-state lease job lifecycle (Part 26). */
public sealed interface LeaseJob permits LeaseJob.QUEUED,
        LeaseJob.LEASED, LeaseJob.PAUSING,
        LeaseJob.PAUSED, LeaseJob.SUCCEEDED,
        LeaseJob.FAILED, LeaseJob.BLOCKED, LeaseJob.DEAD {

    String jobId();

    SiteId siteId();

    int attempts();

    /** FAILED code when a blocked job passes its deadline.
     * The caller raises the incident (observability
     * IncidentKey/aegis pipeline); the code only
     * marks the failure. */
    String ESCALATION_CODE = "escalation-deadline-exceeded";

    record QUEUED(String jobId, SiteId siteId, int attempts)
            implements LeaseJob {
        public QUEUED {
            checkJob(jobId, siteId, attempts);
        }
    }

    record LEASED(String jobId, SiteId siteId, long fencingToken,
            String leaseOwner, Instant expiresAt, int attempts)
            implements LeaseJob {
        public LEASED {
            checkJob(jobId, siteId, attempts);
            checkToken(fencingToken);
            checkOwner(leaseOwner);
            Objects.requireNonNull(expiresAt, "expiresAt");
        }
    }

    record PAUSING(String jobId, SiteId siteId, long fencingToken,
            String leaseOwner, Instant expiresAt, int attempts)
            implements LeaseJob {
        public PAUSING {
            checkJob(jobId, siteId, attempts);
            checkToken(fencingToken);
            checkOwner(leaseOwner);
            Objects.requireNonNull(expiresAt, "expiresAt");
        }
    }

    record PAUSED(String jobId, SiteId siteId, int attempts)
            implements LeaseJob {
        public PAUSED {
            checkJob(jobId, siteId, attempts);
        }
    }

    record SUCCEEDED(String jobId, SiteId siteId, int attempts)
            implements LeaseJob {
        public SUCCEEDED {
            checkJob(jobId, siteId, attempts);
        }
    }

    record FAILED(String jobId, SiteId siteId, String errorCode,
            int attempts) implements LeaseJob {
        public FAILED {
            checkJob(jobId, siteId, attempts);
            checkCode(errorCode);
        }
    }

    record BLOCKED(String jobId, SiteId siteId,
            Instant escalationDeadline, int attempts)
            implements LeaseJob {
        public BLOCKED {
            checkJob(jobId, siteId, attempts);
            Objects.requireNonNull(
                    escalationDeadline, "escalationDeadline");
        }
    }

    record DEAD(String jobId, SiteId siteId, int attempts)
            implements LeaseJob {
        public DEAD {
            checkJob(jobId, siteId, attempts);
        }
    }

    /**
     * Applies one event; illegal pairs return a typed
     * Conflict error and change nothing (Part 26).
     * Poison in PAUSED dies via Resume, and a fresh
     * episode is a new linked job in B2 Temporal
     * workflows; here retry stays in-episode with
     * attempts+1, and cross-job linkage (parentJobId)
     * lands with the real workflow runs in B2.
     * Escalation to FAILED only marks the failure;
     * the caller raises the incident.
     */
    static Result<LeaseJob> transition(
            LeaseJob job, LeaseEvent event) {
        Objects.requireNonNull(job, "job");
        Objects.requireNonNull(event, "event");
        return switch (job) {
            case QUEUED q -> fromQueued(q, event);
            case LEASED l -> fromLeased(l, event);
            case PAUSING p -> fromPausing(p, event);
            case PAUSED p -> fromPaused(p, event);
            case SUCCEEDED _ -> illegal(job, event);
            case FAILED _ -> illegal(job, event);
            case BLOCKED b -> fromBlocked(b, event);
            case DEAD _ -> illegal(job, event);
        };
    }

    private static Result<LeaseJob> fromQueued(
            QUEUED job, LeaseEvent event) {
        return switch (event) {
            case LeaseEvent.Claim c -> Result.ok(new LEASED(
                    job.jobId(), job.siteId(), 0L,
                    c.leaseOwner(), c.expiresAt(),
                    job.attempts()));
            case LeaseEvent.Heartbeat _ -> illegal(job, event);
            case LeaseEvent.Pause _ -> illegal(job, event);
            case LeaseEvent.Resume _ -> illegal(job, event);
            case LeaseEvent.Succeed _ -> illegal(job, event);
            case LeaseEvent.Fail _ -> illegal(job, event);
            case LeaseEvent.Block _ -> illegal(job, event);
            case LeaseEvent.Escalate _ -> illegal(job, event);
            case LeaseEvent.Die _ -> illegal(job, event);
        };
    }

    private static Result<LeaseJob> fromLeased(
            LEASED job, LeaseEvent event) {
        return switch (event) {
            case LeaseEvent.Claim _ -> illegal(job, event);
            case LeaseEvent.Heartbeat h -> Result.ok(new LEASED(
                    job.jobId(), job.siteId(),
                    job.fencingToken(), job.leaseOwner(),
                    h.expiresAt(), job.attempts()));
            case LeaseEvent.Pause _ -> Result.ok(new PAUSING(
                    job.jobId(), job.siteId(),
                    job.fencingToken(), job.leaseOwner(),
                    job.expiresAt(), job.attempts()));
            case LeaseEvent.Resume _ -> illegal(job, event);
            case LeaseEvent.Succeed _ -> Result.ok(new SUCCEEDED(
                    job.jobId(), job.siteId(), job.attempts()));
            case LeaseEvent.Fail f -> failActive(job.jobId(),
                    job.siteId(), job.attempts(), f);
            case LeaseEvent.Block b -> Result.ok(new BLOCKED(
                    job.jobId(), job.siteId(),
                    b.escalationDeadline(), job.attempts()));
            case LeaseEvent.Escalate _ -> illegal(job, event);
            case LeaseEvent.Die _ -> Result.ok(new DEAD(
                    job.jobId(), job.siteId(), job.attempts()));
        };
    }

    private static Result<LeaseJob> fromPausing(
            PAUSING job, LeaseEvent event) {
        return switch (event) {
            case LeaseEvent.Claim _ -> illegal(job, event);
            case LeaseEvent.Heartbeat h -> Result.ok(new PAUSING(
                    job.jobId(), job.siteId(),
                    job.fencingToken(), job.leaseOwner(),
                    h.expiresAt(), job.attempts()));
            case LeaseEvent.Pause _ -> Result.ok(new PAUSED(
                    job.jobId(), job.siteId(), job.attempts()));
            case LeaseEvent.Resume _ -> illegal(job, event);
            case LeaseEvent.Succeed _ -> Result.ok(new SUCCEEDED(
                    job.jobId(), job.siteId(), job.attempts()));
            case LeaseEvent.Fail f -> failActive(job.jobId(),
                    job.siteId(), job.attempts(), f);
            case LeaseEvent.Block _ -> illegal(job, event);
            case LeaseEvent.Escalate _ -> illegal(job, event);
            case LeaseEvent.Die _ -> Result.ok(new DEAD(
                    job.jobId(), job.siteId(), job.attempts()));
        };
    }

    private static Result<LeaseJob> fromPaused(
            PAUSED job, LeaseEvent event) {
        return switch (event) {
            case LeaseEvent.Resume _ -> Result.ok(new QUEUED(
                    job.jobId(), job.siteId(), job.attempts()));
            case LeaseEvent.Claim _ -> illegal(job, event);
            case LeaseEvent.Heartbeat _ -> illegal(job, event);
            case LeaseEvent.Pause _ -> illegal(job, event);
            case LeaseEvent.Succeed _ -> illegal(job, event);
            case LeaseEvent.Fail _ -> illegal(job, event);
            case LeaseEvent.Block _ -> illegal(job, event);
            case LeaseEvent.Escalate _ -> illegal(job, event);
            case LeaseEvent.Die _ -> illegal(job, event);
        };
    }

    private static Result<LeaseJob> fromBlocked(
            BLOCKED job, LeaseEvent event) {
        return switch (event) {
            case LeaseEvent.Resume _ -> Result.ok(new QUEUED(
                    job.jobId(), job.siteId(), job.attempts()));
            case LeaseEvent.Escalate e ->
                    escalateBlocked(job, e);
            case LeaseEvent.Claim _ -> illegal(job, event);
            case LeaseEvent.Heartbeat _ -> illegal(job, event);
            case LeaseEvent.Pause _ -> illegal(job, event);
            case LeaseEvent.Succeed _ -> illegal(job, event);
            case LeaseEvent.Fail _ -> illegal(job, event);
            case LeaseEvent.Block _ -> illegal(job, event);
            case LeaseEvent.Die _ -> illegal(job, event);
        };
    }

    private static Result<LeaseJob> escalateBlocked(
            BLOCKED job, LeaseEvent.Escalate event) {
        if (event.now().isBefore(job.escalationDeadline())) {
            return Result.ok(job);
        }
        return Result.ok(new FAILED(job.jobId(), job.siteId(),
                ESCALATION_CODE, job.attempts()));
    }

    private static Result<LeaseJob> failActive(String jobId,
            SiteId siteId, int attempts, LeaseEvent.Fail fail) {
        if (!fail.retryable()) {
            return Result.ok(new FAILED(jobId, siteId,
                    fail.errorCode(), attempts));
        }
        if (fail.budgetLeft()) {
            return Result.ok(
                    new QUEUED(jobId, siteId, attempts + 1));
        }
        return Result.ok(new DEAD(jobId, siteId, attempts + 1));
    }

    private static Result<LeaseJob> illegal(
            LeaseJob job, LeaseEvent event) {
        return Result.err(new DomainError.Conflict(
                ErrorCode.of("jobs.lease.illegal"),
                "Illegal " + event.getClass().getSimpleName()
                        + " for "
                        + job.getClass().getSimpleName()));
    }

    private static void checkJob(
            String jobId, SiteId siteId, int attempts) {
        checkId(jobId);
        Objects.requireNonNull(siteId, "siteId");
        checkAttempts(attempts);
    }

    private static void checkId(String jobId) {
        Objects.requireNonNull(jobId, "jobId");
        if (jobId.isBlank()) {
            throw new IllegalArgumentException(
                    "jobId must be non-blank");
        }
    }

    private static void checkAttempts(int attempts) {
        if (attempts < 0) {
            throw new IllegalArgumentException(
                    "attempts must be >= 0");
        }
    }

    private static void checkToken(long fencingToken) {
        if (fencingToken < 0) {
            throw new IllegalArgumentException(
                    "fencingToken must be >= 0");
        }
    }

    private static void checkOwner(String leaseOwner) {
        Objects.requireNonNull(leaseOwner, "leaseOwner");
        if (leaseOwner.isBlank()) {
            throw new IllegalArgumentException(
                    "leaseOwner must be non-blank");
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
