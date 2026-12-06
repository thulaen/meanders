// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.internal;

import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.interfaces.EdECPrivateKey;
import java.security.interfaces.EdECPublicKey;
import java.security.spec.*;
import java.util.*;
import org.meanders.kernel.error.*;
import org.meanders.security.api.*;
import org.springframework.stereotype.Component;

/** Native JDK 25 Ed25519 multi-key signer implementation (zero HMAC). */
public final class JdkEd25519Signer implements Ed25519Signer {

    static final String ED25519 = "Ed25519";
    private static final String ED25519_NAME =
            NamedParameterSpec.ED25519.getName();
    private static final byte[] PROBE =
            "ed25519-self-check".getBytes(StandardCharsets.US_ASCII);
    private static final ErrorCode INVALID_KEY =
            ErrorCode.of("security.ed25519.invalid_key");
    private static final ErrorCode INVALID_SIG =
            ErrorCode.of("security.ed25519.invalid_signature");
    private static final ErrorCode UNKNOWN_KEY =
            ErrorCode.of("security.ed25519.unknown_key");
    private static final ErrorCode DOMAIN_MISMATCH =
            ErrorCode.of("security.ed25519.domain_mismatch");

    private final String activeKeyId;
    private final PrivateKey signingKey;
    private final Map<String, PublicKey> publicKeys;
    private final String algorithm;

    @Component
    public static final class Factory implements Ed25519Signer.Factory {
        @Override public Result<PrivateKey> loadPrivateKey(byte[] pkcs8Der) {
            Objects.requireNonNull(pkcs8Der, "pkcs8Der");
            try {
                return Result.ok(KeyFactory.getInstance(ED25519)
                        .generatePrivate(new PKCS8EncodedKeySpec(pkcs8Der)));
            } catch (GeneralSecurityException e) {
                return errVal("Invalid Ed25519 PKCS#8 private key");
            }
        }

        @Override public Result<PublicKey> loadPublicKey(byte[] x509Der) {
            Objects.requireNonNull(x509Der, "x509Der");
            try {
                return Result.ok(KeyFactory.getInstance(ED25519)
                        .generatePublic(new X509EncodedKeySpec(x509Der)));
            } catch (GeneralSecurityException e) {
                return errVal("Invalid Ed25519 X.509 public key");
            }
        }

        @Override public Result<Ed25519Signer> create(String activeKeyId,
                PrivateKey signingKey, Map<String, PublicKey> publicKeys) {
            return createWithAlg(activeKeyId, signingKey, publicKeys, ED25519);
        }
    }

    private JdkEd25519Signer(String activeKeyId, PrivateKey signingKey,
            Map<String, PublicKey> publicKeys, String algorithm) {
        this.activeKeyId = activeKeyId;
        this.signingKey = signingKey;
        this.publicKeys = Map.copyOf(publicKeys);
        this.algorithm = algorithm;
    }

    static Result<Ed25519Signer> createWithAlg(String activeKeyId,
            PrivateKey signingKey, Map<String, PublicKey> publicKeys,
            String algorithm) {
        Objects.requireNonNull(activeKeyId, "activeKeyId");
        Objects.requireNonNull(signingKey, "signingKey");
        Map<String, PublicKey> copy =
                Map.copyOf(Objects.requireNonNull(publicKeys, "publicKeys"));
        if (!isEd25519(signingKey) || !copy.containsKey(activeKeyId)) {
            return errVal("Active Ed25519 key id or private key invalid");
        }
        for (var e : copy.entrySet()) {
            if (!SecretStore.isValidName(e.getKey())
                    || !isEd25519(e.getValue())) {
                return errVal("Public key ring has invalid Ed25519 entry");
            }
        }
        if (!keyPairMatches(signingKey, copy.get(activeKeyId), algorithm)) {
            return errVal("Active Ed25519 private and public keys mismatch");
        }
        return Result.ok(new JdkEd25519Signer(
                activeKeyId, signingKey, copy, algorithm));
    }

    @Override public Result<Ed25519Signer> rotateTo(
            String newKeyId, PrivateKey newPrivate, PublicKey newPublic) {
        Objects.requireNonNull(newKeyId, "newKeyId");
        Objects.requireNonNull(newPrivate, "newPrivate");
        Objects.requireNonNull(newPublic, "newPublic");
        if (publicKeys.containsKey(newKeyId)) {
            return errVal("Rotated Ed25519 key id already exists");
        }
        Map<String, PublicKey> next = new HashMap<>(publicKeys);
        next.put(newKeyId, newPublic);
        return createWithAlg(newKeyId, newPrivate, next, algorithm);
    }

