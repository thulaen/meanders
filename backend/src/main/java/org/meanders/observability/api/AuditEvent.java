// REQ: REQ-30-006
package org.meanders.observability.api;

import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import org.jspecify.annotations.Nullable;
import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.core.SiteId;

/** Immutable input event for the append-only audit_log (Part 30, Gap 258). */
public record AuditEvent(
        SiteScope site, Actor actor, Session session, Target target,
        CorrelationId correlationId, Map<String, String> details) {

    public enum ActorType { OWNER, AGENT, SYSTEM }
    public enum Outcome { ALLOWED, DENIED, FAILED }
    public enum TaintState { CLEAN, UNTRUSTED_TEXT_READ, CONFIRMED_CLEAN }

    /** Site UUID or host-level SYSTEM sentinel (Part 30, Part 32 §9). */
    public sealed interface SiteScope
            permits SiteScope.Site, SiteScope.HostSystem {
        String SYSTEM_VALUE = "SYSTEM";

        String wireValue();

        static SiteScope of(SiteId siteId) { return new Site(siteId); }

        static SiteScope system() { return HostSystem.INSTANCE; }

        record Site(SiteId siteId) implements SiteScope {
            public Site { Objects.requireNonNull(siteId, "siteId"); }

            @Override public String wireValue() {
                return siteId.value().toString();
            }
        }

        enum HostSystem implements SiteScope {
            INSTANCE;

            @Override public String wireValue() { return SYSTEM_VALUE; }
        }
    }

    /** Authenticated subject and client metadata (Part 30, Gap 258). */
    public record Actor(
            ActorType type, String actorId, String actorRole,
            String authMethod, @Nullable String clientId,
            @Nullable String clientProgram) {
        public Actor {
            Objects.requireNonNull(type, "type");
            requireNonBlank(actorId, "actorId");
            requireNonBlank(actorRole, "actorRole");
            requireNonBlank(authMethod, "authMethod");
        }
    }

    /** MCP/dashboard session and taint columns (Gap 248, Gap 258). */
    public record Session(
            @Nullable UUID serverSessionId, @Nullable String sessionLabel,
            TaintState taintState, @Nullable UUID approvalRequestId) {
        public Session { Objects.requireNonNull(taintState, "taintState"); }

        public boolean tainted() {
            return taintState == TaintState.UNTRUSTED_TEXT_READ;
        }

        public static Session clean() {
            return new Session(null, null, TaintState.CLEAN, null);
        }
    }

    /** Audited action, resource target, outcome, and optional reason. */
    public record Target(
            String action, String targetType, String targetId,
            Outcome outcome, @Nullable String reason) {
        public Target {
            requireNonBlank(action, "action");
            requireNonBlank(targetType, "targetType");
            requireNonBlank(targetId, "targetId");
            Objects.requireNonNull(outcome, "outcome");
        }
    }

    public AuditEvent {
        Objects.requireNonNull(site, "site");
        Objects.requireNonNull(actor, "actor");
        Objects.requireNonNull(session, "session");
        Objects.requireNonNull(target, "target");
        Objects.requireNonNull(correlationId, "correlationId");
        details = Map.copyOf(Objects.requireNonNull(details, "details"));
    }

    private static void requireNonBlank(String v, String name) {
        if (Objects.requireNonNull(v, name).isBlank()) {
            throw new IllegalArgumentException(name + " blank");
        }
    }
}
