// REQ: REQ-13-020
// REQ: REQ-28-001
package org.meanders.security.internal;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.time.Clock;
import java.util.Objects;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.meanders.kernel.error.*;
import org.meanders.security.api.RedactedSecret;

/** RFC 6238 6-digit TOTP verifier with +-1 step skew and replay guard. */
final class Rfc6238Totp {

    static final long PERIOD_SECONDS = 30L;
    static final int MIN_SECRET_BYTES = 20;
    private static final int DIGITS = 6;
    private static final int MODULUS = 1_000_000;
    private static final ErrorCode INVALID =
            ErrorCode.of("security.totp.invalid");
    private static final ErrorCode REPLAYED =
            ErrorCode.of("security.totp.replayed");
    private final Clock clock;
    private final String macAlg;

    Rfc6238Totp(Clock clock, String macAlg) {
        this.clock = Objects.requireNonNull(clock, "clock");
        this.macAlg = Objects.requireNonNull(macAlg, "macAlg");
    }

    Result<String> generate(RedactedSecret secret, long step) {
        Objects.requireNonNull(secret, "secret");
        if (secret.byteLength() < MIN_SECRET_BYTES || step < 0L) {
            return Result.err(new DomainError.Validation(
                    INVALID, "TOTP secret length or step is invalid"));
        }
        byte[] key = secret.copyBytes();
        Result<String> res = computeCode(key, step);
        RedactedSecret.clear(key);
        return res;
    }

    Result<Long> verify(
            RedactedSecret secret, String code, long lastAcceptedStep) {
        Objects.requireNonNull(secret, "secret");
        Objects.requireNonNull(code, "code");
        long nowStep = Math.floorDiv(
                clock.instant().getEpochSecond(), PERIOD_SECONDS);
        if (secret.byteLength() < MIN_SECRET_BYTES || !isSixDigits(code)
                || nowStep < 0L) {
            return Result.err(new DomainError.AuthFailed(
                    INVALID, "TOTP code or secret is invalid"));
        }
        byte[] supplied = code.getBytes(StandardCharsets.US_ASCII);
        long matched = Long.MIN_VALUE;
        for (long delta = -1L; delta <= 1L; delta++) {
            long step = nowStep + delta;
            if (step < 0L) { continue; }
            Result<String> gen = generate(secret, step);
            if (gen instanceof Result.Err<String>(var err)) {
                return Result.err(err);
            }
            byte[] exp = ((Result.Ok<String>) gen).value()
                    .getBytes(StandardCharsets.US_ASCII);
            if (MessageDigest.isEqual(supplied, exp)) { matched = step; }
        }
        if (matched == Long.MIN_VALUE) {
            return Result.err(new DomainError.AuthFailed(
                    INVALID, "TOTP code did not match"));
        }
        if (matched <= lastAcceptedStep) {
            return Result.err(new DomainError.AuthFailed(
                    REPLAYED, "TOTP code step was already used"));
        }
        return Result.ok(matched);
    }

    private Result<String> computeCode(byte[] key, long step) {
        try {
            Mac mac = Mac.getInstance(macAlg);
            mac.init(new SecretKeySpec(key, macAlg));
            byte[] msg = ByteBuffer.allocate(8).putLong(step).array();
            byte[] h = mac.doFinal(msg);
            int off = h[h.length - 1] & 0x0F;
            int bin = ((h[off] & 0x7F) << 24) | ((h[off + 1] & 0xFF) << 16)
                    | ((h[off + 2] & 0xFF) << 8) | (h[off + 3] & 0xFF);
            return Result.ok(String.format(java.util.Locale.ROOT,
                    "%0" + DIGITS + "d", bin % MODULUS));
        } catch (GeneralSecurityException e) {
            return Result.err(new DomainError.Internal(
                    INVALID, "TOTP HMAC computation failed"));
        }
    }

    private static boolean isSixDigits(String code) {
        if (code.length() != DIGITS) { return false; }
        for (int i = 0; i < DIGITS; i++) {
            char c = code.charAt(i);
            if (c < '0' || c > '9') { return false; }
        }
        return true;
    }
}
