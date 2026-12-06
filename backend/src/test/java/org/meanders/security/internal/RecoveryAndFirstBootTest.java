// REQ: REQ-13-020
// REQ: REQ-13-067
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.*;
import java.util.*;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.*;
import org.meanders.security.api.FirstBootEnrollment.Completed;
import org.meanders.security.api.FirstBootEnrollment.Pending;
import org.meanders.security.api.FirstBootEnrollment.Submission;
import org.meanders.security.api.OwnerAuthModels.SaltedDigest;
import org.meanders.security.api.RecoveryCodeStore.CodeSet;
import org.meanders.security.api.RecoveryCodeStore.Consumption;
import org.meanders.security.api.RecoveryCodeStore.GeneratedSet;
import org.meanders.security.api.RecoveryCodeStore.Policy;

/** Tests for offline recovery codes and console-only first-boot enrollment. */
class RecoveryAndFirstBootTest {

    private static final RedactedSecret TOTP_SECRET =
            RedactedSecret.ofUtf8("12345678901234567890");
    private static final RedactedSecret STRONG_PW =
            RedactedSecret.ofUtf8("Strong!Passw0rd#2026");

    @Test
    void generatesConsumesWarnsBelowThreeAndRegeneratesRecoveryCodes() {
        DefaultRecoveryCodeStore store = new DefaultRecoveryCodeStore();
        Policy def = Policy.defaults();
        assertThat(def.count()).isEqualTo(10);
        assertThat(def.length()).isEqualTo(20);
        assertThat(def.warnBelow()).isEqualTo(3);

        GeneratedSet gen = store.generateSet(def).orElseThrow();
        assertThat(gen.plaintextCodes()).hasSize(10).doesNotHaveDuplicates();
        assertThat(gen.codeSet().remaining()).isEqualTo(10);
        assertThat(gen.codeSet().isLow()).isFalse();
        assertThat(gen.toString())
                .startsWith("GeneratedRecoverySet[setId=")
                .doesNotContain(gen.plaintextCodes().getFirst().asUtf8());
        assertThat(gen.codeSet().toString())
                .startsWith("RecoveryCodeSet[setId=");
        for (RedactedSecret c : gen.plaintextCodes()) {
            assertThat(c.asUtf8()).matches("[2-9A-HJ-NP-Z]{20}");
        }

        CodeSet cur = gen.codeSet();
        for (int i = 0; i < 7; i++) {
            Consumption c = store.consume(cur, gen.plaintextCodes().get(i))
                    .orElseThrow();
            cur = c.updatedSet();
            assertThat(c.remaining()).isEqualTo(9 - i);
            assertThat(c.lowWarning()).isFalse();
        }
        Consumption low = store.consume(cur, gen.plaintextCodes().get(7))
                .orElseThrow();
        assertThat(low.remaining()).isEqualTo(2);
        assertThat(low.lowWarning()).isTrue();
        assertErr(store.consume(low.updatedSet(), gen.plaintextCodes().get(7)),
                DomainError.AuthFailed.class, "security.recovery.invalid");

        GeneratedSet regen = store.generateSet(def).orElseThrow();
        assertThat(regen.codeSet().setId()).isNotEqualTo(gen.codeSet().setId());
        assertErr(store.consume(regen.codeSet(), gen.plaintextCodes().get(9)),
                DomainError.AuthFailed.class, "security.recovery.invalid");
    }

    @Test
    void validatesRecoveryPoliciesAndHandlesBadRngOrDigestErrors() {
        assertThat(new Policy(8, 16, 1).count()).isEqualTo(8);
        assertThat(new Policy(20, 64, 5).count()).isEqualTo(20);
        assertThatThrownBy(() -> new Policy(7, 20, 1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Policy(21, 20, 1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Policy(10, 15, 3))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Policy(10, 65, 3))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Policy(10, 20, 0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Policy(10, 20, 6))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new CodeSet("bad/id", Policy.defaults(),
                List.of())).isInstanceOf(IllegalArgumentException.class);

        SecureRandom sr = new SecureRandom();
        for (int bad = 0; bad < 3; bad++) {
            int target = bad;
            AtomicInteger call = new AtomicInteger();
            DefaultRecoveryCodeStore s = DefaultRecoveryCodeStore.withConfig(
                    len -> call.getAndIncrement() == target ? new byte[1]
                            : RandomBytes.from(sr).nextBytes(len), "SHA-256");
            assertErr(s.generateSet(new Policy(8, 16, 1)),
                    DomainError.Internal.class,
                    "security.recovery.crypto_failed");
        }
        DefaultRecoveryCodeStore badAlg = DefaultRecoveryCodeStore.withConfig(
                RandomBytes.from(sr), "NO_SUCH_DIGEST");
        assertErr(badAlg.generateSet(new Policy(8, 16, 1)),
                DomainError.Internal.class, "security.recovery.crypto_failed");
        CodeSet one = new CodeSet("s1", new Policy(8, 16, 1),
                List.of(new SaltedDigest(new byte[16], new byte[32])));
        assertErr(badAlg.consume(one,
                RedactedSecret.ofUtf8("AAAAAAAAAAAAAAAA")),
                DomainError.Internal.class, "security.recovery.crypto_failed");
    }

