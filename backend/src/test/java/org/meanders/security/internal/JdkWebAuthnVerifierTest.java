// REQ: REQ-13-020
// REQ: REQ-13-066
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.lang.reflect.Proxy;
import java.math.BigInteger;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.interfaces.ECPublicKey;
import java.security.spec.*;
import java.time.*;
import java.util.Arrays;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.RandomBytes;
import org.meanders.security.api.WebAuthnVerifier.*;

/** Tests for JdkWebAuthnVerifier (Ed25519, ES256, anti-clone, bindings). */
class JdkWebAuthnVerifierTest {

    private static final String ORIGIN = "https://dell.local.example";
    private static final String RP_ID = "dell.local.example";
    private static final Instant T0 = Instant.ofEpochSecond(1_700_000_000L);

    @Test
    void verifiesEd25519AndEs256AssertionsAndZeroizesChallengeRawBytes()
            throws GeneralSecurityException {
        byte[] rawChal = new byte[32];
        Arrays.fill(rawChal, (byte) 5);
        JdkWebAuthnVerifier verifier = JdkWebAuthnVerifier.withConfig(
                Clock.fixed(T0, ZoneOffset.UTC), len -> rawChal, "SHA-256");
        Challenge ch = verifier.issueChallenge(
                ORIGIN, RP_ID, Duration.ofMinutes(5), true).orElseThrow();
        assertThat(rawChal).containsOnly((byte) 0);
        assertThat(ch.expiresAt()).isEqualTo(T0.plusSeconds(300));

        KeyPair ed = KeyPairGenerator.getInstance("Ed25519").generateKeyPair();
        Credential edCred = new Credential("ed-cred", ed.getPublic(), 0L);
        Assertion edZero = sign(ed, "ed-cred", ch, 0x05, 0L);
        assertThat(verifier.verifyAssertion(edCred, ch, edZero))
                .isEqualTo(Result.ok(new VerifiedAssertion("ed-cred", 0L)));
        Assertion edOne = sign(ed, "ed-cred", ch, 0x05, 1L);
        assertThat(verifier.verifyAssertion(edCred, ch, edOne))
                .isEqualTo(Result.ok(new VerifiedAssertion("ed-cred", 1L)));

        KeyPairGenerator ecGen = KeyPairGenerator.getInstance("EC");
        ecGen.initialize(new ECGenParameterSpec("secp256r1"));
        KeyPair p256 = ecGen.generateKeyPair();
        Credential ecCred = new Credential("ec-cred", p256.getPublic(), 10L);
        long highUnsigned = 0x8000_0001L;
        Assertion ecAssert = sign(p256, "ec-cred", ch, 0x05, highUnsigned);
        assertThat(verifier.verifyAssertion(ecCred, ch, ecAssert))
                .isEqualTo(Result.ok(
                        new VerifiedAssertion("ec-cred", highUnsigned)));
    }

