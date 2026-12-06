// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.Ed25519Signature;
import org.meanders.security.api.Ed25519Signer;

/** Tests for JdkEd25519Signer: PKCS#8/X.509 load, rotation, domain binding. */
class JdkEd25519SignerTest {

    private final JdkEd25519Signer.Factory factory =
            new JdkEd25519Signer.Factory();

    @Test
    void loadsKeysSignsVerifiesRotatesAndRetiresCleanly()
            throws GeneralSecurityException {
        KeyPair kp1 = genKeyPair("Ed25519");
        KeyPair kp2 = genKeyPair("Ed25519");
        PrivateKey priv1 = factory.loadPrivateKey(
                kp1.getPrivate().getEncoded()).orElseThrow();
        PublicKey pub1 = factory.loadPublicKey(
                kp1.getPublic().getEncoded()).orElseThrow();

        Ed25519Signer s1 = factory.create(
                "ed-1", priv1, Map.of("ed-1", pub1)).orElseThrow();
        assertThat(s1.activeKeyId()).isEqualTo("ed-1");
        assertThat(s1.verificationKeyIds()).containsExactly("ed-1");

        byte[] msg = "canonical-raw-payload".getBytes(StandardCharsets.UTF_8);
        Ed25519Signature sig1 = s1.sign("addon.push", msg).orElseThrow();
        assertThat(s1.verify("addon.push", sig1, msg))
                .isEqualTo(Result.ok("ed-1"));

        Ed25519Signer s2 = s1.rotateTo(
                "ed-2", kp2.getPrivate(), kp2.getPublic()).orElseThrow();
        assertThat(s2.activeKeyId()).isEqualTo("ed-2");
        assertThat(s2.verificationKeyIds())
                .containsExactlyInAnyOrder("ed-1", "ed-2");
        assertThat(s2.verify("addon.push", sig1, msg))
                .isEqualTo(Result.ok("ed-1"));
        Ed25519Signature sig2 = s2.sign("addon.push", msg).orElseThrow();
        assertThat(s2.verify("addon.push", sig2, msg))
                .isEqualTo(Result.ok("ed-2"));

        Ed25519Signer s3 = s2.retirePublicKey("ed-1").orElseThrow();
        assertThat(s3.verificationKeyIds()).containsExactly("ed-2");
        assertErr(s3.verify("addon.push", sig1, msg),
                DomainError.AuthFailed.class, "security.ed25519.unknown_key");
        assertThat(s3.verify("addon.push", sig2, msg))
                .isEqualTo(Result.ok("ed-2"));
    }

    @Test
    void rejectsTamperedPayloadSignatureDomainSwapAndWrongKey()
            throws GeneralSecurityException {
        KeyPair kp1 = genKeyPair("Ed25519");
        KeyPair kp2 = genKeyPair("Ed25519");
        Ed25519Signer signer = factory.create("ed-1", kp1.getPrivate(),
                Map.of("ed-1", kp1.getPublic(), "ed-2", kp2.getPublic()))
                .orElseThrow();
        byte[] msg = "payload-bytes".getBytes(StandardCharsets.UTF_8);
        Ed25519Signature sig = signer.sign("addon.push", msg).orElseThrow();

        assertErr(signer.verify("backup.manifest", sig, msg),
                DomainError.AuthFailed.class,
                "security.ed25519.domain_mismatch");
        assertErr(signer.verify("addon.push", sig,
                "tampered-bytes".getBytes(StandardCharsets.UTF_8)),
                DomainError.AuthFailed.class,
                "security.ed25519.invalid_signature");

        byte[] badBytes = sig.bytes();
        badBytes[0] ^= 0x01;
        assertErr(signer.verify("addon.push",
                new Ed25519Signature("ed-1", "addon.push", badBytes), msg),
                DomainError.AuthFailed.class,
                "security.ed25519.invalid_signature");

        assertErr(signer.verify("addon.push",
                new Ed25519Signature("ed-2", "addon.push", sig.bytes()), msg),
                DomainError.AuthFailed.class,
                "security.ed25519.invalid_signature");
        assertErr(signer.sign("bad/domain", msg),
                DomainError.Validation.class, "security.ed25519.invalid_key");
    }

