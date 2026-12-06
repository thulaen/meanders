// REQ: REQ-25-006
package org.meanders.kernel.core;

import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.*;

/** Deterministic SHA-256 hex derivation key for idempotency (Parts 25, 26). */
public record DerivationKey(String digest) {
    public static final int HEX_LENGTH = 64;
    public DerivationKey {
        Objects.requireNonNull(digest, "digest");
        boolean hex = digest.chars().allMatch(
                c -> (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'));
        if (digest.length() != HEX_LENGTH || !hex) {
            throw new IllegalArgumentException("digest must be 64 lower hex");
        }
    }
    public static DerivationKey of(String... parts) {
        return digestWith("SHA-256", parts);
    }
    static DerivationKey digestWith(String alg, String... parts) {
        if (Objects.requireNonNull(parts, "parts").length == 0) {
            throw new IllegalArgumentException("parts must not be empty");
        }
        MessageDigest md;
        try { md = MessageDigest.getInstance(alg); }
        catch (NoSuchAlgorithmException ex) {
            throw new IllegalStateException("missing digest: " + alg, ex);
        }
        for (String p : parts) {
            byte[] u = Objects.requireNonNull(p)
                    .getBytes(StandardCharsets.UTF_8);
            md.update((u.length + ":").getBytes(StandardCharsets.US_ASCII));
            md.update(u);
        }
        return new DerivationKey(HexFormat.of().formatHex(md.digest()));
    }
}
