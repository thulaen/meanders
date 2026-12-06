// REQ: REQ-25-006
// REQ: REQ-28-001
package org.meanders.kernel.error;

import java.util.Map;
import java.util.Objects;
import java.util.Optional;

/** Immutable bounded safe metadata map for DomainError (Part 28). */
public final class ErrorMetadata {

    public static final int MAX_ENTRIES = 16;
    public static final int MAX_KEY_LENGTH = 64;
    public static final int MAX_VALUE_LENGTH = 256;
    private static final ErrorMetadata EMPTY = new ErrorMetadata(Map.of());
    private final Map<String, String> entries;

    private ErrorMetadata(Map<String, String> entries) {
        this.entries = entries;
    }

    public static ErrorMetadata empty() { return EMPTY; }

    public static ErrorMetadata of(String key, String value) {
        return of(Map.of(Objects.requireNonNull(key, "key"),
                Objects.requireNonNull(value, "value")));
    }

    public static ErrorMetadata of(Map<String, String> raw) {
        Map<String, String> copy =
                Map.copyOf(Objects.requireNonNull(raw, "raw"));
        if (copy.isEmpty()) { return EMPTY; }
        if (copy.size() > MAX_ENTRIES) {
            throw new IllegalArgumentException("metadata exceeds max entries");
        }
        for (var e : copy.entrySet()) {
            validateKey(e.getKey());
            validateValue(e.getValue());
        }
        return new ErrorMetadata(copy);
    }

    public Map<String, String> asMap() { return Map.copyOf(entries); }
    public boolean isEmpty() { return entries.isEmpty(); }
    public int size() { return entries.size(); }

    public Optional<String> get(String key) {
        return Optional.ofNullable(
                entries.get(Objects.requireNonNull(key, "key")));
    }

    @Override public boolean equals(Object other) {
        return other instanceof ErrorMetadata that
                && entries.equals(that.entries);
    }
    @Override public int hashCode() { return entries.hashCode(); }
    @Override public String toString() { return entries.toString(); }

    static void check(ErrorCode code, String summary, ErrorMetadata meta) {
        Objects.requireNonNull(code, "eventCode");
        Objects.requireNonNull(summary, "summary");
        Objects.requireNonNull(meta, "metadata");
        if (summary.isBlank()
                || summary.length() > DomainError.MAX_SUMMARY_LENGTH
                || hasControlChar(summary)) {
            throw new IllegalArgumentException("summary invalid");
        }
    }

    static boolean hasControlChar(String text) {
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            if (c < 0x20 || (c >= 0x7F && c <= 0x9F)
                    || c == '\u2028' || c == '\u2029') { return true; }
        }
        return false;
    }

    private static void validateKey(String key) {
        int len = key.length();
        if (len == 0 || len > MAX_KEY_LENGTH) {
            throw new IllegalArgumentException("metadata key length invalid");
        }
        for (int i = 0; i < len; i++) {
            if (!isAllowedKeyChar(key.charAt(i))) {
                throw new IllegalArgumentException("metadata key invalid");
            }
        }
    }

    private static boolean isAllowedKeyChar(char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
                || (c >= '0' && c <= '9') || c == '_' || c == '.' || c == '-';
    }

    private static void validateValue(String value) {
        if (value.length() > MAX_VALUE_LENGTH || hasControlChar(value)) {
            throw new IllegalArgumentException("metadata value invalid");
        }
    }
}