    @Test
    void rejectsExpiredWrongCredFlagsAndClonedSignCount()
            throws GeneralSecurityException {
        JdkWebAuthnVerifier v = new JdkWebAuthnVerifier(
                Clock.fixed(T0, ZoneOffset.UTC));
        Challenge ch = v.issueChallenge(
                ORIGIN, RP_ID, Duration.ofMinutes(5), true).orElseThrow();
        KeyPair ed = KeyPairGenerator.getInstance("Ed25519").generateKeyPair();
        Credential cred = new Credential("ed-1", ed.getPublic(), 5L);
        Assertion ok = sign(ed, "ed-1", ch, 0x05, 6L);
        assertErr(v.verifyAssertion(new Credential("other", ed.getPublic(), 5L),
                ch, ok), DomainError.AuthFailed.class,
                "security.webauthn.credential_mismatch");
        assertThat(new JdkWebAuthnVerifier(
                Clock.fixed(ch.expiresAt(), ZoneOffset.UTC))
                .verifyAssertion(cred, ch, ok).isOk()).isTrue();
        assertErr(new JdkWebAuthnVerifier(
                Clock.fixed(ch.expiresAt().plusNanos(1), ZoneOffset.UTC))
                .verifyAssertion(cred, ch, ok), DomainError.AuthFailed.class,
                "security.webauthn.challenge_expired");
        assertErr(v.verifyAssertion(cred, ch, sign(ed, "ed-1", ch, 0x04, 6L)),
                DomainError.AuthFailed.class,
                "security.webauthn.user_not_present");
        Assertion noUv = sign(ed, "ed-1", ch, 0x01, 6L);
        assertErr(v.verifyAssertion(cred, ch, noUv),
                DomainError.AuthFailed.class,
                "security.webauthn.user_not_verified");
        Challenge uvOpt = new Challenge(
                ch.value(), ORIGIN, RP_ID, ch.expiresAt(), false);
        assertThat(v.verifyAssertion(cred, uvOpt, noUv).isOk()).isTrue();
        assertErr(v.verifyAssertion(cred, ch, sign(ed, "ed-1", ch, 0x05, 5L)),
                DomainError.PolicyDenied.class,
                "security.webauthn.cloned_authenticator");
        assertErr(v.verifyAssertion(cred, ch, sign(ed, "ed-1", ch, 0x05, 0L)),
                DomainError.PolicyDenied.class,
                "security.webauthn.cloned_authenticator");
    }

    @Test
    void rejectsBadClientDataOriginAndRpHash() throws GeneralSecurityException {
        JdkWebAuthnVerifier v = new JdkWebAuthnVerifier(
                Clock.fixed(T0, ZoneOffset.UTC));
        Challenge ch = v.issueChallenge(
                ORIGIN, RP_ID, Duration.ofMinutes(10), true).orElseThrow();
        KeyPair ed = KeyPairGenerator.getInstance("Ed25519").generateKeyPair();
        Credential cred = new Credential("ed-1", ed.getPublic(), 0L);
        assertErr(v.verifyAssertion(cred, ch, rawAssertion(ed.getPrivate(),
                "{\"type\":\"webauthn.create\",\"challenge\":\"" + ch.value()
                        + "\",\"origin\":\"" + ORIGIN + "\"}", RP_ID)),
                DomainError.AuthFailed.class, "security.webauthn.invalid_type");
        assertErr(v.verifyAssertion(cred, ch, rawAssertion(ed.getPrivate(),
                "{\"type\":\"webauthn.get\",\"challenge\":\"" + ch.value()
                        + "\",\"origin\":\"" + ORIGIN
                        + "\",\"crossOrigin\":true}", RP_ID)),
                DomainError.AuthFailed.class, "security.webauthn.cross_origin");
        assertErr(v.verifyAssertion(cred, ch, rawAssertion(ed.getPrivate(),
                "{\"type\":\"webauthn.get\",\"challenge\":\"wrong\","
                        + "\"origin\":\"" + ORIGIN + "\"}", RP_ID)),
                DomainError.AuthFailed.class,
                "security.webauthn.challenge_mismatch");
        assertErr(v.verifyAssertion(cred, ch, rawAssertion(ed.getPrivate(),
                "{\"type\":\"webauthn.get\",\"challenge\":\"" + ch.value()
                        + "\",\"origin\":\"https://evil.example\"}", RP_ID)),
                DomainError.AuthFailed.class,
                "security.webauthn.origin_mismatch");
        assertErr(v.verifyAssertion(cred, ch, rawAssertion(ed.getPrivate(),
                "{\"type\":\"webauthn.get\",\"challenge\":\"" + ch.value()
                        + "\",\"origin\":\"" + ORIGIN + "\"}", "evil.example")),
                DomainError.AuthFailed.class,
                "security.webauthn.rpid_mismatch");
    }

