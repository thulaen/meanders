// REQ: REQ-13-069
// REQ: REQ-28-001
package org.meanders.security.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;
import javax.crypto.KeyGenerator;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.*;
import org.meanders.security.api.EncryptedEnvelope.Header;
import org.meanders.security.api.EncryptedEnvelope.SealedBlock;

/** Tests for AesGcmEnvelopeCipher: AES-256-GCM, AAD, IVs, KEK rotation. */
class AesGcmEnvelopeCipherTest {

    private final AesGcmEnvelopeCipher.Factory factory =
            new AesGcmEnvelopeCipher.Factory();

    @Test
    void encryptsDecryptsRotatesKekAndPreservesPayloadCiphertext()
            throws GeneralSecurityException {
        KeyRing ring1 = KeyRing.create("kek-v1", Map.of("kek-v1", genAes256()))
                .orElseThrow();
        EnvelopeCipher c1 = factory.create(ring1);
        byte[] pt = "oauth-refresh-token-canary".getBytes(
                StandardCharsets.UTF_8);
        byte[] aad = "site:1:google-oauth".getBytes(StandardCharsets.UTF_8);

        EncryptedEnvelope env1 = c1.encrypt(pt, aad).orElseThrow();
        EncryptedEnvelope env2 = c1.encrypt(pt, aad).orElseThrow();
        assertThat(env1.kekId()).isEqualTo("kek-v1");
        assertThat(env1.dekId()).isNotEqualTo(env2.dekId());
        assertThat(env1.dekIv()).isNotEqualTo(env2.dekIv());
        assertThat(env1.payloadIv()).isNotEqualTo(env2.payloadIv());
        assertThat(env1.ciphertext()).isNotEqualTo(env2.ciphertext());
        assertThat(c1.decrypt(env1, aad).orElseThrow()).isEqualTo(pt);
        byte[] empty = new byte[0];
        assertThat(c1.decrypt(c1.encrypt(empty, empty).orElseThrow(), empty)
                .orElseThrow()).isEmpty();

        KeyRing ring2 = ring1.rotateTo("kek-v2", genAes256()).orElseThrow();
        EnvelopeCipher c2 = c1.withKeyRing(ring2);
        assertThat(c2.keyRing().activeKeyId()).isEqualTo("kek-v2");
        assertThat(c2.decrypt(env1, aad).orElseThrow()).isEqualTo(pt);
        EncryptedEnvelope rewrapped = c2.rewrapDek(env1, aad).orElseThrow();
        assertThat(rewrapped.kekId()).isEqualTo("kek-v2");
        assertThat(rewrapped.dekId()).isEqualTo(env1.dekId());
        assertThat(rewrapped.dekIv()).isNotEqualTo(env1.dekIv());
        assertThat(rewrapped.payloadIv()).isEqualTo(env1.payloadIv());
        assertThat(rewrapped.ciphertext()).isEqualTo(env1.ciphertext());
        assertThat(c2.decrypt(rewrapped, aad).orElseThrow()).isEqualTo(pt);
        EnvelopeCipher c3 =
                c2.withKeyRing(ring2.retire("kek-v1").orElseThrow());
        assertThat(c3.decrypt(rewrapped, aad).orElseThrow()).isEqualTo(pt);
        assertErr(c3.decrypt(env1, aad), DomainError.AuthFailed.class,
                "security.envelope.unknown_key");
        assertErr(c3.rewrapDek(env1, aad), DomainError.AuthFailed.class,
                "security.envelope.unknown_key");
    }

    @Test
    void rejectsTamperedCiphertextWrappedDekIvHeaderAndAad()
            throws GeneralSecurityException {
        KeyRing ring = KeyRing.create("kek-1", Map.of("kek-1", genAes256()))
                .orElseThrow();
        EnvelopeCipher cipher = factory.create(ring);
        byte[] pt = "secret-payload".getBytes(StandardCharsets.UTF_8);
        byte[] aad = "aad-1".getBytes(StandardCharsets.UTF_8);
        EncryptedEnvelope env = cipher.encrypt(pt, aad).orElseThrow();

        assertErr(cipher.decrypt(env, "aad-2".getBytes(StandardCharsets.UTF_8)),
                DomainError.AuthFailed.class,
                "security.envelope.decrypt_failed");
        assertErr(cipher.rewrapDek(env, "aad-2".getBytes(
                StandardCharsets.UTF_8)), DomainError.AuthFailed.class,
                "security.envelope.decrypt_failed");

        byte[] badCt = env.ciphertext();
        badCt[0] ^= 0x01;
        EncryptedEnvelope tamCt = new EncryptedEnvelope(env.header(),
                new SealedBlock(env.dekIv(), env.wrappedDek()),
                new SealedBlock(env.payloadIv(), badCt));
        assertErr(cipher.decrypt(tamCt, aad), DomainError.AuthFailed.class,
                "security.envelope.decrypt_failed");

        byte[] badWdek = env.wrappedDek();
        badWdek[0] ^= 0x01;
        EncryptedEnvelope tamDek = new EncryptedEnvelope(env.header(),
                new SealedBlock(env.dekIv(), badWdek),
                new SealedBlock(env.payloadIv(), env.ciphertext()));
        assertErr(cipher.decrypt(tamDek, aad), DomainError.AuthFailed.class,
                "security.envelope.decrypt_failed");

        EncryptedEnvelope swappedDekId = new EncryptedEnvelope(
                new Header(1, env.kekId(), "other-dek"),
                new SealedBlock(env.dekIv(), env.wrappedDek()),
                new SealedBlock(env.payloadIv(), env.ciphertext()));
        assertErr(cipher.decrypt(swappedDekId, aad),
                DomainError.AuthFailed.class,
                "security.envelope.decrypt_failed");
    }

