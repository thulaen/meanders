// REQ: REQ-13-020
// REQ: REQ-28-001
package org.meanders.security.api;

import java.security.MessageDigest;
import java.util.Arrays;
import java.util.Objects;

/** Immutable value types for owner password auth and salted token digests. */
public interface OwnerAuthModels {

    /** Salted PBKDF2-HMAC-SHA256 password hash that never leaks in toString. */
    final class PasswordHash {
        public static final int SALT_BYTES = 16;
        public static final int HASH_BYTES = 32;
        public static final int MIN_ITERATIONS = 100_000;
        public static final int MAX_ITERATIONS = 2_000_000;
        private final int iterations;
        private final byte[] salt;
        private final byte[] hash;

        public PasswordHash(int iterations, byte[] salt, byte[] hash) {
            Objects.requireNonNull(salt, "salt");
            Objects.requireNonNull(hash, "hash");
            if (iterations < MIN_ITERATIONS || iterations > MAX_ITERATIONS
                    || salt.length != SALT_BYTES || hash.length != HASH_BYTES) {
                throw new IllegalArgumentException("Invalid password hash");
            }
            this.iterations = iterations;
            this.salt = salt.clone();
            this.hash = hash.clone();
        }
        public int iterations() { return iterations; }
        public byte[] salt() { return salt.clone(); }
        public byte[] hash() { return hash.clone(); }
        @Override public boolean equals(Object o) {
            return o instanceof PasswordHash t && iterations == t.iterations
                    && MessageDigest.isEqual(salt, t.salt)
                    && MessageDigest.isEqual(hash, t.hash);
        }
        @Override public int hashCode() {
            return Objects.hash(iterations, Arrays.hashCode(salt),
                    Arrays.hashCode(hash));
        }
        @Override public String toString() { return RedactedSecret.REDACTED; }
    }

    /** Single salted SHA-256 secret digest (never leaks digest bytes). */
    final class SaltedDigest {
        public static final int SALT_BYTES = 16;
        public static final int DIGEST_BYTES = 32;
        private final byte[] salt;
        private final byte[] digest;

        public SaltedDigest(byte[] salt, byte[] digest) {
            Objects.requireNonNull(salt, "salt");
            Objects.requireNonNull(digest, "digest");
            if (salt.length != SALT_BYTES || digest.length != DIGEST_BYTES) {
                throw new IllegalArgumentException("Invalid salted digest");
            }
            this.salt = salt.clone();
            this.digest = digest.clone();
        }
        public byte[] salt() { return salt.clone(); }
        public byte[] digest() { return digest.clone(); }
        @Override public boolean equals(Object o) {
            return o instanceof SaltedDigest t
                    && MessageDigest.isEqual(salt, t.salt)
                    && MessageDigest.isEqual(digest, t.digest);
        }
        @Override public int hashCode() {
            return Objects.hash(Arrays.hashCode(salt), Arrays.hashCode(digest));
        }
        @Override public String toString() { return RedactedSecret.REDACTED; }
    }
}