    @Test
    void rejectsTamperedAndMalformedSignatures()
            throws GeneralSecurityException {
        JdkWebAuthnVerifier v = new JdkWebAuthnVerifier(
                Clock.fixed(T0, ZoneOffset.UTC));
        Challenge ch = v.issueChallenge(
                ORIGIN, RP_ID, Duration.ofMinutes(10), true).orElseThrow();
        KeyPair ed = KeyPairGenerator.getInstance("Ed25519").generateKeyPair();
        KeyPair other = KeyPairGenerator.getInstance("Ed25519")
                .generateKeyPair();
        Credential cred = new Credential("ed-1", ed.getPublic(), 5L);
        Assertion wrongKeyLowCount = sign(other, "ed-1", ch, 0x05, 1L);
        assertErr(v.verifyAssertion(cred, ch, wrongKeyLowCount),
                DomainError.AuthFailed.class,
                "security.webauthn.invalid_signature");
        assertErr(v.verifyAssertion(cred, ch, new Assertion("ed-1",
                wrongKeyLowCount.clientDataJson(),
                wrongKeyLowCount.authenticatorData(), new byte[] {1})),
                DomainError.AuthFailed.class,
                "security.webauthn.invalid_signature");
    }

    @Test
    void rejectsBadTtlBadRngAndUnsupportedPublicKeyCurves()
            throws GeneralSecurityException {
        JdkWebAuthnVerifier v = new JdkWebAuthnVerifier(
                Clock.fixed(T0, ZoneOffset.UTC));
        assertErr(v.issueChallenge(ORIGIN, RP_ID, Duration.ZERO, true),
                DomainError.Validation.class, "security.webauthn.invalid_ttl");
        assertErr(v.issueChallenge(ORIGIN, RP_ID, Duration.ofSeconds(-1), true),
                DomainError.Validation.class, "security.webauthn.invalid_ttl");
        assertErr(v.issueChallenge(ORIGIN, RP_ID,
                Duration.ofMinutes(10).plusNanos(1), true),
                DomainError.Validation.class, "security.webauthn.invalid_ttl");
        assertErr(v.issueChallenge("http://bad", RP_ID,
                Duration.ofMinutes(1), true),
                DomainError.Validation.class, "security.webauthn.invalid_rp");
        assertErr(v.issueChallenge(ORIGIN, "", Duration.ofMinutes(1), true),
                DomainError.Validation.class, "security.webauthn.invalid_rp");
        JdkWebAuthnVerifier badRng = JdkWebAuthnVerifier.withConfig(
                Clock.fixed(T0, ZoneOffset.UTC), len -> new byte[4], "SHA-256");
        assertErr(badRng.issueChallenge(
                ORIGIN, RP_ID, Duration.ofMinutes(1), true),
                DomainError.Internal.class, "security.webauthn.crypto_failed");

        KeyPair ed448 = KeyPairGenerator.getInstance("Ed448").generateKeyPair();
        KeyPairGenerator ecGen = KeyPairGenerator.getInstance("EC");
        ecGen.initialize(new ECGenParameterSpec("secp384r1"));
        KeyPair p384 = ecGen.generateKeyPair();
        ecGen.initialize(new ECGenParameterSpec("secp256r1"));
        ECPublicKey p256 = (ECPublicKey) ecGen.generateKeyPair().getPublic();
        ECPublicKey wrongOrder = wrongOrder256Key(p256);
        KeyPair rsa = KeyPairGenerator.getInstance("RSA").generateKeyPair();
        for (PublicKey bad : new PublicKey[] {
                ed448.getPublic(), p384.getPublic(), wrongOrder,
                rsa.getPublic()}) {
            assertErr(JdkWebAuthnVerifier.signatureAlg(bad),
                    DomainError.Validation.class,
                    "security.webauthn.unsupported_key");
        }
    }

