// REQ: REQ-13-069
// REQ: REQ-28-001
package org.meanders.security.internal;

import static org.meanders.security.api.EncryptedEnvelope.DEK_BYTES;
import static org.meanders.security.api.EncryptedEnvelope.IV_BYTES;
import static org.meanders.security.api.EncryptedEnvelope.VERSION;

import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.*;
import javax.crypto.Cipher;
import javax.crypto.spec.*;
import org.meanders.kernel.error.*;
import org.meanders.security.api.*;
import org.meanders.security.api.EncryptedEnvelope.Header;
import org.meanders.security.api.EncryptedEnvelope.SealedBlock;
import org.springframework.stereotype.Component;

/** AES-256-GCM KEK/DEK envelope cipher implementation (Gap 184). */
public final class AesGcmEnvelopeCipher implements EnvelopeCipher {

    static final String DEFAULT_TRANSFORM = "AES/GCM/NoPadding";
    private static final int GCM_TAG_BITS = 128;
    private static final int DEK_ID_BYTES = 16;
    private static final ErrorCode UNKNOWN_KEY =
            ErrorCode.of("security.envelope.unknown_key");
    private static final ErrorCode DECRYPT_FAILED =
            ErrorCode.of("security.envelope.decrypt_failed");
    private static final ErrorCode CRYPTO_FAILED =
            ErrorCode.of("security.envelope.crypto_failed");
    private final KeyRing keyRing;
    private final RandomBytes randomBytes;
    private final String transform;
    @Component
    public static final class Factory implements EnvelopeCipher.Factory {
        private final RandomBytes defaultRandom =
                RandomBytes.from(new SecureRandom());
        @Override public EnvelopeCipher create(KeyRing ring) {
            return create(ring, defaultRandom);
        }
        @Override public EnvelopeCipher create(
                KeyRing ring, RandomBytes random) {
            return new AesGcmEnvelopeCipher(ring, random, DEFAULT_TRANSFORM);
        }
    }
    AesGcmEnvelopeCipher(
            KeyRing keyRing, RandomBytes randomBytes, String transform) {
        this.keyRing = Objects.requireNonNull(keyRing, "keyRing");
        this.randomBytes = Objects.requireNonNull(randomBytes, "randomBytes");
        this.transform = Objects.requireNonNull(transform, "transform");
    }
    @Override public KeyRing keyRing() { return keyRing; }
    @Override public EnvelopeCipher withKeyRing(KeyRing updated) {
        return new AesGcmEnvelopeCipher(updated, randomBytes, transform);
    }

