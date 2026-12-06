// REQ: REQ-13-020
// REQ: REQ-13-066
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.api;

import static java.util.Objects.requireNonNull;

import java.security.PublicKey;
import java.time.*;
import java.util.*;
import org.meanders.kernel.error.Result;

/** WebAuthn/Passkey Ed25519 and ES256 challenge and assertion verifier. */
public interface WebAuthnVerifier {
    long MAX_SIGN_COUNT = 0xFFFF_FFFFL;
    int MIN_AUTH_DATA_BYTES = 37, MAX_JSON_BYTES = 4_096, MAX_SIG_BYTES = 256;
    int MAX_AUTH_DATA_BYTES = 4_096, MAX_CRED_ID_LEN = 1_364;
    String B64URL =
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    /** Registered WebAuthn credential with stored monotonic signCount. */
    record Credential(
            String credentialId, PublicKey publicKey, long signCount) {
        public Credential {
            requireNonNull(credentialId, "credentialId");
            requireNonNull(publicKey, "publicKey");
            if (!validCredCount(credentialId, signCount)) {
                throw new IllegalArgumentException("Invalid WebAuthn cred");
            }
        }
        @Override public String toString() {
            return "WebAuthnCredential[id=" + credentialId + ",signCount="
                    + signCount + "]";
        }
    }
    /** Single-use time-limited WebAuthn authentication challenge. */
    record Challenge(String value, String expectedOrigin, String expectedRpId,
            Instant expiresAt, boolean requireUserVerification) {
        public Challenge {
            requireNonNull(value, "value");
            requireNonNull(expectedOrigin, "expectedOrigin");
            requireNonNull(expectedRpId, "expectedRpId");
            requireNonNull(expiresAt, "expiresAt");
            if (!isBase64Url(value) || !isValidOrigin(expectedOrigin)
                    || !isValidRpId(expectedRpId)) {
                throw new IllegalArgumentException("Invalid challenge");
            }
        }
        @Override public String toString() {
            return "WebAuthnChallenge[rpId=" + expectedRpId
                    + ",expiresAt=" + expiresAt + "]";
        }
    }
    /** Raw authenticator assertion bytes bound to a registered credential. */
    final class Assertion {
        private final String credentialId;
        private final byte[] clientDataJson, authenticatorData, signature;
        public Assertion(String id, byte[] json, byte[] auth, byte[] sig) {
            requireNonNull(id, "credentialId");
            requireNonNull(json, "clientDataJson");
            requireNonNull(auth, "authenticatorData");
            requireNonNull(sig, "signature");
            if (!isValidCredentialId(id) || !inRange(json.length, 1,
                            MAX_JSON_BYTES)
                    || !inRange(auth.length, MIN_AUTH_DATA_BYTES,
                            MAX_AUTH_DATA_BYTES)
                    || !inRange(sig.length, 1, MAX_SIG_BYTES)) {
                throw new IllegalArgumentException("Invalid assertion bounds");
            }
            this.credentialId = id;
            this.clientDataJson = json.clone();
            this.authenticatorData = auth.clone();
            this.signature = sig.clone();
        }
        private static boolean inRange(int v, int lo, int hi) {
            return v >= lo && v <= hi;
        }
        public String credentialId() { return credentialId; }
        public byte[] clientDataJson() { return clientDataJson.clone(); }
        public byte[] authenticatorData() { return authenticatorData.clone(); }
        public byte[] signature() { return signature.clone(); }
        @Override public boolean equals(Object o) {
            return o instanceof Assertion t
                    && credentialId.equals(t.credentialId)
                    && Arrays.equals(clientDataJson, t.clientDataJson)
                    && Arrays.equals(authenticatorData, t.authenticatorData)
                    && Arrays.equals(signature, t.signature);
        }
        @Override public int hashCode() {
            return Objects.hash(credentialId, Arrays.hashCode(clientDataJson),
                    Arrays.hashCode(authenticatorData),
                    Arrays.hashCode(signature));
        }
        @Override public String toString() {
            return "WebAuthnAssertion[id=" + credentialId + "]";
        }
    }
    /** Verified assertion carrying the updated monotonic signCount. */
    record VerifiedAssertion(String credentialId, long newSignCount) {
        public VerifiedAssertion {
            requireNonNull(credentialId, "credentialId");
            if (!validCredCount(credentialId, newSignCount)) {
                throw new IllegalArgumentException("Invalid verified result");
            }
        }
    }
    static boolean validCredCount(String id, long c) {
        return isValidCredentialId(id) && c >= 0L && c <= MAX_SIGN_COUNT;
    }
    static boolean isValidCredentialId(String id) {
        return !id.isEmpty() && id.length() <= MAX_CRED_ID_LEN
                && isB64Chars(id);
    }
    static boolean isBase64Url(String s) {
        return s.length() >= 16 && s.length() <= 128 && isB64Chars(s);
    }
    private static boolean isB64Chars(String s) {
        return s.chars().allMatch(c -> B64URL.indexOf(c) >= 0);
    }
    static boolean isValidOrigin(String o) {
        return o.startsWith("https://") && o.length() > 8 && o.length() <= 255
                && noSpaceOrCtrl(o);
    }
    static boolean isValidRpId(String r) {
        return !r.isEmpty() && r.length() <= 253 && noSpaceOrCtrl(r);
    }
    private static boolean noSpaceOrCtrl(String s) {
        return s.chars().noneMatch(
                c -> Character.isISOControl(c) || Character.isSpaceChar(c));
    }
    Result<Challenge> issueChallenge(String origin, String rpId, Duration ttl,
            boolean requireUv);
    Result<VerifiedAssertion> verifyAssertion(
            Credential cred, Challenge challenge, Assertion assertion);
}
