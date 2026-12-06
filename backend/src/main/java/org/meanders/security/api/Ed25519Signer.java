// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.api;

import java.security.PrivateKey;
import java.security.PublicKey;
import java.util.Map;
import java.util.Set;
import org.meanders.kernel.error.Result;

/** Native JDK 25 Ed25519 multi-key signer and verifier (zero HMAC). */
public interface Ed25519Signer {

    /** Spring-injectable factory for loading Ed25519 keys and signers. */
    interface Factory {
        Result<PrivateKey> loadPrivateKey(byte[] pkcs8Der);
        Result<PublicKey> loadPublicKey(byte[] x509Der);
        Result<Ed25519Signer> create(String activeKeyId,
                PrivateKey signingKey, Map<String, PublicKey> publicKeys);
    }

    String activeKeyId();
    Set<String> verificationKeyIds();
    Result<Ed25519Signature> sign(String domain, byte[] payload);
    Result<String> verify(
            String expectedDomain, Ed25519Signature signature, byte[] payload);
    Result<Ed25519Signer> rotateTo(
            String newKeyId, PrivateKey newPrivate, PublicKey newPublic);
    Result<Ed25519Signer> retirePublicKey(String keyId);
}
