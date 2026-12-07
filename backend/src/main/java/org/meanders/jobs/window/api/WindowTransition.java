// REQ: REQ-26-009
// REQ: REQ-26-011
package org.meanders.jobs.window.api;

import java.time.Instant;
import java.util.Objects;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.Result;

/** Sealed 7-state window transition lifecycle (Part 26).
 * A fresh episode links to its parent via parentJobId in
 * B2 Temporal workflows; here a retry stays in-episode. */
public sealed interface WindowTransition
        permits WindowTransition.IDLE,
        WindowTransition.DRAINING, WindowTransition.ENTERING,
        WindowTransition.ACTIVE,
        WindowTransition.SWITCHING_HEAVY,
        WindowTransition.LEAVING, WindowTransition.FAILED {

    record IDLE(WindowTarget target, Instant enteredAt,
            String reason) implements WindowTransition {
        public IDLE {
            checkState(target, enteredAt, reason);
        }
    }

    record DRAINING(WindowTarget target, Instant enteredAt,
            String reason) implements WindowTransition {
        public DRAINING {
            checkState(target, enteredAt, reason);
        }
    }

    record ENTERING(WindowTarget target, Instant enteredAt,
            String reason) implements WindowTransition {
        public ENTERING {
            checkState(target, enteredAt, reason);
        }
    }

    record ACTIVE(WindowTarget target, Instant enteredAt,
            String reason) implements WindowTransition {
        public ACTIVE {
            checkState(target, enteredAt, reason);
        }
    }

    record SWITCHING_HEAVY(WindowTarget target,
            Instant enteredAt, String reason)
            implements WindowTransition {
        public SWITCHING_HEAVY {
            checkState(target, enteredAt, reason);
        }
    }

    record LEAVING(WindowTarget target, Instant enteredAt,
            String reason) implements WindowTransition {
        public LEAVING {
            checkState(target, enteredAt, reason);
        }
    }

    record FAILED(WindowTarget target, Instant enteredAt,
            String reason, String errorCode)
            implements WindowTransition {
        public FAILED {
            checkState(target, enteredAt, reason);
            checkCode(errorCode);
        }
    }

    /**
     * False only in DRAINING, where the poller grants no
     * new leases until entering or recovery (Part 26).
     */
    default boolean acceptsNewLeases() {
        return !(this instanceof DRAINING);
    }

    /**
     * Applies one event; illegal pairs return a typed
     * Conflict error and change nothing (Part 26). Only
     * the mid-transition states fail; ACTIVE is steady
     * and recovers through the ladder, while FAILED
     * heals via FAILED to LEAVING to IDLE.
     */
    static Result<WindowTransition> transition(
            WindowTransition state, WindowEvent event) {
        Objects.requireNonNull(state, "state");
        Objects.requireNonNull(event, "event");
        return switch (state) {
            case IDLE s -> fromIdle(s, event);
            case DRAINING s -> fromDraining(s, event);
            case ENTERING s -> fromEntering(s, event);
            case ACTIVE s -> fromActive(s, event);
            case SWITCHING_HEAVY s -> fromSwitching(s,
                    event);
            case LEAVING s -> fromLeaving(s, event);
            case FAILED s -> fromFailed(s, event);
        };
    }

    private static Result<WindowTransition> fromIdle(
            IDLE state, WindowEvent event) {
        return switch (event) {
            case WindowEvent.BeginDrain b -> Result.ok(
                    new DRAINING(b.target(), b.at(),
                            b.reason()));
            case WindowEvent.EnterWindow _ -> illegal(
                    state, event);
            case WindowEvent.Activate _ -> illegal(state,
                    event);
            case WindowEvent.SwitchHeavy _ -> illegal(
                    state, event);
            case WindowEvent.LeaveWindow _ -> illegal(
                    state, event);
            case WindowEvent.Fail _ -> illegal(state,
                    event);
            case WindowEvent.Recover _ -> illegal(state,
                    event);
        };
    }

    private static Result<WindowTransition> fromDraining(
            DRAINING state, WindowEvent event) {
        return switch (event) {
            case WindowEvent.EnterWindow e -> Result.ok(
                    new ENTERING(state.target(), e.at(),
                            e.reason()));
            case WindowEvent.Fail f -> fail(state.target(),
                    f);
            case WindowEvent.BeginDrain _ -> illegal(
                    state, event);
            case WindowEvent.Activate _ -> illegal(state,
                    event);
            case WindowEvent.SwitchHeavy _ -> illegal(
                    state, event);
            case WindowEvent.LeaveWindow _ -> illegal(
                    state, event);
            case WindowEvent.Recover _ -> illegal(state,
                    event);
        };
    }

    private static Result<WindowTransition> fromEntering(
            ENTERING state, WindowEvent event) {
        return switch (event) {
            case WindowEvent.Activate a -> Result.ok(
                    new ACTIVE(state.target(), a.at(),
                            a.reason()));
            case WindowEvent.Fail f -> fail(state.target(),
                    f);
            case WindowEvent.BeginDrain _ -> illegal(
                    state, event);
            case WindowEvent.EnterWindow _ -> illegal(
                    state, event);
            case WindowEvent.SwitchHeavy _ -> illegal(
                    state, event);
            case WindowEvent.LeaveWindow _ -> illegal(
                    state, event);
            case WindowEvent.Recover _ -> illegal(state,
                    event);
        };
    }

    private static Result<WindowTransition> fromActive(
            ACTIVE state, WindowEvent event) {
        return switch (event) {
            case WindowEvent.SwitchHeavy s -> switchHeavy(
                    state, s);
            case WindowEvent.LeaveWindow l -> Result.ok(
                    new LEAVING(state.target(), l.at(),
                            l.reason()));
            case WindowEvent.BeginDrain _ -> illegal(
                    state, event);
            case WindowEvent.EnterWindow _ -> illegal(
                    state, event);
            case WindowEvent.Activate _ -> illegal(state,
                    event);
            case WindowEvent.Fail _ -> illegal(state,
                    event);
            case WindowEvent.Recover _ -> illegal(state,
                    event);
        };
    }

    private static Result<WindowTransition> fromSwitching(
            SWITCHING_HEAVY state, WindowEvent event) {
        return switch (event) {
            case WindowEvent.Activate a -> Result.ok(
                    new ACTIVE(state.target(), a.at(),
                            a.reason()));
            case WindowEvent.Fail f -> fail(state.target(),
                    f);
            case WindowEvent.BeginDrain _ -> illegal(
                    state, event);
            case WindowEvent.EnterWindow _ -> illegal(
                    state, event);
            case WindowEvent.SwitchHeavy _ -> illegal(
                    state, event);
            case WindowEvent.LeaveWindow _ -> illegal(
                    state, event);
            case WindowEvent.Recover _ -> illegal(state,
                    event);
        };
    }

    private static Result<WindowTransition> fromLeaving(
            LEAVING state, WindowEvent event) {
        return switch (event) {
            case WindowEvent.Recover r -> Result.ok(
                    new IDLE(state.target(), r.at(),
                            r.reason()));
            case WindowEvent.Fail f -> fail(state.target(),
                    f);
            case WindowEvent.BeginDrain _ -> illegal(
                    state, event);
            case WindowEvent.EnterWindow _ -> illegal(
                    state, event);
            case WindowEvent.Activate _ -> illegal(state,
                    event);
            case WindowEvent.SwitchHeavy _ -> illegal(
                    state, event);
            case WindowEvent.LeaveWindow _ -> illegal(
                    state, event);
        };
    }

    private static Result<WindowTransition> fromFailed(
            FAILED state, WindowEvent event) {
        return switch (event) {
            case WindowEvent.Recover r -> Result.ok(
                    new LEAVING(state.target(), r.at(),
                            r.reason()));
            case WindowEvent.BeginDrain _ -> illegal(
                    state, event);
            case WindowEvent.EnterWindow _ -> illegal(
                    state, event);
            case WindowEvent.Activate _ -> illegal(state,
                    event);
            case WindowEvent.SwitchHeavy _ -> illegal(
                    state, event);
            case WindowEvent.LeaveWindow _ -> illegal(
                    state, event);
            case WindowEvent.Fail _ -> illegal(state,
                    event);
        };
    }

    private static Result<WindowTransition> switchHeavy(
            ACTIVE state, WindowEvent.SwitchHeavy swap) {
        if (!swap.target().heavy()
                || swap.target() == state.target()) {
            return illegal(state, swap);
        }
        return Result.ok(new SWITCHING_HEAVY(swap.target(),
                swap.at(), swap.reason()));
    }

    private static Result<WindowTransition> fail(
            WindowTarget target, WindowEvent.Fail fail) {
        return Result.ok(new FAILED(target, fail.at(),
                fail.reason(), fail.errorCode()));
    }

    private static Result<WindowTransition> illegal(
            WindowTransition state, WindowEvent event) {
        return Result.err(new DomainError.Conflict(
                ErrorCode.of("jobs.window.illegal"),
                "Illegal " + event.getClass().getSimpleName()
                        + " for "
                        + state.getClass().getSimpleName()));
    }

    private static void checkState(WindowTarget target,
            Instant enteredAt, String reason) {
        Objects.requireNonNull(target, "target");
        Objects.requireNonNull(enteredAt, "enteredAt");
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