    @Override public Result<EncryptedEnvelope> encrypt(
            byte[] plaintext, byte[] aad) {
        Objects.requireNonNull(plaintext, "plaintext");
        Objects.requireNonNull(aad, "aad");
        String kekId = keyRing.activeKeyId();
        byte[] kek = keyRing.find(kekId).orElseThrow().copyBytes();
        byte[] dek = randomBytes.nextBytes(DEK_BYTES);
        Result<EncryptedEnvelope> res = seal(kekId, kek, dek, plaintext, aad);
        RedactedSecret.clear(kek);
        RedactedSecret.clear(dek);
        return res;
    }
    private Result<EncryptedEnvelope> seal(String kekId, byte[] kek,
            byte[] dek, byte[] plaintext, byte[] aad) {
        byte[] dekIv = randomBytes.nextBytes(IV_BYTES);
        byte[] payloadIv = randomBytes.nextBytes(IV_BYTES);
        byte[] dekIdRaw = randomBytes.nextBytes(DEK_ID_BYTES);
        if (dek.length != DEK_BYTES || dekIv.length != IV_BYTES
                || payloadIv.length != IV_BYTES
                || dekIdRaw.length != DEK_ID_BYTES) {
            return Result.err(new DomainError.Internal(
                    CRYPTO_FAILED, "Random generator returned invalid length"));
        }
        String dekId = HexFormat.of().formatHex(dekIdRaw);
        return gcmEncrypt(kek, dekIv, dekAad(VERSION, kekId, dekId, aad), dek)
                .flatMap(w -> gcmEncrypt(dek, payloadIv,
                        payloadAad(VERSION, dekId, aad), plaintext)
                        .map(ct -> new EncryptedEnvelope(
                                new Header(VERSION, kekId, dekId),
                                new SealedBlock(dekIv, w),
                                new SealedBlock(payloadIv, ct))));
    }
    @Override public Result<byte[]> decrypt(EncryptedEnvelope env, byte[] aad) {
        Objects.requireNonNull(env, "envelope");
        Objects.requireNonNull(aad, "aad");
        return unwrapDek(env, aad).flatMap(dek -> {
            Result<byte[]> res = gcmDecrypt(dek, env.payloadIv(),
                    payloadAad(env.version(), env.dekId(), aad),
                    env.ciphertext());
            RedactedSecret.clear(dek);
            return res;
        });
    }
    @Override public Result<EncryptedEnvelope> rewrapDek(
            EncryptedEnvelope env, byte[] aad) {
        Objects.requireNonNull(env, "envelope");
        Objects.requireNonNull(aad, "aad");
        return unwrapDek(env, aad).flatMap(dek -> {
            String newKekId = keyRing.activeKeyId();
            byte[] newKek = keyRing.find(newKekId).orElseThrow().copyBytes();
            Result<EncryptedEnvelope> res =
                    rewrap(env, newKekId, newKek, dek, aad);
            RedactedSecret.clear(dek);
            RedactedSecret.clear(newKek);
            return res;
        });
    }
    private Result<EncryptedEnvelope> rewrap(EncryptedEnvelope env,
            String newKekId, byte[] newKek, byte[] dek, byte[] aad) {
        byte[] newIv = randomBytes.nextBytes(IV_BYTES);
        if (newIv.length != IV_BYTES) {
            return Result.err(new DomainError.Internal(
                    CRYPTO_FAILED, "Random generator returned bad IV"));
        }
        return gcmEncrypt(newKek, newIv,
                dekAad(env.version(), newKekId, env.dekId(), aad), dek)
                .map(w -> env.withRewrappedDek(
                        newKekId, new SealedBlock(newIv, w)));
    }
    private Result<byte[]> unwrapDek(EncryptedEnvelope env, byte[] aad) {
        Optional<RedactedSecret> opt = keyRing.find(env.kekId());
        if (opt.isEmpty()) {
            return Result.err(new DomainError.AuthFailed(
                    UNKNOWN_KEY, "Envelope KEK id is unknown"));
        }
        byte[] kek = opt.get().copyBytes();
        Result<byte[]> res = gcmDecrypt(kek, env.dekIv(),
                dekAad(env.version(), env.kekId(), env.dekId(), aad),
                env.wrappedDek());
        RedactedSecret.clear(kek);
        return res;
    }

    private Result<byte[]> gcmEncrypt(
            byte[] key, byte[] iv, byte[] aad, byte[] input) {
        try {
            return Result.ok(gcm(Cipher.ENCRYPT_MODE, key, iv, aad, input));
        } catch (GeneralSecurityException e) {
            return Result.err(new DomainError.Internal(
                    CRYPTO_FAILED, "Envelope encryption failed"));
        }
    }
    private Result<byte[]> gcmDecrypt(
            byte[] key, byte[] iv, byte[] aad, byte[] input) {
        try {
            return Result.ok(gcm(Cipher.DECRYPT_MODE, key, iv, aad, input));
        } catch (GeneralSecurityException e) {
            return Result.err(new DomainError.AuthFailed(
                    DECRYPT_FAILED, "Envelope authentication failed"));
        }
    }
    private byte[] gcm(int mode, byte[] key, byte[] iv,
            byte[] aad, byte[] input) throws GeneralSecurityException {
        Cipher c = Cipher.getInstance(transform);
        c.init(mode, new SecretKeySpec(key, "AES"),
                new GCMParameterSpec(GCM_TAG_BITS, iv));
        c.updateAAD(aad);
        return c.doFinal(input);
    }
    static byte[] dekAad(
            int version, String kekId, String dekId, byte[] aad) {
        return frame("meanders.dek.v", version,
                kekId.getBytes(StandardCharsets.UTF_8),
                dekId.getBytes(StandardCharsets.UTF_8), aad);
    }
    static byte[] payloadAad(int version, String dekId, byte[] aad) {
        return frame("meanders.payload.v", version,
                dekId.getBytes(StandardCharsets.UTF_8), aad);
    }
    private static byte[] frame(String prefix, int version, byte[]... parts) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        out.writeBytes(prefix.getBytes(StandardCharsets.US_ASCII));
        out.write(version);
        for (byte[] part : parts) {
            out.writeBytes(ByteBuffer.allocate(4).putInt(part.length).array());
            out.writeBytes(part);
        }
        return out.toByteArray();
    }
}
