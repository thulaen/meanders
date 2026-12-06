// REQ: REQ-13-020
// REQ: REQ-28-001
package org.meanders.security.internal;

import java.security.*;
import java.time.Clock;
import java.util.*;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;
import org.meanders.kernel.error.*;
import org.meanders.security.api.*;
import org.meanders.security.api.OwnerAuthModels.PasswordHash;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

/** Default owner PBKDF2-HMAC-SHA256 password and RFC 6238 TOTP service. */
@Component
public final class DefaultOwnerAuthService implements OwnerAuthService {

    static final String PBKDF2_ALG = "PBKDF2WithHmacSHA256";
    static final int DEFAULT_ITERATIONS = 210_000;
    static final int MIN_PASSWORD_LEN = 12;
    static final int MAX_PASSWORD_LEN = 128;
    private final RandomBytes randomBytes;
    private final Rfc6238Totp totp;
    private final int iterations;
    private final String kdfAlg;

    @Autowired
    public DefaultOwnerAuthService(Clock clock) {
        this(clock, RandomBytes.from(new SecureRandom()),
                DEFAULT_ITERATIONS, PBKDF2_ALG, "HmacSHA1");
    }

    private DefaultOwnerAuthService(Clock clock, RandomBytes randomBytes,
            int iterations, String kdfAlg, String totpAlg) {
        this.randomBytes = Objects.requireNonNull(randomBytes, "randomBytes");
        this.iterations = iterations;
        this.kdfAlg = Objects.requireNonNull(kdfAlg, "kdfAlg");
        this.totp = new Rfc6238Totp(clock, totpAlg);
    }

    static DefaultOwnerAuthService withConfig(Clock clock,
            RandomBytes randomBytes, int iterations,
            String kdfAlg, String totpAlg) {
        return new DefaultOwnerAuthService(
                clock, randomBytes, iterations, kdfAlg, totpAlg);
    }

    @Override public Result<PasswordHash> hashPassword(
            RedactedSecret password) {
        Objects.requireNonNull(password, "password");
        String text = password.asUtf8();
        if (!isStrongPassword(text)) {
            return errVal("security.password.weak",
                    "Password must be 12..128 chars with upper/lower/num/sym");
        }
        byte[] salt = randomBytes.nextBytes(PasswordHash.SALT_BYTES);
        if (salt.length != PasswordHash.SALT_BYTES) {
            return errInt("security.password.kdf_failed", "Bad salt length");
        }
        return deriveKey(text.toCharArray(), salt, iterations).map(dk -> {
            PasswordHash out = new PasswordHash(iterations, salt, dk);
            RedactedSecret.clear(dk);
            return out;
        });
    }

    @Override public Result<Boolean> verifyPassword(
            RedactedSecret password, PasswordHash expected) {
        Objects.requireNonNull(password, "password");
        Objects.requireNonNull(expected, "expected");
        String text = password.asUtf8();
        if (text.length() > MAX_PASSWORD_LEN) {
            return errAuth("security.auth.invalid", "Invalid credentials");
        }
        return deriveKey(
                text.toCharArray(), expected.salt(), expected.iterations())
                .flatMap(dk -> {
                    boolean ok = MessageDigest.isEqual(dk, expected.hash());
                    RedactedSecret.clear(dk);
                    return ok ? Result.ok(Boolean.TRUE)
                            : errAuth("security.auth.invalid",
                                    "Invalid credentials");
                });
    }

    @Override public Result<String> generateTotpCode(
            RedactedSecret secret, long step) {
        return totp.generate(secret, step);
    }

    @Override public Result<Long> verifyTotp(
            RedactedSecret secret, String code, long lastAcceptedStep) {
        return totp.verify(secret, code, lastAcceptedStep);
    }

    @Override public Result<Long> authenticateWithTotp(PasswordHash storedHash,
            RedactedSecret totpSecret, long lastTotpStep,
            RedactedSecret password, String totpCode) {
        Objects.requireNonNull(totpSecret, "totpSecret");
        Objects.requireNonNull(totpCode, "totpCode");
        return verifyPassword(password, storedHash)
                .flatMap(ok -> verifyTotp(totpSecret, totpCode, lastTotpStep));
    }

    private Result<byte[]> deriveKey(char[] pw, byte[] salt, int iters) {
        PBEKeySpec spec = new PBEKeySpec(
                pw, salt, iters, PasswordHash.HASH_BYTES * 8);
        Result<byte[]> res;
        try {
            res = Result.ok(SecretKeyFactory.getInstance(kdfAlg)
                    .generateSecret(spec).getEncoded());
        } catch (GeneralSecurityException e) {
            res = errInt("security.password.kdf_failed",
                    "Password key derivation failed");
        }
        spec.clearPassword();
        Arrays.fill(pw, '\0');
        return res;
    }

    static boolean isStrongPassword(String text) {
        int len = text.length();
        if (len < MIN_PASSWORD_LEN || len > MAX_PASSWORD_LEN) { return false; }
        int mask = 0;
        for (int i = 0; i < len; i++) {
            int bit = charClassBit(text.charAt(i));
            if (bit < 0) { return false; }
            mask |= bit;
        }
        return mask == 0x0F;
    }

    static int charClassBit(char c) {
        if (Character.isISOControl(c)) { return -1; }
        if (c >= 'A' && c <= 'Z') { return 1; }
        if (c >= 'a' && c <= 'z') { return 2; }
        if (c >= '0' && c <= '9') { return 4; }
        return (Character.isWhitespace(c) || Character.isSpaceChar(c)) ? 0 : 8;
    }

    private static <T> Result<T> errAuth(String c, String m) {
        return Result.err(new DomainError.AuthFailed(ErrorCode.of(c), m));
    }
    private static <T> Result<T> errVal(String c, String m) {
        return Result.err(new DomainError.Validation(ErrorCode.of(c), m));
    }
    private static <T> Result<T> errInt(String c, String m) {
        return Result.err(new DomainError.Internal(ErrorCode.of(c), m));
    }
}
