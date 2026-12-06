// REQ: REQ-13-069
// REQ: REQ-28-001
package org.meanders.security.api;

import java.util.*;
import org.meanders.kernel.error.*;

/** Immutable multi-KEK ring supporting AES-256 envelope rotation (Gap 184). */
public final class KeyRing {

    public static final int KEY_BYTES = 32;
    private static final ErrorCode INVALID_KEY =
            ErrorCode.of("security.keyring.invalid");
    private final String activeKeyId;
    private final Map<String, RedactedSecret> keys;

    private KeyRing(String activeKeyId, Map<String, RedactedSecret> keys) {
        this.activeKeyId = activeKeyId;
        this.keys = Map.copyOf(keys);
    }

    public static Result<KeyRing> create(
            String activeKeyId, Map<String, RedactedSecret> keys) {
        Objects.requireNonNull(activeKeyId, "activeKeyId");
        Map<String, RedactedSecret> copy =
                Map.copyOf(Objects.requireNonNull(keys, "keys"));
        if (!copy.containsKey(activeKeyId)) {
            return err("Active KEK id missing");
        }
        for (var e : copy.entrySet()) {
            if (!SecretStore.isValidName(e.getKey())
                    || e.getValue().byteLength() != KEY_BYTES) {
                return err("KEK id or 32-byte key length invalid");
            }
        }
        return Result.ok(new KeyRing(activeKeyId, copy));
    }
    public Result<KeyRing> rotateTo(String newKeyId, RedactedSecret newKey) {
        Objects.requireNonNull(newKeyId, "newKeyId");
        Objects.requireNonNull(newKey, "newKey");
        if (!SecretStore.isValidName(newKeyId) || keys.containsKey(newKeyId)
                || newKey.byteLength() != KEY_BYTES) {
            return err("Rotated KEK id duplicate or length invalid");
        }
        Map<String, RedactedSecret> next = new HashMap<>(keys);
        next.put(newKeyId, newKey);
        return Result.ok(new KeyRing(newKeyId, next));
    }
    public Result<KeyRing> retire(String keyId) {
        Objects.requireNonNull(keyId, "keyId");
        if (activeKeyId.equals(keyId) || !keys.containsKey(keyId)) {
            return err("Cannot retire active or unknown KEK");
        }
        Map<String, RedactedSecret> next = new HashMap<>(keys);
        next.remove(keyId);
        return Result.ok(new KeyRing(activeKeyId, next));
    }

    public String activeKeyId() { return activeKeyId; }
    public Optional<RedactedSecret> find(String keyId) {
        return Optional.ofNullable(
                keys.get(Objects.requireNonNull(keyId, "keyId")));
    }
    public Set<String> keyIds() { return keys.keySet(); }
    @Override public String toString() {
        return "KeyRing[active=" + activeKeyId + ",count=" + keys.size() + "]";
    }
    private static Result<KeyRing> err(String msg) {
        return Result.err(new DomainError.Validation(INVALID_KEY, msg));
    }
}
