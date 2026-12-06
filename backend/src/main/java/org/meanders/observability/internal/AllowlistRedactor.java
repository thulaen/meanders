// REQ: REQ-12-046
// REQ: REQ-28-009
package org.meanders.observability.internal;

import java.util.*;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.meanders.observability.api.Redactor;
import org.meanders.security.api.SecretStore;

/** Allowlist-first redactor scrubbing secrets, OAuth params, PII & ADR-0019. */
public final class AllowlistRedactor implements Redactor {
    public static final int MAX_INPUT_LENGTH = 16_384;
    private static final int MIN_OUTPUT_LENGTH = 64;
    private static final String Q_RED = Matcher.quoteReplacement(REDACTED);
    private static final Pattern PEM_RE = Pattern.compile(
            "-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\\s\\S]*?"
                    + "(?:-----END [A-Z0-9 ]*PRIVATE KEY-----|$)");
    private static final Pattern COOKIE_HDR_RE = Pattern.compile(
            "(?i)\\b(set-cookie|cookie)(['\"]?\\s*:\\s*)"
                    + "(?:\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*'"
                    + "|[^\"'\\r\\n]+)");
    private static final Pattern AUTH_HDR_RE = Pattern.compile(
            "(?i)\\b(authorization)(['\"]?\\s*:\\s*)"
                    + "(?:\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*'"
                    + "|[A-Za-z0-9_-]+\\s+[^\\s,;]+|[^\\s,;]+)");
    private static final Pattern BEARER_RE = Pattern.compile(
            "(?i)\\b(bearer|basic|digest)\\s+[A-Za-z0-9._~+/=-]+");
    private static final Pattern PARAM_RE = Pattern.compile(
            "(?i)(?<![A-Za-z0-9_])(code|state|access_token|refresh_token"
                    + "|id_token|client_secret|api_key|apikey|x-api-key|token"
                    + "|password|passwd|secret|signature|sig|auth|key|session"
                    + "|jwt|username|user|author|title|subject|xf_session"
                    + "|xf_user|xf_csrf|response)"
                    + "(['\"]?\\s*[:=]\\s*)(?:\"(?:[^\"\\\\]|\\\\.)*\""
                    + "|'(?:[^'\\\\]|\\\\.)*'|\\[REDACTED\\]"
                    + "|[^&\\s,;'\"}\\]]+)");
    private static final Pattern JWT_RE = Pattern.compile(
            "eyJ[A-Za-z0-9_-]{6,}\\.[A-Za-z0-9_-]{6,}\\.[A-Za-z0-9_-]{6,}");
    private static final Pattern PREFIX_KEY_RE = Pattern.compile(
            "(?:sk-|pk_|ghp_|gho_|github_pat_|xox[bp]-|AIza|AKIA"
                    + "|ya29\\.|GOCSPX-|age-secret-key-|AGE-SECRET-KEY-)"
                    + "[A-Za-z0-9_.-]{6,}");
    private static final Pattern EMAIL_RE = Pattern.compile(
            "(?<![A-Za-z0-9._%+-])[A-Za-z0-9._%+-]+"
                    + "@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}");
    private static final Pattern SAFE_KEY_RE = Pattern.compile(
            "[A-Za-z0-9_.-]+");

    private final BlocklistMatcher blocklist;
    private final int maxOutputLength;

    public AllowlistRedactor(SecretStore secretStore) {
        this(secretStore, DEFAULT_MAX_OUTPUT_LENGTH);
    }

    public AllowlistRedactor(SecretStore secretStore, int maxOutputLength) {
        if (maxOutputLength < MIN_OUTPUT_LENGTH
                || maxOutputLength > MAX_INPUT_LENGTH) {
            throw new IllegalArgumentException("maxOutputLength out of range");
        }
        this.blocklist = BlocklistMatcher.from(secretStore);
        this.maxOutputLength = maxOutputLength;
    }

    @Override
    public String redactText(String input) {
        Objects.requireNonNull(input, "input");
        String s = sanitizeControls(input.length() > MAX_INPUT_LENGTH
                ? input.substring(0, MAX_INPUT_LENGTH) : input);
        s = blocklist.scrub(s);
        s = PEM_RE.matcher(s).replaceAll(Q_RED);
        s = COOKIE_HDR_RE.matcher(s).replaceAll("$1$2" + Q_RED);
        s = AUTH_HDR_RE.matcher(s).replaceAll("$1$2" + Q_RED);
        s = BEARER_RE.matcher(s).replaceAll("$1 " + Q_RED);
        s = PARAM_RE.matcher(s).replaceAll("$1$2" + Q_RED);
        s = JWT_RE.matcher(s).replaceAll(Q_RED);
        s = PREFIX_KEY_RE.matcher(s).replaceAll(Q_RED);
        s = EMAIL_RE.matcher(s).replaceAll(Q_RED);
        return s.length() > maxOutputLength
                ? s.substring(0, maxOutputLength - 3) + "..." : s;
    }

    @Override
    public Map<String, String> redactFields(
            Map<String, String> input, Set<String> allowlist) {
        Objects.requireNonNull(input, "input");
        Objects.requireNonNull(allowlist, "allowlist");
        Map<String, String> out = new HashMap<>();
        for (var e : input.entrySet()) {
            String k = e.getKey();
            if (allowlist.contains(k) && SAFE_KEY_RE.matcher(k).matches()) {
                out.put(k, redactText(Objects.requireNonNull(e.getValue())));
            }
        }
        return Map.copyOf(out);
    }

    private static String sanitizeControls(String text) {
        StringBuilder sb = new StringBuilder(text.length());
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            boolean ctrl = c < 0x20 || (c >= 0x7F && c <= 0x9F)
                    || c == '\u2028' || c == '\u2029';
            sb.append(ctrl ? ' ' : c);
        }
        return sb.toString();
    }

    @Override public String toString() {
        return "AllowlistRedactor[maxOutputLength=" + maxOutputLength
                + "," + blocklist + "]";
    }
}
