// REQ: REQ-27-004
package org.meanders.settings.api;

import java.util.Objects;
import java.util.regex.Pattern;
import org.jspecify.annotations.Nullable;
import org.meanders.observability.api.AuditEvent.ActorType;
import org.meanders.settings.api.SettingPolicy.ChangeAuthority;

/** Authenticated caller authority for configuration mutations (Part 27). */
public record ChangePrincipal(
        Role role,
        String actorId,
        String authMethod,
        @Nullable String adrRef,
        @Nullable String clientId) {

    /** Caller privilege level mapped onto Part 27 ChangeAuthority. */
    public enum Role {
        OWNER_WITH_ADR,
        OWNER,
        OPERATOR,
        SYSTEM
    }

    private static final Pattern ADR_PATTERN =
            Pattern.compile("^ADR-[0-9]{4}$");

    public ChangePrincipal {
        Objects.requireNonNull(role, "role");
        if (Objects.requireNonNull(actorId, "actorId").isBlank()) {
            throw new IllegalArgumentException("actorId must not be blank");
        }
        if (Objects.requireNonNull(authMethod, "authMethod").isBlank()) {
            throw new IllegalArgumentException("authMethod must not be blank");
        }
        if (role == Role.OWNER_WITH_ADR
                && (adrRef == null || !ADR_PATTERN.matcher(adrRef).matches())) {
            throw new IllegalArgumentException(
                    "OWNER_WITH_ADR requires valid ADR-NNNN ref");
        }
        if (adrRef != null && !ADR_PATTERN.matcher(adrRef).matches()) {
            throw new IllegalArgumentException("invalid ADR ref: " + adrRef);
        }
    }

    public boolean permits(ChangeAuthority authority) {
        Objects.requireNonNull(authority, "authority");
        return switch (authority) {
            case OWNER_ADR -> role == Role.OWNER_WITH_ADR;
            case OWNER -> role == Role.OWNER_WITH_ADR
                    || role == Role.OWNER
                    || role == Role.SYSTEM;
            case OPERATOR -> true;
        };
    }

    public ActorType auditActorType() {
        return switch (role) {
            case OWNER_WITH_ADR, OWNER -> ActorType.OWNER;
            case OPERATOR -> ActorType.AGENT;
            case SYSTEM -> ActorType.SYSTEM;
        };
    }
}
