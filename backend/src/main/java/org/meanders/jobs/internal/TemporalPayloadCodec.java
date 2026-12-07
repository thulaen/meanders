// REQ: REQ-26-017
// REQ: REQ-32-004
package org.meanders.jobs.internal;

import com.google.protobuf.ByteString;
import io.temporal.api.common.v1.Payload;
import io.temporal.common.converter.DataConverterException;
import io.temporal.payload.codec.PayloadCodec;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.function.Supplier;
import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import org.meanders.security.api.RandomBytes;
import org.meanders.security.api.RedactedSecret;

/**
 * AES-256-GCM Temporal PayloadCodec (Gap 250). Each
 * payload is encrypted with the active key id; the key
 * id and nonce ride in metadata so rotation and
 * rollback keep old payloads readable. Failures raise
 * DataConverterException with fixed redacted messages
 * that never carry payload bytes.
 */
public final class TemporalPayloadCodec
        implements PayloadCodec {

    /** Looks up a 32-byte AES key by key id. */
    @FunctionalInterface
    public interface KeyProvider {
        Optional<RedactedSecret> find(String keyId);
    }

    static final String TRANSFORM = "AES/GCM/NoPadding";

    static final String MARKER_KEY = "meanders-codec";
    static final String MARKER_VALUE = "encrypted-v1";
    static final String KEY_ID_KEY = "meanders-key-id";
    static final String NONCE_KEY = "meanders-nonce";

    private static final String UNKNOWN_KEY_MSG =
            "Payload key is unknown or retired";
    private static final String ENCRYPT_MSG =
            "Payload encryption failed";
    private static final String DECRYPT_MSG =
            "Payload decryption failed";
    private static final String FORMAT_MSG =
            "Payload is not a meanders envelope";
    private static final int KEY_BYTES = 32;
    private static final int NONCE_BYTES = 12;
    private static final int GCM_TAG_BITS = 128;
    private static final byte[] AAD_PREFIX =
            "meanders.jobs.payload.v1:".getBytes(
                    StandardCharsets.US_ASCII);

    private final KeyProvider keys;
    private final Supplier<String> activeKeyId;
    private final RandomBytes random;
    private final String transform;

    /** Creates a codec using the default JCA transform. */
    public TemporalPayloadCodec(KeyProvider keys,
            Supplier<String> activeKeyId, RandomBytes random) {
        this(keys, activeKeyId, random, TRANSFORM);
    }

    TemporalPayloadCodec(KeyProvider keys,
            Supplier<String> activeKeyId, RandomBytes random,
            String transform) {
        this.keys = Objects.requireNonNull(keys, "keys");
        this.activeKeyId = Objects.requireNonNull(
                activeKeyId, "activeKeyId");
        this.random =
                Objects.requireNonNull(random, "random");
        this.transform = Objects.requireNonNull(
                transform, "transform");
    }

    @Override
    public List<Payload> encode(List<Payload> payloads) {
        Objects.requireNonNull(payloads, "payloads");
        List<Payload> out =
                new ArrayList<>(payloads.size());
        for (Payload payload : payloads) {
            out.add(encodeOne(payload));
        }
        return List.copyOf(out);
    }

    @Override
    public List<Payload> decode(List<Payload> payloads) {
        Objects.requireNonNull(payloads, "payloads");
        List<Payload> out =
                new ArrayList<>(payloads.size());
        for (Payload payload : payloads) {
            out.add(decodeOne(payload));
        }
        return List.copyOf(out);
    }

    private Payload encodeOne(Payload input) {
        Objects.requireNonNull(input, "payload");
        String keyId = Objects.requireNonNull(
                activeKeyId.get(), "activeKeyId");
        if (keyId.isBlank()) {
            throw convert(FORMAT_MSG);
        }
        byte[] key = keyBytes(keyId);
        byte[] nonce = random.nextBytes(NONCE_BYTES);
        if (nonce.length != NONCE_BYTES) {
            RedactedSecret.clear(key);
            throw convert(FORMAT_MSG);
        }
        try {
            byte[] cipher = gcm(Cipher.ENCRYPT_MODE, key,
                    nonce, aad(keyId),
                    input.getData().toByteArray());
            return envelope(input, keyId, nonce, cipher);
        } catch (GeneralSecurityException ex) {
            throw convert(ENCRYPT_MSG);
        } finally {
            RedactedSecret.clear(key);
        }
    }

    private Payload decodeOne(Payload input) {
        Objects.requireNonNull(input, "payload");
        Map<String, ByteString> meta = input.getMetadataMap();
        ByteString marker = meta.get(MARKER_KEY);
        if (marker == null
                || !MARKER_VALUE.equals(marker.toStringUtf8())) {
            throw convert(FORMAT_MSG);
        }
        ByteString id = meta.get(KEY_ID_KEY);
        ByteString nonceHolder = meta.get(NONCE_KEY);
        if (id == null || nonceHolder == null) {
            throw convert(FORMAT_MSG);
        }
        String keyId = id.toStringUtf8();
        byte[] key = keyBytes(keyId);
        byte[] nonce = nonceHolder.toByteArray();
        if (nonce.length != NONCE_BYTES) {
            RedactedSecret.clear(key);
            throw convert(FORMAT_MSG);
        }
        try {
            byte[] plain = gcm(Cipher.DECRYPT_MODE, key,
                    nonce, aad(keyId),
                    input.getData().toByteArray());
            return uncovered(meta, plain);
        } catch (GeneralSecurityException ex) {
            throw convert(DECRYPT_MSG);
        } finally {
            RedactedSecret.clear(key);
        }
    }

    private byte[] keyBytes(String keyId) {
        Optional<RedactedSecret> found = keys.find(keyId);
        if (found.isEmpty()) {
            throw convert(UNKNOWN_KEY_MSG);
        }
        byte[] raw = found.get().copyBytes();
        if (raw.length != KEY_BYTES) {
            RedactedSecret.clear(raw);
            throw convert(UNKNOWN_KEY_MSG);
        }
        return raw;
    }

    private byte[] gcm(int mode, byte[] key, byte[] nonce,
            byte[] aad, byte[] input)
            throws GeneralSecurityException {
        Cipher cipher = Cipher.getInstance(transform);
        cipher.init(mode, new SecretKeySpec(key, "AES"),
                new GCMParameterSpec(GCM_TAG_BITS, nonce));
        cipher.updateAAD(aad);
        return cipher.doFinal(input);
    }

    private static byte[] aad(String keyId) {
        byte[] id = keyId.getBytes(StandardCharsets.UTF_8);
        byte[] out = new byte[AAD_PREFIX.length + id.length];
        System.arraycopy(AAD_PREFIX, 0, out, 0,
                AAD_PREFIX.length);
        System.arraycopy(id, 0, out, AAD_PREFIX.length,
                id.length);
        return out;
    }

    private static Payload envelope(Payload input,
            String keyId, byte[] nonce, byte[] cipher) {
        Map<String, ByteString> meta =
                new HashMap<>(input.getMetadataMap());
        meta.put(MARKER_KEY, text(MARKER_VALUE));
        meta.put(KEY_ID_KEY, text(keyId));
        meta.put(NONCE_KEY, raw(nonce));
        return Payload.newBuilder().putAllMetadata(meta)
                .setData(ByteString.copyFrom(cipher)).build();
    }

    private static Payload uncovered(
            Map<String, ByteString> meta, byte[] plain) {
        Map<String, ByteString> rest = new HashMap<>(meta);
        rest.remove(MARKER_KEY);
        rest.remove(KEY_ID_KEY);
        rest.remove(NONCE_KEY);
        return Payload.newBuilder().putAllMetadata(rest)
                .setData(ByteString.copyFrom(plain)).build();
    }

    private static ByteString text(String value) {
        return ByteString.copyFromUtf8(value);
    }

    private static ByteString raw(byte[] bytes) {
        return ByteString.copyFrom(bytes);
    }

    private static DataConverterException convert(
            String message) {
        return new DataConverterException(message);
    }
}
