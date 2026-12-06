// REQ: REQ-13-006
// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.api;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.Objects;

/** Immutable secret byte wrapper that never leaks content in toString(). */
public final class RedactedSecret {

    public static final String REDACTED = "[REDACTED]";
    private final byte[] bytes;

    private RedactedSecret(byte[] bytes) { this.bytes = bytes; }

    public static RedactedSecret ofBytes(byte[] raw) {
        Objects.requireNonNull(raw, "raw");
        if (raw.length == 0) {
            throw new IllegalArgumentException("Secret must not be empty");
        }
        return new RedactedSecret(raw.clone());
    }

    public static RedactedSecret ofUtf8(String text) {
        Objects.requireNonNull(text, "text");
        if (text.isBlank()) {
            throw new IllegalArgumentException("Secret must not be blank");
        }
        return new RedactedSecret(text.getBytes(StandardCharsets.UTF_8));
    }

    public static void clear(byte[] buffer) {
        Arrays.fill(Objects.requireNonNull(buffer, "buffer"), (byte) 0);
    }

    public byte[] copyBytes() { return bytes.clone(); }
    public String asUtf8() { return new String(bytes, StandardCharsets.UTF_8); }
    public int byteLength() { return bytes.length; }

    public boolean matches(RedactedSecret other) {
        return MessageDigest.isEqual(
                bytes, Objects.requireNonNull(other, "other").bytes);
    }

    @Override public boolean equals(Object other) {
        return other instanceof RedactedSecret that
                && MessageDigest.isEqual(bytes, that.bytes);
    }
    @Override public int hashCode() { return Arrays.hashCode(bytes); }
    @Override public String toString() { return REDACTED; }
}
