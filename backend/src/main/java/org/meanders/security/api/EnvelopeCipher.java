// REQ: REQ-13-069
// REQ: REQ-28-001
package org.meanders.security.api;

import org.meanders.kernel.error.Result;

/** AES-256-GCM KEK/DEK envelope cipher with zero-relogin KEK rotation. */
public interface EnvelopeCipher {
    /** Spring-injectable factory creating ciphers for a KeyRing. */
    interface Factory {
        EnvelopeCipher create(KeyRing keyRing);
        EnvelopeCipher create(KeyRing keyRing, RandomBytes randomBytes);
    }
    KeyRing keyRing();
    EnvelopeCipher withKeyRing(KeyRing updated);
    Result<EncryptedEnvelope> encrypt(byte[] plaintext, byte[] aad);
    Result<byte[]> decrypt(EncryptedEnvelope envelope, byte[] aad);
    Result<EncryptedEnvelope> rewrapDek(EncryptedEnvelope envelope, byte[] aad);
}
