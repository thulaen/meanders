// REQ: REQ-12-046
// REQ: REQ-28-009
package org.meanders.observability.internal;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.meanders.observability.api.Redactor;
import org.meanders.security.api.SecretStore;

/** Scrubs secrets & ADR-0019 blocklist terms across encodings. */
final class BlocklistMatcher {
    private static final int MIN_TERM_LEN = 3;
    private static final int MIN_B64_LEN = 4;
    private static final int MAX_PUNY_LABEL = 63;
    private static final int MAX_PUNY_I = 0x10_FFFF * 64;
    private static final Pattern PCT_SPAN = Pattern.compile(
            "(?<!\\S)\\S*%[0-9A-Fa-f]{2}\\S*");
    private static final Pattern PUNY_SPAN = Pattern.compile(
            "(?i)(?<![A-Za-z0-9.-])[A-Za-z0-9.-]*xn--[A-Za-z0-9.-]+");
    private static final Pattern B64_SPAN = Pattern.compile(
            "[A-Za-z0-9+/=_-]{4,}");
    private static final String Q_RED =
            Matcher.quoteReplacement(Redactor.REDACTED);

    private final List<String> terms;
    private final List<Pattern> literalPatterns;

    private BlocklistMatcher(List<String> terms) {
        this.terms = terms;
        this.literalPatterns = terms.stream()
                .map(t -> Pattern.compile(Pattern.quote(t),
                        Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE))
                .toList();
    }

    static BlocklistMatcher from(SecretStore store) {
        Objects.requireNonNull(store, "store");
        LinkedHashSet<String> set = new LinkedHashSet<>();
        for (String t : store.privacyBlocklist()) { addTerm(set, t); }
        for (String n : store.names()) {
            addTerm(set, store.require(n).orElseThrow().asUtf8());
        }
        List<String> sorted = new ArrayList<>(set);
        sorted.sort(Comparator.comparingInt(String::length).reversed());
        return new BlocklistMatcher(List.copyOf(sorted));
    }

    private static void addTerm(Set<String> set, String raw) {
        String norm = raw.trim().toLowerCase(Locale.ROOT);
        if (norm.length() >= MIN_TERM_LEN) { set.add(norm); }
    }

    String scrub(String text) {
        if (terms.isEmpty()) { return text; }
        String s = PCT_SPAN.matcher(text).replaceAll(mr -> {
            String tok = mr.group(), d1 = decodePercent(tok);
            return (matchesPercentDecoded(d1)
                    || matchesPercentDecoded(decodePercent(d1)))
                    ? Q_RED : Matcher.quoteReplacement(tok);
        });
        s = PUNY_SPAN.matcher(s).replaceAll(mr -> {
            String tok = mr.group();
            return containsAny(decodePunycodeHost(tok))
                    ? Q_RED : Matcher.quoteReplacement(tok);
        });
        s = B64_SPAN.matcher(s).replaceAll(mr -> {
            String tok = mr.group();
            return base64Matches(tok) ? Q_RED : Matcher.quoteReplacement(tok);
        });
        for (Pattern p : literalPatterns) {
            s = p.matcher(s).replaceAll(Q_RED);
        }
        return s;
    }

    private boolean matchesPercentDecoded(String decoded) {
        if (matchesPlainOrPuny(decoded)) { return true; }
        Matcher m = B64_SPAN.matcher(decoded);
        while (m.find()) {
            if (base64Matches(m.group())) { return true; }
        }
        return false;
    }

    private boolean matchesPlainOrPuny(String text) {
        return containsAny(text)
                || containsAny(decodePunycodeHost(text));
    }

    boolean containsAny(String text) {
        String lower = text.toLowerCase(Locale.ROOT);
        for (String t : terms) { if (lower.contains(t)) { return true; } }
        return false;
    }

