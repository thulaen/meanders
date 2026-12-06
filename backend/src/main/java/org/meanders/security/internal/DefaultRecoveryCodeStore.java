// REQ: REQ-13-067
// REQ: REQ-28-001
package org.meanders.security.internal;

import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.*;
import org.meanders.kernel.error.*;
import org.meanders.security.api.*;
import org.meanders.security.api.OwnerAuthModels.SaltedDigest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

/** Default offline single-use recovery code store (constant-time match). */
@Component
public final class DefaultRecoveryCodeStore implements RecoveryCodeStore {

    private static final byte[] ALPHABET =
            "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
                    .getBytes(StandardCharsets.US_ASCII);
    private static final byte[] PREFIX =
            "meanders-recovery-v1\0".getBytes(StandardCharsets.US_ASCII);
    private static final ErrorCode INVALID_CODE =
            ErrorCode.of("security.recovery.invalid");
    private static final ErrorCode CRYPTO_FAILED =
            ErrorCode.of("security.recovery.crypto_failed");
    private final RandomBytes randomBytes;
    private final String digestAlg;

    @Autowired
    public DefaultRecoveryCodeStore() {
        this(RandomBytes.from(new SecureRandom()), "SHA-256");
    }
    private DefaultRecoveryCodeStore(
            RandomBytes randomBytes, String digestAlg) {
        this.randomBytes = Objects.requireNonNull(randomBytes, "randomBytes");
        this.digestAlg = Objects.requireNonNull(digestAlg, "digestAlg");
    }
    static DefaultRecoveryCodeStore withConfig(
            RandomBytes randomBytes, String digestAlg) {
        return new DefaultRecoveryCodeStore(randomBytes, digestAlg);
    }
    @Override public Result<GeneratedSet> generateSet(Policy policy) {
        Objects.requireNonNull(policy, "policy");
        byte[] setIdRaw = randomBytes.nextBytes(16);
        if (setIdRaw.length != 16) {
            return errInt("Random generator returned bad setId length");
        }
        String setId = HexFormat.of().formatHex(setIdRaw);
        List<RedactedSecret> plain = new ArrayList<>(policy.count());
        List<SaltedDigest> hashed = new ArrayList<>(policy.count());
        for (int i = 0; i < policy.count(); i++) {
            Result<RedactedSecret> codeRes = randomCode(policy.length());
            if (codeRes instanceof Result.Err<RedactedSecret>(var err)) {
                return Result.err(err);
            }
            RedactedSecret code = ((Result.Ok<RedactedSecret>) codeRes).value();
            Result<SaltedDigest> digRes = hashNew(code);
            if (digRes instanceof Result.Err<SaltedDigest>(var err)) {
                return Result.err(err);
            }
            plain.add(code);
            hashed.add(((Result.Ok<SaltedDigest>) digRes).value());
        }
        return Result.ok(new GeneratedSet(
                plain, new CodeSet(setId, policy, hashed)));
    }
    @Override public Result<Consumption> consume(
            CodeSet codeSet, RedactedSecret candidateCode) {
        Objects.requireNonNull(codeSet, "codeSet");
        Objects.requireNonNull(candidateCode, "candidateCode");
        byte[] cand = candidateCode.copyBytes();
        Result<Consumption> res = findAndConsume(codeSet, cand);
        RedactedSecret.clear(cand);
        return res;
    }
    private Result<Consumption> findAndConsume(CodeSet codeSet, byte[] cand) {
        List<SaltedDigest> entries = codeSet.entries();
        int matchIdx = -1;
        for (int i = 0; i < entries.size(); i++) {
            SaltedDigest entry = entries.get(i);
            Result<byte[]> digRes = hashWithSalt(entry.salt(), cand);
            if (digRes instanceof Result.Err<byte[]>(var err)) {
                return Result.err(err);
            }
            if (MessageDigest.isEqual(
                    ((Result.Ok<byte[]>) digRes).value(), entry.digest())) {
                matchIdx = i;
            }
        }
        if (matchIdx < 0) {
            return Result.err(new DomainError.AuthFailed(
                    INVALID_CODE, "Recovery code is invalid or already used"));
        }
        List<SaltedDigest> next = new ArrayList<>();
        for (int i = 0; i < entries.size(); i++) {
            if (i != matchIdx) { next.add(entries.get(i)); }
        }
        CodeSet updated = new CodeSet(codeSet.setId(), codeSet.policy(), next);
        return Result.ok(new Consumption(
                updated, updated.remaining(), updated.isLow()));
    }
    private Result<RedactedSecret> randomCode(int length) {
        byte[] raw = randomBytes.nextBytes(length);
        if (raw.length != length) {
            return errInt("Random generator returned bad code length");
        }
        byte[] out = new byte[length];
        for (int i = 0; i < length; i++) { out[i] = ALPHABET[raw[i] & 0x1F]; }
        RedactedSecret sec = RedactedSecret.ofBytes(out);
        RedactedSecret.clear(raw);
        RedactedSecret.clear(out);
        return Result.ok(sec);
    }
    private Result<SaltedDigest> hashNew(RedactedSecret code) {
        byte[] salt = randomBytes.nextBytes(SaltedDigest.SALT_BYTES);
        if (salt.length != SaltedDigest.SALT_BYTES) {
            return errInt("Random generator returned bad salt length");
        }
        byte[] raw = code.copyBytes();
        Result<SaltedDigest> res = hashWithSalt(salt, raw)
                .map(d -> new SaltedDigest(salt, d));
        RedactedSecret.clear(raw);
        return res;
    }
    private Result<byte[]> hashWithSalt(byte[] salt, byte[] value) {
        try {
            MessageDigest md = MessageDigest.getInstance(digestAlg);
            md.update(PREFIX);
            md.update(salt);
            md.update(value);
            return Result.ok(md.digest());
        } catch (NoSuchAlgorithmException e) {
            return errInt("Recovery code digest algorithm unavailable");
        }
    }
    private static <T> Result<T> errInt(String msg) {
        return Result.err(new DomainError.Internal(CRYPTO_FAILED, msg));
    }
}
