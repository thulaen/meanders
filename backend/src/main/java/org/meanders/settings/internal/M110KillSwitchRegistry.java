// REQ: REQ-32-006
package org.meanders.settings.internal;

import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.ChangePrincipal;
import org.meanders.settings.api.ChangePrincipal.Role;
import org.springframework.stereotype.Component;

/** Owner-governed M1.10 emergency kill switch registry (ADR-0028, Part 32). */
@Component
public final class M110KillSwitchRegistry {

    private final ConcurrentHashMap<String, Boolean> killed =
            new ConcurrentHashMap<>();
    private final Set<String> verifiedSwitches =
            ConcurrentHashMap.newKeySet();

    public boolean isKilled(String flagKey) {
        Objects.requireNonNull(flagKey, "flagKey");
        return killed.getOrDefault(flagKey, Boolean.FALSE);
    }

    public Result<Boolean> setKillSwitch(
            String flagKey, boolean active, ChangePrincipal principal) {
        Objects.requireNonNull(flagKey, "flagKey");
        Objects.requireNonNull(principal, "principal");
        if (principal.role() != Role.OWNER
                && principal.role() != Role.OWNER_WITH_ADR) {
            return Result.err(new DomainError.PolicyDenied(
                    ErrorCode.of("FLAGS.KILL_SWITCH_DENIED"),
                    "Only owner may toggle M1.10 kill switches",
                    ErrorMetadata.of(Map.of("flag",
                            SettingErrors.sanitize(flagKey, "flag")))));
        }
        if (active) {
            killed.put(flagKey, Boolean.TRUE);
        } else {
            killed.remove(flagKey);
        }
        return Result.ok(active);
    }

    public void markVerified(String flagKey) {
        if (Objects.requireNonNull(flagKey, "flagKey").isBlank()) {
            throw new IllegalArgumentException("blank flagKey");
        }
        verifiedSwitches.add(flagKey);
    }

    public Set<String> verifiedSwitches() {
        return Set.copyOf(verifiedSwitches);
    }
}
