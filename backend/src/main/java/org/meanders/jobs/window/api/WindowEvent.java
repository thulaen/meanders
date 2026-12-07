// REQ: REQ-26-009
// REQ: REQ-26-011
package org.meanders.jobs.window.api;

import java.time.Instant;
import java.util.Objects;

/** Closed window-transition event set for transition. */
public sealed interface WindowEvent permits WindowEvent.BeginDrain,
        WindowEvent.EnterWindow, WindowEvent.Activate,
        WindowEvent.SwitchHeavy, WindowEvent.LeaveWindow,
        WindowEvent.Fail, WindowEvent.Recover {

    /** A drain request naming the target window. */
    record BeginDrain(WindowTarget target, Instant at,
            String reason) implements WindowEvent {
        public BeginDrain {
            Objects.requireNonNull(target, "target");
            checkAt(at);
            checkReason(reason);
        }
    }

    /** Steps 1 to 3 of the enter sequence are done. */
    record EnterWindow(Instant at, String reason)
            implements WindowEvent {
        public EnterWindow {
            checkAt(at);
            checkReason(reason);
        }
    }

    /** Steps 4 and 5 are done, or a swap settled. */
    record Activate(Instant at, String reason)
            implements WindowEvent {
        public Activate {
            checkAt(at);
            checkReason(reason);
        }
    }

    /** In-place Heavy-JVM <-> Heavy-Native-AI swap. */
    record SwitchHeavy(WindowTarget target, Instant at,
            String reason) implements WindowEvent {
        public SwitchHeavy {
            Objects.requireNonNull(target, "target");
            checkAt(at);
            checkReason(reason);
        }
    }

    /** A leave request, or the window naturally ends. */
    record LeaveWindow(Instant at, String reason)
            implements WindowEvent {
        public LeaveWindow {
            checkAt(at);
            checkReason(reason);
        }
    }

    /** A step failed past its retry budget. */
    record Fail(String errorCode, Instant at,
            String reason) implements WindowEvent {
        public Fail {
            checkCode(errorCode);
            checkAt(at);
            checkReason(reason);
        }
    }

    /** Reconcile containers, or finish the leave. */
    record Recover(Instant at, String reason)
            implements WindowEvent {
        public Recover {
            checkAt(at);
            checkReason(reason);
        }
    }

    private static void checkAt(Instant at) {
        Objects.requireNonNull(at, "at");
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
