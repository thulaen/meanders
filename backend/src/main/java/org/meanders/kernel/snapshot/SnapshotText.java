// REQ: REQ-25-003
// REQ: REQ-25-006
package org.meanders.kernel.snapshot;

import java.util.*;

/** Pure ASCII/token validation and defensive-copy helpers for snapshots. */
interface SnapshotText {
    int MIN_LANG_LEN = 2;
    int MAX_LANG_LEN = 35;
    static String requireToken(String raw, int maxLen, String name) {
        Objects.requireNonNull(raw, name);
        int len = raw.length();
        boolean ctrl = raw.chars().anyMatch(c -> c < 0x20 || c == 0x7F);
        if (len == 0 || len > maxLen || raw.charAt(0) <= 0x20
                || raw.charAt(len - 1) <= 0x20 || ctrl) {
            throw new IllegalArgumentException("invalid " + name);
        }
        return raw;
    }
    static String requireLanguageTag(String raw) {
        Objects.requireNonNull(raw, "languageTag");
        int len = raw.length();
        if (len < MIN_LANG_LEN || len > MAX_LANG_LEN || raw.charAt(0) == '-'
                || raw.charAt(len - 1) == '-' || raw.contains("--")
                || !raw.chars().allMatch(SnapshotText::isLangChar)) {
            throw new IllegalArgumentException("invalid languageTag");
        }
        return raw;
    }
    private static boolean isLangChar(int c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
                || (c >= '0' && c <= '9') || c == '-';
    }
    static double requireFiniteNonNeg(double value, String name) {
        if (!Double.isFinite(value) || value < 0.0) {
            throw new IllegalArgumentException("invalid " + name);
        }
        return value == 0.0 ? 0.0 : value;
    }
    static Set<String> validateTokens(Set<String> raw, int maxLen, String n) {
        Objects.requireNonNull(raw, n);
        Set<String> out = new HashSet<>(raw.size());
        for (String item : raw) { out.add(requireToken(item, maxLen, n)); }
        return out;
    }
    static <V> Map<String, V> validateMap(
            Map<String, V> raw, int maxLen, String name) {
        Objects.requireNonNull(raw, name);
        Map<String, V> out = new HashMap<>(raw.size());
        for (var e : raw.entrySet()) {
            out.put(requireToken(e.getKey(), maxLen, name),
                    Objects.requireNonNull(e.getValue(), name));
        }
        return out;
    }
}
