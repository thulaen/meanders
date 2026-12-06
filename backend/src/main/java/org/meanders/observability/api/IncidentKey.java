// REQ: REQ-28-009
package org.meanders.observability.api;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Objects;
import java.util.regex.Pattern;
import org.meanders.kernel.core.DerivationKey;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.FailureClass;

/** Deterministic SHA-256 incident grouping key (Parts 28, 30). */
public record IncidentKey(
        String digest, String module, ErrorCode errorCode,
        FailureClass failureClass, String normalizedFingerprint) {

    public static final int MAX_MODULE_LEN = 32;
    public static final int MAX_FINGERPRINT_LEN = 128;
    private static final int SHORT_LEN = 16;
    private static final Pattern MODULE_RE = Pattern.compile(
            "[a-z0-9_-]{1," + MAX_MODULE_LEN + "}");
    private static final Pattern UUID_RE = Pattern.compile(
            "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}"
                    + "-[0-9a-f]{4}-[0-9a-f]{12}");
    private static final Pattern ISO_TS_RE = Pattern.compile(
            "\\d{4}-\\d{2}-\\d{2}[t ]\\d{2}:\\d{2}:\\d{2}(?:\\.\\d+)?"
                    + "(?:z|[+-]\\d{2}:?\\d{2})?");
    private static final Pattern HEX_RE = Pattern.compile(
            "\\b[0-9a-f]{16,}\\b");
    private static final Pattern NUM_RE = Pattern.compile("\\b\\d+\\b");
    private static final Pattern WS_RE = Pattern.compile("\\s+");

    public IncidentKey {
        Objects.requireNonNull(digest, "digest");
        validateModule(Objects.requireNonNull(module, "module"));
        Objects.requireNonNull(errorCode, "errorCode");
        Objects.requireNonNull(failureClass, "failureClass");
        Objects.requireNonNull(normalizedFingerprint, "normalizedFingerprint");
        if (!normalizeFingerprint(normalizedFingerprint)
                .equals(normalizedFingerprint)) {
            throw new IllegalArgumentException("fingerprint not normalized");
        }
        String exp = computeDigest(
                module, errorCode, failureClass, normalizedFingerprint);
        if (!MessageDigest.isEqual(exp.getBytes(StandardCharsets.UTF_8),
                digest.getBytes(StandardCharsets.UTF_8))) {
            throw new IllegalArgumentException("digest mismatch");
        }
    }

    public static IncidentKey of(
            String module, ErrorCode errorCode,
            FailureClass failureClass, String rawFingerprint) {
        String mod = validateModule(Objects.requireNonNull(module, "module"));
        Objects.requireNonNull(errorCode, "errorCode");
        Objects.requireNonNull(failureClass, "failureClass");
        String fp = normalizeFingerprint(
                Objects.requireNonNull(rawFingerprint, "rawFingerprint"));
        return new IncidentKey(computeDigest(mod, errorCode, failureClass, fp),
                mod, errorCode, failureClass, fp);
    }

    public static IncidentKey from(
            String module, DomainError error, String faultLocation) {
        Objects.requireNonNull(error, "error");
        return of(module, error.eventCode(),
                error.failureClass(), faultLocation);
    }

    public String shortId() { return digest.substring(0, SHORT_LEN); }

    public static String normalizeFingerprint(String raw) {
        String cur = normalizePass(
                asciiLower(Objects.requireNonNull(raw, "raw")));
        String next = normalizePass(cur);
        while (!next.equals(cur)) {
            cur = next;
            next = normalizePass(cur);
        }
        if (cur.isEmpty()) { throw new IllegalArgumentException("blank fp"); }
        return cur;
    }

    private static String asciiLower(String s) {
        return s.chars().map(c -> c >= 'A' && c <= 'Z' ? c + 32 : c)
                .collect(StringBuilder::new, StringBuilder::appendCodePoint,
                        StringBuilder::append).toString();
    }

    private static String normalizePass(String raw) {
        String s = ISO_TS_RE.matcher(raw).replaceAll("<ts>");
        s = UUID_RE.matcher(s).replaceAll("<id>");
        s = HEX_RE.matcher(s).replaceAll("<hex>");
        s = NUM_RE.matcher(s).replaceAll("<n>");
        s = WS_RE.matcher(s).replaceAll(" ").trim();
        return s.length() > MAX_FINGERPRINT_LEN
                ? s.substring(0, MAX_FINGERPRINT_LEN).trim() : s;
    }

    private static String validateModule(String mod) {
        if (!MODULE_RE.matcher(mod).matches()) {
            throw new IllegalArgumentException("invalid module name");
        }
        return mod;
    }

    private static String computeDigest(
            String mod, ErrorCode code, FailureClass fc, String fp) {
        return DerivationKey.of(
                "incident-v1", mod, code.value(), fc.wireName(), fp).digest();
    }
}
