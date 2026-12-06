// REQ: REQ-27-002
// REQ: REQ-27-003
package org.meanders.settings.internal;

import java.util.Map;
import java.util.Objects;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;

/** Sanitizes and builds bounded DomainError instances for settings. */
interface SettingErrors {

    static DomainError.Validation validation(
            String code, String summary, Map<String, String> meta) {
        return new DomainError.Validation(
                ErrorCode.of(code), sanitize(summary, "validation failed"),
                sanitizeMeta(meta));
    }

    static String sanitize(String raw, String fallback) {
        Objects.requireNonNull(raw, "raw");
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < raw.length()
                && sb.length() < DomainError.MAX_SUMMARY_LENGTH; i++) {
            char c = raw.charAt(i);
            if (c >= 0x20 && !(c >= 0x7F && c <= 0x9F)
                    && c != '\u2028' && c != '\u2029') {
                sb.append(c);
            }
        }
        String clean = sb.toString().trim();
        return clean.isEmpty() ? fallback : clean;
    }

    private static ErrorMetadata sanitizeMeta(Map<String, String> raw) {
        if (raw.isEmpty()) {
            return ErrorMetadata.empty();
        }
        var clean = new java.util.LinkedHashMap<String, String>();
        for (var e : raw.entrySet()) {
            if (clean.size() >= ErrorMetadata.MAX_ENTRIES) {
                break;
            }
            clean.put(e.getKey(), sanitize(e.getValue(), "<empty>"));
        }
        return ErrorMetadata.of(clean);
    }
}