    @Test
    void rejectsCorruptAndNonEd25519EncodedKeys()
            throws GeneralSecurityException {
        KeyPair ed448 = genKeyPair("Ed448");
        assertErr(factory.loadPrivateKey(new byte[] {1, 2, 3}),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.loadPublicKey(new byte[] {1, 2, 3}),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.loadPrivateKey(ed448.getPrivate().getEncoded()),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.loadPublicKey(ed448.getPublic().getEncoded()),
                DomainError.Validation.class, "security.ed25519.invalid_key");
    }

    @Test
    void rejectsWrongCurveMismatchedKeysAndBadRotation()
            throws GeneralSecurityException {
        KeyPair ed1 = genKeyPair("Ed25519");
        KeyPair ed2 = genKeyPair("Ed25519");
        KeyPair ed448 = genKeyPair("Ed448");
        KeyPair ec = genKeyPair("EC");

        assertErr(factory.create("missing", ed1.getPrivate(),
                Map.of("ed-1", ed1.getPublic())),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.create("ed-1", ec.getPrivate(),
                Map.of("ed-1", ed1.getPublic())),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.create("ed-1", ed448.getPrivate(),
                Map.of("ed-1", ed448.getPublic())),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.create("ed-1", ed1.getPrivate(),
                Map.of("ed-1", ed1.getPublic(), "bad/id", ed2.getPublic())),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.create("ed-1", ed1.getPrivate(),
                Map.of("ed-1", ed1.getPublic(), "ec", ec.getPublic())),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.create("ed-1", ed1.getPrivate(),
                Map.of("ed-1", ed1.getPublic(), "e448", ed448.getPublic())),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(factory.create("ed-1", ed1.getPrivate(),
                Map.of("ed-1", ed2.getPublic())),
                DomainError.Validation.class, "security.ed25519.invalid_key");

        Ed25519Signer ok = factory.create("ed-1", ed1.getPrivate(),
                Map.of("ed-1", ed1.getPublic())).orElseThrow();
        assertErr(ok.rotateTo("ed-1", ed2.getPrivate(), ed2.getPublic()),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(ok.retirePublicKey("ed-1"),
                DomainError.Validation.class, "security.ed25519.invalid_key");
        assertErr(ok.retirePublicKey("unknown"),
                DomainError.Validation.class, "security.ed25519.invalid_key");
    }

    @Test
    void mapsJcaErrorsAndFramesCanonicalDomainTranscript()
            throws GeneralSecurityException {
        KeyPair kp = genKeyPair("Ed25519");
        assertErr(JdkEd25519Signer.createWithAlg("ed-1", kp.getPrivate(),
                Map.of("ed-1", kp.getPublic()), "NO_SUCH_ALG"),
                DomainError.Validation.class, "security.ed25519.invalid_key");

        JdkEd25519Signer valid = (JdkEd25519Signer) factory.create(
                "ed-1", kp.getPrivate(), Map.of("ed-1", kp.getPublic()))
                .orElseThrow();
        byte[] msg = new byte[] {7, 8};
        Ed25519Signature sig = valid.sign("d1", msg).orElseThrow();
        JdkEd25519Signer broken = valid.withAlgorithmForTest("NO_SUCH_ALG");
        assertErr(broken.sign("d1", msg), DomainError.Internal.class,
                "security.ed25519.invalid_signature");
        assertErr(broken.verify("d1", sig, msg), DomainError.AuthFailed.class,
                "security.ed25519.invalid_signature");

        byte[] tx = JdkEd25519Signer.transcript("d1", "k1", new byte[] {5, 6});
        assertThat(tx).startsWith(
                "meanders-ed25519-v1\0".getBytes(StandardCharsets.US_ASCII));
        assertThat(tx).containsSequence((byte) 0, (byte) 0, (byte) 0, (byte) 2,
                (byte) 'd', (byte) '1', (byte) 0, (byte) 0, (byte) 0, (byte) 2,
                (byte) 'k', (byte) '1', (byte) 5, (byte) 6);
    }

    private static KeyPair genKeyPair(String alg)
            throws GeneralSecurityException {
        return KeyPairGenerator.getInstance(alg).generateKeyPair();
    }

    private static void assertErr(Result<?> res,
            Class<? extends DomainError> type, String code) {
        assertThat(res.isErr()).isTrue();
        DomainError err = res.errorOption().orElseThrow();
        assertThat(err).isInstanceOf(type);
        assertThat(err.eventCode().value()).isEqualTo(code);
    }
}