    @Test
    void firstBootEnrollmentRequiresValidTokenTotpAndRecoveryConfirm() {
        Instant t0 = Instant.ofEpochSecond(59L);
        OwnerAuthService auth = fastAuth(Clock.fixed(t0, ZoneOffset.UTC));
        var enroll = new DefaultFirstBootEnrollment(
                Clock.fixed(t0, ZoneOffset.UTC), auth);
        List<String> console = new ArrayList<>();
        Pending pending = enroll.issue(Duration.ofMinutes(15), console::add)
                .orElseThrow();
        String tok = extractToken(console);
        assertThat(pending.completed()).isFalse();
        assertThat(pending.expiresAt()).isEqualTo(t0.plusSeconds(900));
        RedactedSecret tokSec = RedactedSecret.ofUtf8(tok);
        String code = auth.generateTotpCode(TOTP_SECRET, 1L).orElseThrow();
        Submission validSub = new Submission(
                tokSec, STRONG_PW, TOTP_SECRET, code, true);
        assertErr(enroll.complete(pending, new Submission(
                RedactedSecret.ofUtf8("wrong"), STRONG_PW, TOTP_SECRET, code,
                true)), DomainError.AuthFailed.class,
                "security.enrollment.invalid_token");
        assertErr(enroll.complete(pending, new Submission(
                tokSec, RedactedSecret.ofUtf8("weak"), TOTP_SECRET, code,
                true)), DomainError.Validation.class, "security.password.weak");
        assertErr(enroll.complete(pending, new Submission(
                tokSec, STRONG_PW, TOTP_SECRET, "000000", true)),
                DomainError.AuthFailed.class, "security.totp.invalid");
        assertErr(enroll.complete(pending, new Submission(
                tokSec, STRONG_PW, TOTP_SECRET, code, false)),
                DomainError.Validation.class,
                "security.enrollment.recovery_unconfirmed");
        Completed done = enroll.complete(pending, validSub).orElseThrow();
        assertThat(done.spentEnrollment().completed()).isTrue();
        assertThat(done.acceptedTotpStep()).isEqualTo(1L);
        assertThat(auth.verifyPassword(STRONG_PW, done.passwordHash()))
                .isEqualTo(Result.ok(Boolean.TRUE));
        assertErr(enroll.complete(done.spentEnrollment(), validSub),
                DomainError.Conflict.class,
                "security.enrollment.already_completed");
    }

    @Test
    void firstBootEnforcesExpiryAndTtlBounds() {
        Clock c0 = Clock.fixed(Instant.ofEpochSecond(59L), ZoneOffset.UTC);
        OwnerAuthService auth = fastAuth(c0);
        DefaultFirstBootEnrollment enroll =
                new DefaultFirstBootEnrollment(c0, auth);
        assertErr(enroll.issue(Duration.ZERO, s -> { }),
                DomainError.Validation.class,
                "security.enrollment.invalid_ttl");
        assertErr(enroll.issue(Duration.ofSeconds(-1), s -> { }),
                DomainError.Validation.class,
                "security.enrollment.invalid_ttl");
        assertErr(enroll.issue(Duration.ofHours(24).plusNanos(1), s -> { }),
                DomainError.Validation.class,
                "security.enrollment.invalid_ttl");

        List<String> console = new ArrayList<>();
        Pending p = enroll.issue(Duration.ofHours(24), console::add)
                .orElseThrow();
        RedactedSecret tok = RedactedSecret.ofUtf8(extractToken(console));
        Clock exactEnd = Clock.fixed(p.expiresAt(), ZoneOffset.UTC);
        assertErr(new DefaultFirstBootEnrollment(exactEnd, auth).complete(p,
                new Submission(tok, STRONG_PW, TOTP_SECRET, "000000", true)),
                DomainError.AuthFailed.class, "security.totp.invalid");
        Clock pastEnd = Clock.fixed(p.expiresAt().plusNanos(1), ZoneOffset.UTC);
        assertErr(new DefaultFirstBootEnrollment(pastEnd, auth).complete(p,
                new Submission(tok, STRONG_PW, TOTP_SECRET, "287082", true)),
                DomainError.AuthFailed.class, "security.enrollment.expired");
    }