    private boolean base64Matches(String token) {
        String clean = token.replace('+', '-')
                .replace('/', '_').replace("=", "");
        for (int off = 0; off < 4; off++) {
            int rem = clean.length() - off;
            if (rem < MIN_B64_LEN) { break; }
            int usable = (rem % 4 == 1) ? rem - 1 : rem;
            byte[] dec = Base64.getUrlDecoder()
                    .decode(clean.substring(off, off + usable));
            if (matchesPlainOrPuny(new String(dec, StandardCharsets.UTF_8))) {
                return true;
            }
        }
        return false;
    }

    static String decodePunycodeHost(String host) {
        String[] labels = host.split("\\.", -1);
        StringBuilder sb = new StringBuilder(host.length());
        for (int idx = 0; idx < labels.length; idx++) {
            if (idx > 0) { sb.append('.'); }
            String lb = labels[idx], low = asciiLower(lb);
            int xn = low.indexOf("xn--");
            if (xn >= 0) {
                sb.append(lb, 0, xn).append(decodePunyLabel(
                        lb.substring(xn), low.substring(xn + 4)));
            } else {
                sb.append(lb);
            }
        }
        return sb.toString();
    }

    private static String asciiLower(String s) {
        return s.chars().map(c -> c >= 'A' && c <= 'Z' ? c + 32 : c)
                .collect(StringBuilder::new, StringBuilder::appendCodePoint,
                        StringBuilder::append).toString();
    }

    private static String decodePunyLabel(String orig, String in) {
        if (in.isEmpty() || in.length() > MAX_PUNY_LABEL) { return orig; }
        int dash = in.lastIndexOf('-');
        int n = 128, i = 0, bias = 72, pos = dash + 1;
        List<Integer> out = new ArrayList<>();
        for (int j = 0; j < dash; j++) { out.add((int) in.charAt(j)); }
        while (pos < in.length()) {
            int oldi = i;
            long[] next = readDelta(in, pos, i, bias);
            if (next.length == 0) { return orig; }
            i = (int) next[0];
            pos = (int) next[1];
            int len = out.size() + 1;
            bias = adaptBias(i - oldi, len, oldi == 0);
            n += i / len;
            if (!Character.isValidCodePoint(n)) { return orig; }
            i %= len;
            out.add(i++, n);
        }
        StringBuilder sb = new StringBuilder(out.size());
        for (int cp : out) { sb.appendCodePoint(cp); }
        return sb.toString();
    }

    private static long[] readDelta(String in, int pos, int cur, int bias) {
        long i = cur, w = 1;
        for (int k = 36; ; k += 36) {
            if (pos >= in.length()) { return new long[0]; }
            int d = punyDigit(in.charAt(pos++));
            if (d < 0 || i + d * w > MAX_PUNY_I) { return new long[0]; }
            i += d * w;
            int t = Math.clamp(k - bias, 1, 26);
            if (d < t) { return new long[] {i, pos}; }
            w *= (36 - t);
        }
    }

    private static int punyDigit(char c) {
        if (c >= 'a' && c <= 'z') { return c - 'a'; }
        return (c >= '0' && c <= '9') ? c - '0' + 26 : -1;
    }

    private static int adaptBias(int delta, int points, boolean first) {
        int d = first ? delta / 700 : delta / 2;
        d += d / points;
        int k = 0;
        while (d > 455) { d /= 35; k += 36; }
        return k + (36 * d) / (d + 38);
    }

    static String decodePercent(String s) {
        int len = s.length();
        ByteArrayOutputStream out = new ByteArrayOutputStream(len);
        for (int i = 0; i < len; i++) {
            char c = s.charAt(i);
            if (c == '%' && i + 2 < len) {
                int hi = Character.digit(s.charAt(i + 1), 16);
                int lo = Character.digit(s.charAt(i + 2), 16);
                if (hi >= 0 && lo >= 0) {
                    out.write((hi << 4) | lo);
                    i += 2;
                    continue;
                }
            }
            byte[] ch = String.valueOf(c == '+' ? ' ' : c)
                    .getBytes(StandardCharsets.UTF_8);
            out.write(ch, 0, ch.length);
        }
        return out.toString(StandardCharsets.UTF_8);
    }

    @Override public String toString() {
        return "BlocklistMatcher[terms=" + terms.size() + "]";
    }
}
