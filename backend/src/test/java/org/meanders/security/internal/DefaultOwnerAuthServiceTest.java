// REQ: REQ-13-020
// REQ: REQ-28-001
package org.meanders.security.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.security.SecureRandom;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.OwnerAuthModels.PasswordHash;
import org.meanders.security.api.OwnerAuthService;
import org.meanders.security.api.RandomBytes;
import org.meanders.security.api.RedactedSecret;

/** Tests for PBKDF2 owner password hashing and RFC 6238 TOTP replay guard. */
class DefaultOwnerAuthServiceTest {

    private static final RedactedSecret RFC_SECRET =
            RedactedSecret.ofUtf8("12345678901234567890");
    private static final RedactedSecret STRONG_PW =
            RedactedSecret.ofUtf8("Strong!Passw0rd#2026");

    @Test
    void hashesAndVerifiesStrongPasswordsWithDefaultAndBoundaryLengths() {
        Clock t59 = Clock.fixed(Instant.ofEpochSecond(59L), ZoneOffset.UTC);
        DefaultOwnerAuthService prod = new DefaultOwnerAuthService(t59);
        PasswordHash prodHash = prod.hashPassword(STRONG_PW).orElseThrow();
        assertThat(prodHash.iterations()).isEqualTo(210_000);
        assertThat(prod.verifyPassword(STRONG_PW, prodHash))
                .isEqualTo(Result.ok(Boolean.TRUE));

        DefaultOwnerAuthService svc = DefaultOwnerAuthService.withConfig(
                t59, RandomBytes.from(new SecureRandom()), 100_000,
                DefaultOwnerAuthService.PBKDF2_ALG, "HmacSHA1");
        RedactedSecret maxPw = RedactedSecret.ofUtf8("Aa0!" + "x".repeat(124));
        PasswordHash h1 = svc.hashPassword(maxPw).orElseThrow();
        PasswordHash h2 = svc.hashPassword(maxPw).orElseThrow();
        assertThat(h1.salt()).isNotEqualTo(h2.salt());
        assertThat(h1.hash()).isNotEqualTo(h2.hash());
        assertThat(svc.verifyPassword(maxPw, h1))
                .isEqualTo(Result.ok(Boolean.TRUE));
        assertErr(svc.verifyPassword(
                RedactedSecret.ofUtf8("Wrong!Passw0rd#2026"), h1),
                DomainError.AuthFailed.class, "security.auth.invalid");
    }

