// REQ: REQ-13-020
// REQ: REQ-13-066
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.internal;

import static java.nio.charset.StandardCharsets.UTF_8;
import static java.util.Objects.requireNonNull;

import java.math.BigInteger;
import java.nio.ByteBuffer;
import java.security.*;
import java.security.interfaces.*;
import java.security.spec.NamedParameterSpec;
import java.time.*;
import java.util.*;
import org.meanders.kernel.error.*;
import org.meanders.security.api.*;
import org.meanders.security.internal.ClientDataParser.ClientData;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

/** JDK 25 WebAuthn/Passkey Ed25519 and ES256 (P-256) assertion verifier. */
@Component
public final class JdkWebAuthnVerifier implements WebAuthnVerifier {
    static final Duration MAX_TTL = Duration.ofMinutes(10);
    private static final int CHALLENGE_BYTES = 32, UP = 1, UV = 4;
    private static final String P = "security.webauthn.";
    private static final String ED25519 = NamedParameterSpec.ED25519.getName();
    private static final BigInteger P256_ORDER = new BigInteger(
            "FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551",
            16);
    private final Clock clock;
    private final RandomBytes randomBytes;
    private final String digestAlg;
    @Autowired public JdkWebAuthnVerifier(Clock clock) {
        this(clock, RandomBytes.from(new SecureRandom()), "SHA-256");
    }
    private JdkWebAuthnVerifier(Clock c, RandomBytes r, String alg) {
        this.clock = requireNonNull(c, "clock");
        this.randomBytes = r;
        this.digestAlg = alg;
    }
    static JdkWebAuthnVerifier withConfig(Clock c, RandomBytes r, String a) {
        return new JdkWebAuthnVerifier(c, r, a);
    }
    @Override public Result<Challenge> issueChallenge(
            String origin, String rpId, Duration ttl, boolean requireUv) {
        requireNonNull(origin, "origin");
        requireNonNull(rpId, "rpId");
        requireNonNull(ttl, "ttl");
        if (ttl.isZero() || ttl.isNegative() || ttl.compareTo(MAX_TTL) > 0) {
            return eVal("invalid_ttl");
        }
        if (!WebAuthnVerifier.isValidOrigin(origin)
                || !WebAuthnVerifier.isValidRpId(rpId)) {
            return eVal("invalid_rp");
        }
        byte[] raw = randomBytes.nextBytes(CHALLENGE_BYTES);
        if (raw.length != CHALLENGE_BYTES) { return eInt("Bad RNG length"); }
        String b64 = Base64.getUrlEncoder().withoutPadding()
                .encodeToString(raw);
        RedactedSecret.clear(raw);
        return Result.ok(new Challenge(
                b64, origin, rpId, clock.instant().plus(ttl), requireUv));
    }
    @Override public Result<VerifiedAssertion> verifyAssertion(
            Credential cred, Challenge chal, Assertion a) {
        requireNonNull(cred, "credential");
        requireNonNull(chal, "challenge");
        requireNonNull(a, "assertion");
        if (!cred.credentialId().equals(a.credentialId())) {
            return eAuth("credential_mismatch");
        }
        if (clock.instant().isAfter(chal.expiresAt())) {
            return eAuth("challenge_expired");
        }
        byte[] json = a.clientDataJson();
        return ClientDataParser.parse(json).flatMap(cd -> checkData(cd, chal))
                .flatMap(ok -> verifyAuthAndSig(cred, chal, a, json));
    }
    private Result<Boolean> checkData(ClientData cd, Challenge chal) {
        if (!"webauthn.get".equals(cd.type())) { return eAuth("invalid_type"); }
        if (cd.crossOrigin()) { return eAuth("cross_origin"); }
        if (!MessageDigest.isEqual(cd.challenge().getBytes(UTF_8),
                chal.value().getBytes(UTF_8))) {
            return eAuth("challenge_mismatch");
        }
        return chal.expectedOrigin().equals(cd.origin()) ? Result.ok(true)
                : eAuth("origin_mismatch");
    }
    private Result<VerifiedAssertion> verifyAuthAndSig(
            Credential cred, Challenge chal, Assertion a, byte[] json) {
        return sha256(chal.expectedRpId().getBytes(UTF_8))
                .flatMap(h -> checkAuth(chal, a.authenticatorData(), h))
                .flatMap(cnt -> signatureAlg(cred.publicKey()).flatMap(alg ->
                        sha256(json).flatMap(
                                jh -> checkSig(cred, alg, jh, a, cnt))));
    }
    private Result<Long> checkAuth(
            Challenge chal, byte[] auth, byte[] rpHash) {
        if (!MessageDigest.isEqual(Arrays.copyOf(auth, 32), rpHash)) {
            return eAuth("rpid_mismatch");
        }
        int flags = auth[32] & 0xFF;
        if ((flags & UP) == 0) { return eAuth("user_not_present"); }
        if (chal.requireUserVerification() && (flags & UV) == 0) {
            return eAuth("user_not_verified");
        }
        return Result.ok(
                Integer.toUnsignedLong(ByteBuffer.wrap(auth, 33, 4).getInt()));
    }
    private Result<VerifiedAssertion> checkSig(
            Credential cred, String alg, byte[] jh, Assertion a, long cnt) {
        try {
            Signature sig = Signature.getInstance(alg);
            sig.initVerify(cred.publicKey());
            sig.update(a.authenticatorData());
            sig.update(jh);
            if (!sig.verify(a.signature())) {
                return eAuth("invalid_signature");
            }
        } catch (GeneralSecurityException e) {
            return eAuth("invalid_signature");
        }
        if (cred.signCount() > 0L && cnt <= cred.signCount()) {
            return Result.err(new DomainError.PolicyDenied(
                    ec("cloned_authenticator"), "Cloned key"));
        }
        return Result.ok(new VerifiedAssertion(cred.credentialId(), cnt));
    }
    static Result<String> signatureAlg(PublicKey key) {
        if (key instanceof EdECPublicKey ed
                && ED25519.equals(ed.getParams().getName())) {
            return Result.ok("Ed25519");
        }
        if (key instanceof ECPublicKey ec
                && ec.getParams().getCurve().getField().getFieldSize() == 256
                && P256_ORDER.equals(ec.getParams().getOrder())) {
            return Result.ok("SHA256withECDSA");
        }
        return eVal("unsupported_key");
    }
    private Result<byte[]> sha256(byte[] data) {
        try {
            return Result.ok(MessageDigest.getInstance(digestAlg).digest(data));
        } catch (NoSuchAlgorithmException e) { return eInt("No digest"); }
    }
    private static ErrorCode ec(String k) { return ErrorCode.of(P + k); }
    private static <T> Result<T> eAuth(String k) {
        return Result.err(new DomainError.AuthFailed(ec(k), "Auth: " + k));
    }
    private static <T> Result<T> eVal(String k) {
        return Result.err(new DomainError.Validation(ec(k), "Invalid: " + k));
    }
    private static <T> Result<T> eInt(String m) {
        return Result.err(new DomainError.Internal(ec("crypto_failed"), m));
    }
}