    @Test
    void mapsUnsupportedKeyAndDigestFailure() throws GeneralSecurityException {
        JdkWebAuthnVerifier v = new JdkWebAuthnVerifier(
                Clock.fixed(T0, ZoneOffset.UTC));
        Challenge ch = v.issueChallenge(
                ORIGIN, RP_ID, Duration.ofMinutes(5), true).orElseThrow();
        KeyPair rsa = KeyPairGenerator.getInstance("RSA").generateKeyPair();
        Assertion dummy = new Assertion("c",
                ("{\"type\":\"webauthn.get\",\"challenge\":\"" + ch.value()
                        + "\",\"origin\":\"" + ORIGIN + "\"}")
                        .getBytes(StandardCharsets.UTF_8),
                authData(RP_ID, 0x05, 1L), new byte[64]);
        assertErr(v.verifyAssertion(new Credential("c", rsa.getPublic(), 0L),
                ch, dummy), DomainError.Validation.class,
                "security.webauthn.unsupported_key");
        JdkWebAuthnVerifier badDig = JdkWebAuthnVerifier.withConfig(
                Clock.fixed(T0, ZoneOffset.UTC),
                RandomBytes.from(new SecureRandom()), "NO_DIGEST");
        assertErr(badDig.verifyAssertion(
                new Credential("c", rsa.getPublic(), 0L), ch, dummy),
                DomainError.Internal.class, "security.webauthn.crypto_failed");
    }

    private static ECPublicKey wrongOrder256Key(ECPublicKey p256) {
        ECParameterSpec orig = p256.getParams();
        ECParameterSpec badSpec = new ECParameterSpec(
                orig.getCurve(), orig.getGenerator(), BigInteger.TEN, 1);
        return (ECPublicKey) Proxy.newProxyInstance(
                ECPublicKey.class.getClassLoader(),
                new Class<?>[] {ECPublicKey.class},
                (proxy, method, args) -> "getParams".equals(method.getName())
                        ? badSpec : method.invoke(p256, args));
    }

    private static Assertion sign(KeyPair kp, String credId,
            Challenge ch, int flags, long signCount)
            throws GeneralSecurityException {
        String alg = kp.getPublic() instanceof ECPublicKey
                ? "SHA256withECDSA" : "Ed25519";
        byte[] json = ("{\"type\":\"webauthn.get\",\"challenge\":\""
                + ch.value() + "\",\"origin\":\"" + ch.expectedOrigin()
                + "\",\"crossOrigin\":false}")
                .getBytes(StandardCharsets.UTF_8);
        byte[] auth = authData(ch.expectedRpId(), flags, signCount);
        Signature s = Signature.getInstance(alg);
        s.initSign(kp.getPrivate());
        s.update(auth);
        s.update(MessageDigest.getInstance("SHA-256").digest(json));
        return new Assertion(credId, json, auth, s.sign());
    }

    private static Assertion rawAssertion(
            PrivateKey priv, String jsonStr, String rpId)
            throws GeneralSecurityException {
        byte[] json = jsonStr.getBytes(StandardCharsets.UTF_8);
        byte[] auth = authData(rpId, 0x05, 1L);
        Signature s = Signature.getInstance("Ed25519");
        s.initSign(priv);
        s.update(auth);
        s.update(MessageDigest.getInstance("SHA-256").digest(json));
        return new Assertion("ed-1", json, auth, s.sign());
    }

    private static byte[] authData(String rpId, int flags, long signCount)
            throws GeneralSecurityException {
        byte[] rpHash = MessageDigest.getInstance("SHA-256")
                .digest(rpId.getBytes(StandardCharsets.UTF_8));
        return ByteBuffer.allocate(37).put(rpHash).put((byte) flags)
                .putInt((int) signCount).array();
    }

    private static void assertErr(Result<?> res,
            Class<? extends DomainError> type, String code) {
        assertThat(res.isErr()).isTrue();
        DomainError err = res.errorOption().orElseThrow();
        assertThat(err).isInstanceOf(type);
        assertThat(err.eventCode().value()).isEqualTo(code);
    }
}
