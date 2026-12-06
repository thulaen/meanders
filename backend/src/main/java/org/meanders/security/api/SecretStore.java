// REQ: REQ-13-006
// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.api;

import java.util.*;
import org.meanders.kernel.error.*;

/** Immutable runtime secret store and ADR-0019 privacy blocklist provider. */
public final class SecretStore {

    public static final int MAX_NAME_LENGTH = 64;
    private static final ErrorCode MISSING =
            ErrorCode.of("security.secret.missing");
    private final Map<String, RedactedSecret> secrets;
    private final Set<String> privacyBlocklist;

    private SecretStore(
            Map<String, RedactedSecret> secrets,
            Set<String> privacyBlocklist) {
        this.secrets = Map.copyOf(secrets);
        this.privacyBlocklist = Set.copyOf(privacyBlocklist);
    }

    public static SecretStore of(
            Map<String, RedactedSecret> secrets, Set<String> privacyBlocklist) {
        Map<String, RedactedSecret> sec =
                Map.copyOf(Objects.requireNonNull(secrets, "secrets"));
        Set<String> bl = Set.copyOf(
                Objects.requireNonNull(privacyBlocklist, "privacyBlocklist"));
        for (String name : sec.keySet()) {
            if (!isValidName(name)) {
                throw new IllegalArgumentException("Invalid secret name");
            }
        }
        for (String term : bl) {
            if (term.isBlank()) {
                throw new IllegalArgumentException("Blank blocklist entry");
            }
        }
        return new SecretStore(sec, bl);
    }

    public static boolean isValidName(String value) {
        int len = value.length();
        if (len == 0 || len > MAX_NAME_LENGTH
                || ".".equals(value) || value.contains("..")) {
            return false;
        }
        for (int i = 0; i < len; i++) {
            if (!isNameChar(value.charAt(i))) { return false; }
        }
        return true;
    }

    private static boolean isNameChar(char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
                || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-';
    }

    public Result<RedactedSecret> require(String name) {
        RedactedSecret s = secrets.get(Objects.requireNonNull(name, "name"));
        return s != null ? Result.ok(s)
                : Result.err(new DomainError.AuthFailed(
                        MISSING, "Required runtime secret is unavailable"));
    }

    public Set<String> names() { return secrets.keySet(); }
    public Set<String> privacyBlocklist() { return privacyBlocklist; }

    @Override public String toString() {
        return "SecretStore[secrets=" + secrets.size()
                + ",blocklist=" + privacyBlocklist.size() + "]";
    }
}