    @Test
    void rejectsWeakTooLongAndControlCharacterPasswords() {
        Clock t59 = Clock.fixed(Instant.ofEpochSecond(59L), ZoneOffset.UTC);
        DefaultOwnerAuthService svc = DefaultOwnerAuthService.withConfig(
                t59, RandomBytes.from(new SecureRandom()), 100_000,
                DefaultOwnerAuthService.PBKDF2_ALG, "HmacSHA1");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("Short!1a2b3")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(
                RedactedSecret.ofUtf8("Aa0!" + "x".repeat(125))),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("nouppercase1!aa")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("NOLOWERCASE1!AA")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("NoDigitsHere!Aa")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("NoSymbolHere1Aa ")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("NoSymNb123\u00A0a")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("Bad\u0007Char!1Aa2")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("Bad\u007FChar!1Aa2")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("Password123\u0085")),
                DomainError.Validation.class, "security.password.weak");
        assertErr(svc.hashPassword(RedactedSecret.ofUtf8("Password123\u009B")),
                DomainError.Validation.class, "security.password.weak");
    }

    @Test
    void verifiesRfc6238TestVectorSkewWindowAndReplayGuard() {
        Clock t59 = Clock.fixed(Instant.ofEpochSecond(59L), ZoneOffset.UTC);
        DefaultOwnerAuthService svc = new DefaultOwnerAuthService(t59);
        assertThat(svc.generateTotpCode(RFC_SECRET, 1L))
                .isEqualTo(Result.ok("287082"));

        String step0 = svc.generateTotpCode(RFC_SECRET, 0L).orElseThrow();
        String step1 = svc.generateTotpCode(RFC_SECRET, 1L).orElseThrow();
        String step2 = svc.generateTotpCode(RFC_SECRET, 2L).orElseThrow();
        String step3 = svc.generateTotpCode(RFC_SECRET, 3L).orElseThrow();

        assertThat(svc.verifyTotp(
                RFC_SECRET, step0, OwnerAuthService.NO_PRIOR_TOTP_STEP))
                .isEqualTo(Result.ok(0L));
        assertThat(svc.verifyTotp(RFC_SECRET, step1, 0L))
                .isEqualTo(Result.ok(1L));
        assertThat(svc.verifyTotp(RFC_SECRET, step2, 1L))
                .isEqualTo(Result.ok(2L));
        assertErr(svc.verifyTotp(RFC_SECRET, step1, 1L),
                DomainError.AuthFailed.class, "security.totp.replayed");
        assertErr(svc.verifyTotp(RFC_SECRET, step0, 1L),
                DomainError.AuthFailed.class, "security.totp.replayed");
        assertErr(svc.verifyTotp(RFC_SECRET, step3, 0L),
                DomainError.AuthFailed.class, "security.totp.invalid");
    }

    @Test
    void authenticatesWithTotpAndValidatesCharacterClasses() {
        Clock t0 = Clock.fixed(Instant.ofEpochSecond(0L), ZoneOffset.UTC);
        DefaultOwnerAuthService svc = DefaultOwnerAuthService.withConfig(
                t0, RandomBytes.from(new SecureRandom()), 100_000,
                DefaultOwnerAuthService.PBKDF2_ALG, "HmacSHA1");
        PasswordHash hash = svc.hashPassword(STRONG_PW).orElseThrow();
        String c0 = svc.generateTotpCode(RFC_SECRET, 0L).orElseThrow();

        assertThat(svc.authenticateWithTotp(hash, RFC_SECRET,
                OwnerAuthService.NO_PRIOR_TOTP_STEP, STRONG_PW, c0))
                .isEqualTo(Result.ok(0L));
        assertErr(svc.authenticateWithTotp(hash, RFC_SECRET, 0L, STRONG_PW, c0),
                DomainError.AuthFailed.class, "security.totp.replayed");
        assertErr(svc.authenticateWithTotp(hash, RFC_SECRET, -1L,
                RedactedSecret.ofUtf8("Wrong!Passw0rd#2026"), c0),
                DomainError.AuthFailed.class, "security.auth.invalid");

        assertThat(DefaultOwnerAuthService.charClassBit('A')).isEqualTo(1);
        assertThat(DefaultOwnerAuthService.charClassBit('Z')).isEqualTo(1);
        assertThat(DefaultOwnerAuthService.charClassBit('a')).isEqualTo(2);
        assertThat(DefaultOwnerAuthService.charClassBit('z')).isEqualTo(2);
        assertThat(DefaultOwnerAuthService.charClassBit('0')).isEqualTo(4);
        assertThat(DefaultOwnerAuthService.charClassBit('9')).isEqualTo(4);
        assertThat(DefaultOwnerAuthService.charClassBit('@')).isEqualTo(8);
        assertThat(DefaultOwnerAuthService.charClassBit('[')).isEqualTo(8);
        assertThat(DefaultOwnerAuthService.charClassBit('{')).isEqualTo(8);
        assertThat(DefaultOwnerAuthService.charClassBit('`')).isEqualTo(8);
        assertThat(DefaultOwnerAuthService.charClassBit('/')).isEqualTo(8);
        assertThat(DefaultOwnerAuthService.charClassBit(':')).isEqualTo(8);
        assertThat(DefaultOwnerAuthService.charClassBit(' ')).isZero();
        assertThat(DefaultOwnerAuthService.charClassBit('\u00A0')).isZero();
        assertThat(DefaultOwnerAuthService.charClassBit('\u009B'))
                .isEqualTo(-1);
    }

    @Test
    void enforcesShortCircuitGuardsBadRngNegativeEpochAndJcaFailures() {
        Clock negOne = Clock.fixed(Instant.ofEpochSecond(-1L), ZoneOffset.UTC);
        DefaultOwnerAuthService negSvc = DefaultOwnerAuthService.withConfig(
                negOne, len -> new byte[4], 100_000,
                DefaultOwnerAuthService.PBKDF2_ALG, "HmacSHA1");
        String step0Code = negSvc.generateTotpCode(RFC_SECRET, 0L)
                .orElseThrow();
        assertErr(negSvc.verifyTotp(RFC_SECRET, step0Code, -2L),
                DomainError.AuthFailed.class, "security.totp.invalid");
        assertErr(negSvc.hashPassword(STRONG_PW),
                DomainError.Internal.class, "security.password.kdf_failed");
        Clock t59 = Clock.fixed(Instant.ofEpochSecond(59L), ZoneOffset.UTC);
        DefaultOwnerAuthService broken = DefaultOwnerAuthService.withConfig(
                t59, RandomBytes.from(new SecureRandom()), 100_000,
                "NO_KDF", "NO_MAC");
        PasswordHash dummy = new PasswordHash(
                100_000, new byte[16], new byte[32]);
        assertErr(broken.verifyPassword(
                RedactedSecret.ofUtf8("A".repeat(129)), dummy),
                DomainError.AuthFailed.class, "security.auth.invalid");
        assertErr(broken.hashPassword(STRONG_PW),
                DomainError.Internal.class, "security.password.kdf_failed");
        assertErr(broken.verifyTotp(RFC_SECRET, "12345", -1L),
                DomainError.AuthFailed.class, "security.totp.invalid");
        assertErr(broken.verifyTotp(RFC_SECRET, "12345a", -1L),
                DomainError.AuthFailed.class, "security.totp.invalid");
        assertErr(broken.verifyTotp(RFC_SECRET, "12345/", -1L),
                DomainError.AuthFailed.class, "security.totp.invalid");
        assertErr(broken.verifyTotp(RFC_SECRET, "12345:", -1L),
                DomainError.AuthFailed.class, "security.totp.invalid");
        assertErr(broken.verifyTotp(RFC_SECRET, "091234", -1L),
                DomainError.Internal.class, "security.totp.invalid");
        RedactedSecret shortSec = RedactedSecret.ofUtf8("short-secret");
        assertErr(broken.generateTotpCode(shortSec, 0L),
                DomainError.Validation.class, "security.totp.invalid");
        assertErr(broken.generateTotpCode(RFC_SECRET, -1L),
                DomainError.Validation.class, "security.totp.invalid");
        assertErr(broken.verifyTotp(shortSec, "123456", -1L),
                DomainError.AuthFailed.class, "security.totp.invalid");
    }

    private static void assertErr(Result<?> res,
            Class<? extends DomainError> type, String code) {
        assertThat(res.isErr()).isTrue();
        DomainError err = res.errorOption().orElseThrow();
        assertThat(err).isInstanceOf(type);
        assertThat(err.eventCode().value()).isEqualTo(code);
    }
}