    @Override public Result<Ed25519Signer> retirePublicKey(String keyId) {
        Objects.requireNonNull(keyId, "keyId");
        if (activeKeyId.equals(keyId) || !publicKeys.containsKey(keyId)) {
            return errVal("Cannot retire active or unknown Ed25519 key");
        }
        Map<String, PublicKey> next = new HashMap<>(publicKeys);
        next.remove(keyId);
        return Result.ok(new JdkEd25519Signer(
                activeKeyId, signingKey, next, algorithm));
    }

    @Override public Result<Ed25519Signature> sign(
            String domain, byte[] payload) {
        Objects.requireNonNull(domain, "domain");
        Objects.requireNonNull(payload, "payload");
        if (!Ed25519Signature.isValidDomain(domain)) {
            return errVal("Signing domain is invalid");
        }
        try {
            Signature sig = Signature.getInstance(algorithm);
            sig.initSign(signingKey);
            sig.update(transcript(domain, activeKeyId, payload));
            return Result.ok(new Ed25519Signature(
                    activeKeyId, domain, sig.sign()));
        } catch (GeneralSecurityException e) {
            return Result.err(new DomainError.Internal(
                    INVALID_SIG, "Ed25519 signing failed"));
        }
    }

    @Override public Result<String> verify(
            String expectedDomain, Ed25519Signature signature, byte[] payload) {
        Objects.requireNonNull(expectedDomain, "expectedDomain");
        Objects.requireNonNull(signature, "signature");
        Objects.requireNonNull(payload, "payload");
        if (!expectedDomain.equals(signature.domain())) {
            return Result.err(new DomainError.AuthFailed(
                    DOMAIN_MISMATCH, "Signature domain does not match"));
        }
        PublicKey pub = publicKeys.get(signature.keyId());
        if (pub == null) {
            return Result.err(new DomainError.AuthFailed(
                    UNKNOWN_KEY, "Verification key id is unknown"));
        }
        return verifyWithKey(pub, signature, payload);
    }

    private Result<String> verifyWithKey(
            PublicKey pub, Ed25519Signature signature, byte[] payload) {
        try {
            Signature sig = Signature.getInstance(algorithm);
            sig.initVerify(pub);
            sig.update(transcript(
                    signature.domain(), signature.keyId(), payload));
            return sig.verify(signature.bytes())
                    ? Result.ok(signature.keyId())
                    : Result.err(new DomainError.AuthFailed(
                            INVALID_SIG, "Ed25519 signature invalid"));
        } catch (GeneralSecurityException e) {
            return Result.err(new DomainError.AuthFailed(
                    INVALID_SIG, "Ed25519 signature verification failed"));
        }
    }

    @Override public String activeKeyId() { return activeKeyId; }
    @Override public Set<String> verificationKeyIds() {
        return publicKeys.keySet();
    }

    JdkEd25519Signer withAlgorithmForTest(String testAlg) {
        return new JdkEd25519Signer(
                activeKeyId, signingKey, publicKeys, testAlg);
    }

    static byte[] transcript(String domain, String keyId, byte[] payload) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        out.writeBytes(
                "meanders-ed25519-v1\0".getBytes(StandardCharsets.US_ASCII));
        writePrefixed(out, domain.getBytes(StandardCharsets.UTF_8));
        writePrefixed(out, keyId.getBytes(StandardCharsets.UTF_8));
        out.writeBytes(payload);
        return out.toByteArray();
    }

    private static void writePrefixed(ByteArrayOutputStream out, byte[] part) {
        out.writeBytes(ByteBuffer.allocate(4).putInt(part.length).array());
        out.writeBytes(part);
    }

    private static boolean isEd25519(PrivateKey key) {
        return key instanceof EdECPrivateKey ed
                && ED25519_NAME.equals(ed.getParams().getName());
    }

    private static boolean isEd25519(PublicKey key) {
        return key instanceof EdECPublicKey ed
                && ED25519_NAME.equals(ed.getParams().getName());
    }

    private static boolean keyPairMatches(
            PrivateKey priv, PublicKey pub, String alg) {
        try {
            Signature signer = Signature.getInstance(alg);
            signer.initSign(priv);
            signer.update(PROBE);
            byte[] sig = signer.sign();
            Signature verifier = Signature.getInstance(alg);
            verifier.initVerify(pub);
            verifier.update(PROBE);
            return verifier.verify(sig);
        } catch (GeneralSecurityException e) { return false; }
    }

    private static <T> Result<T> errVal(String msg) {
        return Result.err(new DomainError.Validation(INVALID_KEY, msg));
    }
}
