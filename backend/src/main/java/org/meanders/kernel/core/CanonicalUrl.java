// REQ: REQ-02-031
// REQ: REQ-09-014
// REQ: REQ-25-006
package org.meanders.kernel.core;

import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.function.Function;
import java.util.stream.Collectors;

/** Normalized canonical URL with Gap 99 / Gap 246 rules (Parts 2, 9). */
public record CanonicalUrl(String value) {
    private static OptionalInt noPosts(PostId p) { return OptionalInt.empty(); }
    public CanonicalUrl {
        if (!Objects.requireNonNull(value, "value")
                .equals(normalize(value, CanonicalUrl::noPosts))) {
            throw new IllegalArgumentException("non-canonical url");
        }
    }
    public static CanonicalUrl parse(String raw) {
        return parse(raw, CanonicalUrl::noPosts);
    }
    public static CanonicalUrl parse(
            String raw, Function<PostId, OptionalInt> postPages) {
        Objects.requireNonNull(postPages, "postPages");
        return new CanonicalUrl(
                normalize(Objects.requireNonNull(raw, "raw"), postPages));
    }
    public String comparisonKey() {
        int pathIdx = value.indexOf('/', value.indexOf("://") + 3);
        int len = value.length();
        StringBuilder out = new StringBuilder(len).append(value, 0, pathIdx);
        byte[] buf = new byte[len - pathIdx];
        for (int i = pathIdx; i < len; ) {
            if (!isPct(value, i)) { out.append(value.charAt(i++)); continue; }
            int n = 0;
            while (isPct(value, i)) {
                buf[n++] = (byte) ((hexVal(value.charAt(i + 1)) << 4)
                        | hexVal(value.charAt(i + 2)));
                i += 3;
            }
            out.append(new String(buf, 0, n, StandardCharsets.UTF_8));
        }
        return out.toString();
    }
    public Optional<PageKey> extractPageKey(SiteId siteId) {
        Objects.requireNonNull(siteId, "siteId");
        int pathIdx = value.indexOf('/', value.indexOf("://") + 3);
        List<String> segs = splitSegments(value.substring(pathIdx));
        int page = 1;
        int end = segs.size();
        long p = end > 0 ? prefixedLong(segs.get(end - 1), "page-") : 0L;
        if (p >= 2L && p <= Integer.MAX_VALUE) { page = (int) p; end--; }
        if (end < 2) { return Optional.empty(); }
        String sec = asciiLower(segs.get(end - 2));
        ContentType type = "threads".equals(sec) ? ContentType.THREAD
                : "resources".equals(sec) ? ContentType.RESOURCE : null;
        String slug = segs.get(end - 1);
        int dot = slug.lastIndexOf('.');
        long id = posLong(dot >= 0 ? slug.substring(dot + 1) : slug);
        return (type == null || id == 0L) ? Optional.empty()
                : Optional.of(new PageKey(siteId, type, id, page));
    }
    private static String normalize(
            String raw, Function<PostId, OptionalInt> postPages) {
        if (raw.chars().anyMatch(c -> c < 0x20 || c == 0x7F)) {
            throw new IllegalArgumentException("invalid url control char");
        }
        String trimmed = raw.trim();
        int sep = trimmed.indexOf("://");
        if (sep < 1 || trimmed.indexOf(' ') >= 0) {
            throw new IllegalArgumentException("invalid url");
        }
        String scheme = asciiLower(trimmed.substring(0, sep));
        if (!"http".equals(scheme) && !"https".equals(scheme)) {
            throw new IllegalArgumentException("unsupported scheme");
        }
        String rest = stripQuery(trimmed.substring(sep + 3));
        int slash = rest.indexOf('/');
        String auth = normalizeAuthority(
                scheme, slash < 0 ? rest : rest.substring(0, slash));
        return scheme + "://" + auth + normalizePath(
                slash < 0 ? "" : rest.substring(slash), postPages);
    }
    private static String stripQuery(String s) {
        int q = s.indexOf('?'), h = s.indexOf('#');
        int cut = q >= 0 ? q : s.length();
        return s.substring(0, h >= 0 && h < cut ? h : cut);
    }
    private static String normalizeAuthority(String scheme, String rawAuth) {
        String lower = asciiLower(rawAuth);
        int colon = lower.indexOf(':');
        String host = colon < 0 ? lower : lower.substring(0, colon);
        if (!isValidHost(host)) { throw new IllegalArgumentException("host"); }
        if (colon < 0) { return host; }
        long port = posLong(lower.substring(colon + 1));
        if (port == 0L || port > 65535L) {
            throw new IllegalArgumentException("invalid port");
        }
        return port == ("http".equals(scheme) ? 80L : 443L)
                ? host : host + ":" + port;
    }
    private static boolean isValidHost(String h) {
        return !h.isEmpty() && h.charAt(0) != '.'
                && h.charAt(h.length() - 1) != '.' && !h.contains("..")
                && h.chars().allMatch(c -> (c >= 'a' && c <= 'z')
                        || (c >= '0' && c <= '9') || c == '.' || c == '-');
    }
    private static String normalizePath(
            String rawPath, Function<PostId, OptionalInt> postPages) {
        List<String> segs = splitSegments(rawPath);
        int resolvedPage = 0;
        while (!segs.isEmpty()) {
            int next = reduceTail(segs, postPages);
            if (next < 0) { break; }
            if (resolvedPage == 0 && next > 0) { resolvedPage = next; }
        }
        if (resolvedPage >= 2) { segs.add("page-" + resolvedPage); }
        return segs.isEmpty() ? "/" : "/" + String.join("/", segs) + "/";
    }
    private static int reduceTail(
            List<String> segs, Function<PostId, OptionalInt> postPages) {
        String last = segs.getLast();
        if (isDropNav(last)) { segs.removeLast(); return 0; }
        long post = prefixedLong(last, "post-");
        if (post > 0L) {
            segs.removeLast();
            int p = postPages.apply(new PostId(post)).orElse(1);
            if (p < 1) { throw new IllegalArgumentException("page < 1"); }
            return p;
        }
        long page = prefixedLong(last, "page-");
        if (page >= 2L && page <= Integer.MAX_VALUE) {
            segs.removeLast(); return (int) page;
        }
        return -1;
    }
    private static boolean isDropNav(String seg) {
        String low = asciiLower(seg);
        return "latest".equals(low) || "unread".equals(low)
                || "reply".equals(low) || prefixedLong(low, "page-") == 1L;
    }
    private static List<String> splitSegments(String path) {
        return Arrays.stream(path.split("/")).filter(s -> !s.isEmpty())
                .collect(Collectors.toCollection(ArrayList::new));
    }
    private static boolean isPct(String s, int i) {
        return i + 2 < s.length() && s.charAt(i) == '%'
                && hexVal(s.charAt(i + 1)) >= 0 && hexVal(s.charAt(i + 2)) >= 0;
    }
    private static int hexVal(char c) {
        if (c >= '0' && c <= '9') { return c - '0'; }
        if (c >= 'A' && c <= 'F') { return c - 'A' + 10; }
        return c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1;
    }
    private static long prefixedLong(String seg, String prefix) {
        String low = asciiLower(seg);
        return low.startsWith(prefix)
                ? posLong(low.substring(prefix.length())) : 0L;
    }
    private static long posLong(String s) {
        if (s.isEmpty() || s.charAt(0) < '1' || s.charAt(0) > '9'
                || s.chars().anyMatch(c -> c < '0' || c > '9')) { return 0L; }
        try { return Long.parseLong(s); }
        catch (NumberFormatException ex) { return 0L; }
    }
    private static String asciiLower(String s) {
        return s.chars().map(c -> c >= 'A' && c <= 'Z' ? c + 32 : c)
                .collect(StringBuilder::new, StringBuilder::appendCodePoint,
                        StringBuilder::append).toString();
    }
}
