// REQ: REQ-13-020
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.internal;

import java.nio.charset.StandardCharsets;
import java.security.*;
import java.time.*;
import java.util.*;
import java.util.function.Consumer;
import org.meanders.kernel.error.*;
import org.meanders.security.api.*;
import org.meanders.security.api.OwnerAuthModels.SaltedDigest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

/** Default console-only first-boot enrollment service (Gap 201). */
@Component
public final class DefaultFirstBootEnrollment implements FirstBootEnrollment {

    static final Duration MAX_TTL = Duration.ofHours(24);
    private static final int TOKEN_BYTES = 32;
    private static final byte[] PREFIX =
            "meanders-firstboot-v1\0".getBytes(StandardCharsets.US_ASCII);
    private final Clock clock;
    private final OwnerAuthService ownerAuth;
    private final RandomBytes randomBytes;
    private final String digestAlg;
    @Autowired
    public DefaultFirstBootEnrollment(
            Clock clock, OwnerAuthService ownerAuth) {
        this(clock, ownerAuth, RandomBytes.from(new SecureRandom()), "SHA-256");
    }
    private DefaultFirstBootEnrollment(Clock clock, OwnerAuthService ownerAuth,
            RandomBytes randomBytes, String digestAlg) {
        this.clock = Objects.requireNonNull(clock, "clock");
        this.ownerAuth = Objects.requireNonNull(ownerAuth, "ownerAuth");
        this.randomBytes = Objects.requireNonNull(randomBytes, "randomBytes");
        this.digestAlg = Objects.requireNonNull(digestAlg, "digestAlg");
    }
    static DefaultFirstBootEnrollment withConfig(Clock clock,
            OwnerAuthService ownerAuth, RandomBytes randomBytes,
            String digestAlg) {
        return new DefaultFirstBootEnrollment(
                clock, ownerAuth, randomBytes, digestAlg);
    }
    @Override public Result<Pending> issue(
            Duration ttl, Consumer<String> consoleSink) {
        Objects.requireNonNull(ttl, "ttl");
        Objects.requireNonNull(consoleSink, "consoleSink");
        if (ttl.isZero() || ttl.isNegative() || ttl.compareTo(MAX_TTL) > 0) {
            return errVal("security.enrollment.invalid_ttl",
                    "Enrollment TTL must be between 1ns and 24h");
        }
        byte[] raw = randomBytes.nextBytes(TOKEN_BYTES);
        byte[] salt = randomBytes.nextBytes(SaltedDigest.SALT_BYTES);
        if (raw.length != TOKEN_BYTES
                || salt.length != SaltedDigest.SALT_BYTES) {
            return errInt("Random generator returned bad length");
        }
        String tok = Base64.getUrlEncoder().withoutPadding()
                .encodeToString(raw);
        RedactedSecret.clear(raw);
        byte[] tokBytes = tok.getBytes(StandardCharsets.US_ASCII);
        Result<byte[]> digRes = hashToken(salt, tokBytes);
        RedactedSecret.clear(tokBytes);
        Instant exp = clock.instant().plus(ttl);
        return digRes.map(dig -> {
            consoleSink.accept("First-boot enrollment token (expires "
                    + exp + "): " + tok);
            return new Pending(new SaltedDigest(salt, dig), exp, false);
        });
    }
    @Override public Result<Completed> complete(
            Pending pending, Submission sub) {
        Objects.requireNonNull(pending, "pending");
        Objects.requireNonNull(sub, "submission");
        if (pending.completed()) {
            return Result.err(new DomainError.Conflict(
                    ErrorCode.of("security.enrollment.already_completed"),
                    "First-boot enrollment is already completed"));
        }
        if (clock.instant().isAfter(pending.expiresAt())) {
            return errAuth("security.enrollment.expired",
                    "First-boot enrollment token has expired");
        }
        byte[] tok = sub.token().copyBytes();
        Result<byte[]> digRes = hashToken(pending.tokenHash().salt(), tok);
        RedactedSecret.clear(tok);
        if (digRes instanceof Result.Err<byte[]>(var err)) {
            return Result.err(err);
        }
        if (!MessageDigest.isEqual(
                ((Result.Ok<byte[]>) digRes).value(),
                pending.tokenHash().digest())) {
            return errAuth("security.enrollment.invalid_token",
                    "First-boot enrollment token is invalid");
        }
        return finalizeEnrollment(pending, sub);
    }
    private Result<Completed> finalizeEnrollment(
            Pending pending, Submission sub) {
        return ownerAuth.hashPassword(sub.password()).flatMap(pw ->
                ownerAuth.verifyTotp(sub.totpSecret(), sub.totpCode(),
                        OwnerAuthService.NO_PRIOR_TOTP_STEP).flatMap(step ->
                        sub.recoveryCodesDownloaded()
                                ? Result.ok(new Completed(
                                        pending.markCompleted(), pw, step))
                                : errVal(
                                        "security.enrollment"
                                                + ".recovery_unconfirmed",
                                        "Recovery download confirmation"
                                                + " required")));
    }
    private Result<byte[]> hashToken(byte[] salt, byte[] value) {
        try {
            MessageDigest md = MessageDigest.getInstance(digestAlg);
            md.update(PREFIX);
            md.update(salt);
            md.update(value);
            return Result.ok(md.digest());
        } catch (NoSuchAlgorithmException e) {
            return errInt("Enrollment digest algorithm unavailable");
        }
    }
    private static <T> Result<T> errAuth(String c, String m) {
        return Result.err(new DomainError.AuthFailed(ErrorCode.of(c), m));
    }
    private static <T> Result<T> errVal(String c, String m) {
        return Result.err(new DomainError.Validation(ErrorCode.of(c), m));
    }
    private static <T> Result<T> errInt(String m) {
        return Result.err(new DomainError.Internal(
                ErrorCode.of("security.enrollment.crypto_failed"), m));
    }
}
