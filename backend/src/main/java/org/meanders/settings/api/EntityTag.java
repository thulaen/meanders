// REQ: REQ-26-007
package org.meanders.settings.api;

import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import org.jspecify.annotations.Nullable;

/** RFC 7232 weak/strong ETag and If-Match parser for versioned settings. */
public record EntityTag(long version, boolean weak) {

    public EntityTag {
        if (version < 1L) {
            throw new IllegalArgumentException("version must be >= 1");
        }
    }

    public static EntityTag strong(long version) {
        return new EntityTag(version, false);
    }

    public static EntityTag weak(long version) {
        return new EntityTag(version, true);
    }

    public String headerValue() {
        String quoted = "\"v" + version + "\"";
        return weak ? "W/" + quoted : quoted;
    }

    /** RFC 7232 strong comparison (both tags must be strong, equal version). */
    public boolean strongMatches(EntityTag other) {
        Objects.requireNonNull(other, "other");
        return !weak && !other.weak && version == other.version;
    }

    /** RFC 7232 weak comparison (equal version regardless of weakness). */
    public boolean weakMatches(EntityTag other) {
        Objects.requireNonNull(other, "other");
        return version == other.version;
    }

    /** Parses {@code "vN"}, {@code "N"}, {@code W/"vN"}, or {@code W/"N"}. */
    public static Optional<EntityTag> parse(String raw) {
        String s = Objects.requireNonNull(raw, "raw").trim();
        boolean isWeak = s.startsWith("W/");
        String opaque = isWeak ? s.substring(2) : s;
        if (opaque.length() < 3 || opaque.charAt(0) != '"'
                || opaque.charAt(opaque.length() - 1) != '"') {
            return Optional.empty();
        }
        String inner = opaque.substring(1, opaque.length() - 1);
        String digits = inner.startsWith("v") ? inner.substring(1) : inner;
        return parsePositiveVersion(digits)
                .map(v -> new EntityTag(v, isWeak));
    }

    private static Optional<Long> parsePositiveVersion(String digits) {
        if (digits.isEmpty()) {
            return Optional.empty();
        }
        for (int i = 0; i < digits.length(); i++) {
            char c = digits.charAt(i);
            if (c < '0' || c > '9') {
                return Optional.empty();
            }
        }
        try {
            long parsed = Long.parseLong(digits);
            return parsed >= 1L ? Optional.of(parsed) : Optional.empty();
        } catch (NumberFormatException ex) {
            return Optional.empty();
        }
    }

    /** Parsed RFC 7232 {@code If-Match} precondition header. */
    public sealed interface IfMatch
            permits IfMatch.Wildcard, IfMatch.Tags {

        boolean matches(EntityTag current);

        enum Wildcard implements IfMatch {
            INSTANCE;

            @Override public boolean matches(EntityTag current) {
                Objects.requireNonNull(current, "current");
                return true;
            }
        }

        record Tags(List<EntityTag> tags) implements IfMatch {
            public Tags {
                tags = List.copyOf(Objects.requireNonNull(tags, "tags"));
                if (tags.isEmpty()) {
                    throw new IllegalArgumentException("tags empty");
                }
            }

            @Override public boolean matches(EntityTag current) {
                Objects.requireNonNull(current, "current");
                for (EntityTag tag : tags) {
                    if (tag.strongMatches(current)) {
                        return true;
                    }
                }
                return false;
            }
        }
    }

    /** Parses an RFC 7232 {@code If-Match} header ({@code *} or tag list). */
    public static Optional<IfMatch> parseIfMatch(@Nullable String header) {
        if (header == null) {
            return Optional.empty();
        }
        String trimmed = header.trim();
        if (trimmed.isEmpty()) {
            return Optional.empty();
        }
        if ("*".equals(trimmed)) {
            return Optional.of(IfMatch.Wildcard.INSTANCE);
        }
        List<EntityTag> parsed = new ArrayList<>();
        int start = 0;
        int comma;
        do {
            comma = trimmed.indexOf(',', start);
            String token = comma < 0
                    ? trimmed.substring(start)
                    : trimmed.substring(start, comma);
            Optional<EntityTag> tag = parse(token);
            if (tag.isEmpty()) {
                return Optional.empty();
            }
            parsed.add(tag.get());
            start = comma + 1;
        } while (comma >= 0);
        return Optional.of(new IfMatch.Tags(parsed));
    }
}