    @Test
    void handlesBadRngLengthsZeroizesDekAndMapsCryptoFailures()
            throws GeneralSecurityException {
        KeyRing ring = KeyRing.create("kek-1", Map.of("kek-1", genAes256()))
                .orElseThrow();
        byte[] dekBuf = new byte[32];
        Arrays.fill(dekBuf, (byte) 7);
        SecureRandom sr = new SecureRandom();
        EnvelopeCipher zeroCheck = factory.create(ring, len -> {
            if (len == 32) { return dekBuf; }
            return RandomBytes.from(sr).nextBytes(len);
        });
        assertThat(zeroCheck.encrypt(new byte[] {1, 2}, new byte[0]).isOk())
                .isTrue();
        assertThat(dekBuf).containsOnly((byte) 0);

        for (int badCall = 0; badCall < 4; badCall++) {
            int target = badCall;
            AtomicInteger n = new AtomicInteger();
            EnvelopeCipher badRng = factory.create(ring, len ->
                    n.getAndIncrement() == target ? new byte[1]
                            : RandomBytes.from(sr).nextBytes(len));
            assertErr(badRng.encrypt(new byte[] {1}, new byte[0]),
                    DomainError.Internal.class,
                    "security.envelope.crypto_failed");
        }

        EncryptedEnvelope valid = factory.create(ring)
                .encrypt(new byte[] {1}, new byte[0]).orElseThrow();
        EnvelopeCipher badRewrapIv = factory.create(ring, len -> new byte[4]);
        assertErr(badRewrapIv.rewrapDek(valid, new byte[0]),
                DomainError.Internal.class, "security.envelope.crypto_failed");

        AesGcmEnvelopeCipher badAlg = new AesGcmEnvelopeCipher(
                ring, RandomBytes.from(sr), "NO_SUCH/GCM/NoPadding");
        assertErr(badAlg.encrypt(new byte[] {1}, new byte[0]),
                DomainError.Internal.class, "security.envelope.crypto_failed");
    }

    @Test
    void framesCanonicalLengthPrefixedAadBytesDeterministically() {
        byte[] dAad = AesGcmEnvelopeCipher.dekAad(
                1, "k1", "d1", new byte[] {9, 8});
        byte[] pAad = AesGcmEnvelopeCipher.payloadAad(
                1, "d1", new byte[] {9, 8});
        assertThat(dAad).startsWith(
                "meanders.dek.v".getBytes(StandardCharsets.US_ASCII));
        assertThat(dAad).containsSequence((byte) 1, (byte) 0, (byte) 0,
                (byte) 0, (byte) 2, (byte) 'k', (byte) '1', (byte) 0, (byte) 0,
                (byte) 0, (byte) 2, (byte) 'd', (byte) '1', (byte) 0, (byte) 0,
                (byte) 0, (byte) 2, (byte) 9, (byte) 8);
        assertThat(pAad).startsWith(
                "meanders.payload.v".getBytes(StandardCharsets.US_ASCII));
        assertThat(pAad).containsSequence((byte) 1, (byte) 0, (byte) 0,
                (byte) 0, (byte) 2, (byte) 'd', (byte) '1', (byte) 0, (byte) 0,
                (byte) 0, (byte) 2, (byte) 9, (byte) 8);
    }

    private static RedactedSecret genAes256() throws GeneralSecurityException {
        KeyGenerator kg = KeyGenerator.getInstance("AES");
        kg.init(256);
        return RedactedSecret.ofBytes(kg.generateKey().getEncoded());
    }

    private static void assertErr(Result<?> res,
            Class<? extends DomainError> type, String code) {
        assertThat(res.isErr()).isTrue();
        DomainError err = res.errorOption().orElseThrow();
        assertThat(err).isInstanceOf(type);
        assertThat(err.eventCode().value()).isEqualTo(code);
    }
}
