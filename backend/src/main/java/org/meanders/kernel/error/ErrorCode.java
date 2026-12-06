// REQ: REQ-25-006
// REQ: REQ-28-001
package org.meanders.kernel.error;

import java.util.Objects;

/** Stable ASCII event code for DomainError (Parts 28, 30). */
public record ErrorCode(String value) {

    public static final int MIN_LENGTH = 2;
    public static final int MAX_LENGTH = 64;

    public ErrorCode {
        Objects.requireNonNull(value, "value");
        int len = value.length();
        if (len < MIN_LENGTH || len > MAX_LENGTH) {
            throw new IllegalArgumentException("eventCode length 2..64");
        }
        if (!isLetter(value.charAt(0)) || !isAlnum(value.charAt(len - 1))) {
            throw new IllegalArgumentException("eventCode boundary invalid");
        }
        for (int i = 1; i < len - 1; i++) {
            if (!isAllowedChar(value.charAt(i))) {
                throw new IllegalArgumentException("eventCode char invalid");
            }
        }
    }

    public static ErrorCode of(String value) { return new ErrorCode(value); }

    private static boolean isLetter(char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
    }

    private static boolean isAlnum(char c) {
        return isLetter(c) || (c >= '0' && c <= '9');
    }

    private static boolean isAllowedChar(char c) {
        return isAlnum(c) || c == '_' || c == '.' || c == '-';
    }
}