    @Test
    void firstBootMapsBadRngAndDigestErrorsCleanly() {
        Clock c0 = Clock.fixed(Instant.ofEpochSecond(59L), ZoneOffset.UTC);
        OwnerAuthService auth = fastAuth(c0);
        List<String> console = new ArrayList<>();
        Pending p = new DefaultFirstBootEnrollment(c0, auth)
                .issue(Duration.ofMinutes(5), console::add).orElseThrow();
        RedactedSecret tok = RedactedSecret.ofUtf8(extractToken(console));
        List<String> failedOut = new ArrayList<>();
        SecureRandom sr = new SecureRandom();
        for (int bad = 0; bad < 2; bad++) {
            int target = bad;
            AtomicInteger call = new AtomicInteger();
            DefaultFirstBootEnrollment badRng =
                    DefaultFirstBootEnrollment.withConfig(c0, auth,
                            len -> call.getAndIncrement() == target
                                    ? new byte[1]
                                    : RandomBytes.from(sr).nextBytes(len),
                            "SHA-256");
            assertErr(badRng.issue(Duration.ofMinutes(5), failedOut::add),
                    DomainError.Internal.class,
                    "security.enrollment.crypto_failed");
        }
        DefaultFirstBootEnrollment badAlg =
                DefaultFirstBootEnrollment.withConfig(
                        c0, auth, RandomBytes.from(sr), "NO_SUCH_DIGEST");
        assertErr(badAlg.issue(Duration.ofMinutes(5), failedOut::add),
                DomainError.Internal.class,
                "security.enrollment.crypto_failed");
        assertThat(failedOut).isEmpty();
        assertErr(badAlg.complete(p, new Submission(
                tok, STRONG_PW, TOTP_SECRET, "287082", true)),
                DomainError.Internal.class,
                "security.enrollment.crypto_failed");
    }

    @Test
    void firstBootZeroizesRawTokenBufferAfterIssue() {
        Clock c0 = Clock.fixed(Instant.ofEpochSecond(59L), ZoneOffset.UTC);
        OwnerAuthService auth = fastAuth(c0);
        SecureRandom sr = new SecureRandom();
        byte[] capturedRaw = new byte[32];
        Arrays.fill(capturedRaw, (byte) 7);
        List<String> out = new ArrayList<>();
        DefaultFirstBootEnrollment zeroCheck =
                DefaultFirstBootEnrollment.withConfig(c0, auth,
                        len -> len == 32 ? capturedRaw
                                : RandomBytes.from(sr).nextBytes(len),
                        "SHA-256");
        Pending pending = zeroCheck.issue(Duration.ofMinutes(5), out::add)
                .orElseThrow();
        assertThat(capturedRaw).containsOnly((byte) 0);
        String tok = extractToken(out);
        assertThat(pending.toString())
                .startsWith("PendingEnrollment[expiresAt=").doesNotContain(tok);
        Submission sub = new Submission(RedactedSecret.ofUtf8(tok), STRONG_PW,
                TOTP_SECRET, "287082", true);
        assertThat(sub.toString())
                .isEqualTo("EnrollmentSubmission[recoveryCodesDownloaded=true]")
                .doesNotContain(tok).doesNotContain("287082");
    }

    @Test
    void bindsDomainPrefixAndSaltIntoRecoveryAndEnrollmentDigests()
            throws GeneralSecurityException {
        DefaultRecoveryCodeStore store = new DefaultRecoveryCodeStore();
        GeneratedSet gen = store.generateSet(new Policy(8, 16, 1))
                .orElseThrow();
        SaltedDigest entry = gen.codeSet().entries().getFirst();
        MessageDigest md1 = MessageDigest.getInstance("SHA-256");
        md1.update("meanders-recovery-v1\0".getBytes(
                StandardCharsets.US_ASCII));
        md1.update(entry.salt());
        md1.update(gen.plaintextCodes().getFirst().copyBytes());
        assertThat(entry.digest()).isEqualTo(md1.digest());

        Clock c0 = Clock.fixed(Instant.ofEpochSecond(59L), ZoneOffset.UTC);
        List<String> console = new ArrayList<>();
        Pending p = new DefaultFirstBootEnrollment(c0, fastAuth(c0))
                .issue(Duration.ofMinutes(5), console::add).orElseThrow();
        String tok = extractToken(console);
        MessageDigest md2 = MessageDigest.getInstance("SHA-256");
        md2.update("meanders-firstboot-v1\0".getBytes(
                StandardCharsets.US_ASCII));
        md2.update(p.tokenHash().salt());
        md2.update(tok.getBytes(StandardCharsets.US_ASCII));
        assertThat(p.tokenHash().digest()).isEqualTo(md2.digest());
    }

    private static OwnerAuthService fastAuth(Clock clock) {
        return DefaultOwnerAuthService.withConfig(
                clock, RandomBytes.from(new SecureRandom()), 100_000,
                DefaultOwnerAuthService.PBKDF2_ALG, "HmacSHA1");
    }

    private static String extractToken(List<String> console) {
        assertThat(console).hasSize(1);
        String line = console.getFirst();
        return line.substring(line.lastIndexOf(": ") + 2);
    }

    private static void assertErr(Result<?> res,
            Class<? extends DomainError> type, String code) {
        assertThat(res.isErr()).isTrue();
        DomainError err = res.errorOption().orElseThrow();
        assertThat(err).isInstanceOf(type);
        assertThat(err.eventCode().value()).isEqualTo(code);
    }
}
