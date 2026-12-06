// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.api;

import java.util.Arrays;
import java.util.Objects;

/** Immutable domain-separated Ed25519 signature bound to a keyId. */
public final class Ed25519Signature {

    public static final int SIGNATURE_BYTES = 64;
    private final String keyId;
    private final String domain;
    private final byte[] bytes;

    public Ed25519Signature(String keyId, String domain, byte[] bytes) {
        Objects.requireNonNull(keyId, "keyId");
        Objects.requireNonNull(domain, "domain");
        Objects.requireNonNull(bytes, "bytes");
        if (!SecretStore.isValidName(keyId) || !isValidDomain(domain)
                || bytes.length != SIGNATURE_BYTES) {
            throw new IllegalArgumentException("Invalid Ed25519 signature");
        }
        this.keyId = keyId;
        this.domain = domain;
        this.bytes = bytes.clone();
    }

    public static boolean isValidDomain(String value) {
        int len = value.length();
        if (len == 0 || len > SecretStore.MAX_NAME_LENGTH
                || value.contains("..")) {
            return false;
        }
        for (int i = 0; i < len; i++) {
            if (!isDomainChar(value.charAt(i))) { return false; }
        }
        return true;
    }

    private static boolean isDomainChar(char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
                || (c >= '0' && c <= '9')
                || c == '.' || c == '_' || c == '-' || c == ':';
    }

    public String keyId() { return keyId; }
    public String domain() { return domain; }
    public byte[] bytes() { return bytes.clone(); }

    @Override public boolean equals(Object other) {
        return other instanceof Ed25519Signature that
                && keyId.equals(that.keyId) && domain.equals(that.domain)
                && Arrays.equals(bytes, that.bytes);
    }
    @Override public int hashCode() {
        return Objects.hash(keyId, domain, Arrays.hashCode(bytes));
    }
    @Override public String toString() {
        return "Ed25519Signature[keyId=" + keyId + ",domain=" + domain + "]";
    }
}
