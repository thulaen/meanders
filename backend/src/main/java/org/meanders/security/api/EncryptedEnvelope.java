// REQ: REQ-13-069
// REQ: REQ-28-001
package org.meanders.security.api;

import java.util.Arrays;
import java.util.Objects;

/** Immutable AES-256-GCM KEK/DEK encrypted envelope with key-ID header. */
public final class EncryptedEnvelope {

    public static final int VERSION = 1;
    public static final int IV_BYTES = 12;
    public static final int DEK_BYTES = 32;
    public static final int TAG_BYTES = 16;
    public static final int WRAPPED_DEK_BYTES = DEK_BYTES + TAG_BYTES;
    public record Header(int version, String kekId, String dekId) {
        public Header {
            Objects.requireNonNull(kekId, "kekId");
            Objects.requireNonNull(dekId, "dekId");
            if (version != VERSION || !SecretStore.isValidName(kekId)
                    || !SecretStore.isValidName(dekId)) {
                throw new IllegalArgumentException("Invalid envelope header");
            }
        }
    }
    public static final class SealedBlock {
        private final byte[] iv;
        private final byte[] ciphertext;
        public SealedBlock(byte[] iv, byte[] ciphertext) {
            Objects.requireNonNull(iv, "iv");
            Objects.requireNonNull(ciphertext, "ciphertext");
            if (iv.length != IV_BYTES || ciphertext.length < TAG_BYTES) {
                throw new IllegalArgumentException("Invalid sealed block");
            }
            this.iv = iv.clone();
            this.ciphertext = ciphertext.clone();
        }
        public byte[] iv() { return iv.clone(); }
        public byte[] ciphertext() { return ciphertext.clone(); }
        public int ciphertextLength() { return ciphertext.length; }
        @Override public boolean equals(Object o) {
            return o instanceof SealedBlock t && Arrays.equals(iv, t.iv)
                    && Arrays.equals(ciphertext, t.ciphertext);
        }
        @Override public int hashCode() {
            return Objects.hash(
                    Arrays.hashCode(iv), Arrays.hashCode(ciphertext));
        }
        @Override public String toString() {
            return "SealedBlock[bytes=" + ciphertext.length + "]";
        }
    }

    private final Header header;
    private final SealedBlock wrappedDek;
    private final SealedBlock payload;

    public EncryptedEnvelope(
            Header header, SealedBlock wrappedDek, SealedBlock payload) {
        this.header = Objects.requireNonNull(header, "header");
        this.wrappedDek = Objects.requireNonNull(wrappedDek, "wrappedDek");
        this.payload = Objects.requireNonNull(payload, "payload");
        if (wrappedDek.ciphertextLength() != WRAPPED_DEK_BYTES) {
            throw new IllegalArgumentException("Wrapped DEK must be 48 bytes");
        }
    }
    public Header header() { return header; }
    public int version() { return header.version(); }
    public String kekId() { return header.kekId(); }
    public String dekId() { return header.dekId(); }
    public byte[] dekIv() { return wrappedDek.iv(); }
    public byte[] wrappedDek() { return wrappedDek.ciphertext(); }
    public byte[] payloadIv() { return payload.iv(); }
    public byte[] ciphertext() { return payload.ciphertext(); }
    public EncryptedEnvelope withRewrappedDek(
            String newKekId, SealedBlock newWrappedDek) {
        return new EncryptedEnvelope(
                new Header(header.version(), newKekId, header.dekId()),
                newWrappedDek, payload);
    }
    @Override public boolean equals(Object o) {
        return o instanceof EncryptedEnvelope t && header.equals(t.header)
                && wrappedDek.equals(t.wrappedDek)
                && payload.equals(t.payload);
    }
    @Override public int hashCode() {
        return Objects.hash(header, wrappedDek, payload);
    }
    @Override public String toString() {
        return "EncryptedEnvelope[v=" + header.version() + ",kekId="
                + header.kekId() + ",dekId=" + header.dekId()
                + ",bytes=" + payload.ciphertextLength() + "]";
    }
}
