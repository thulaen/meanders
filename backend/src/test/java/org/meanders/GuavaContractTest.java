// REQ: REQ-15-010
// REQ: REQ-15-122
// REQ: REQ-29-023
// REQ: REQ-33-007
package org.meanders;

import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.google.common.testing.EqualsTester;
import com.google.common.testing.NullPointerTester;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import org.jspecify.annotations.NullUnmarked;
import org.jspecify.annotations.Nullable;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.ExemplarDecision;
import org.meanders.kernel.ExemplarScore;
import org.meanders.kernel.core.CanonicalUrl;
import org.meanders.kernel.core.ContentType;
import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.core.DerivationKey;
import org.meanders.kernel.core.PageKey;
import org.meanders.kernel.core.PostId;
import org.meanders.kernel.core.RunId;
import org.meanders.kernel.core.SchemaVersion;
import org.meanders.kernel.core.Score;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.core.ThreadId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;
import org.meanders.kernel.error.FailureClass;
import org.meanders.kernel.error.Result;
import org.meanders.kernel.snapshot.TimeWindow;
import org.meanders.observability.api.IncidentKey;
import org.meanders.security.api.Ed25519Signature;
import org.meanders.security.api.RedactedSecret;
import org.meanders.settings.api.ChangePrincipal;
import org.meanders.settings.api.ChangePrincipal.Role;
import org.meanders.settings.api.EntityTag;
import org.meanders.settings.api.SettingPolicy;
import org.meanders.settings.api.SettingPolicy.ChangeAuthority;
import org.meanders.settings.api.SettingPolicy.RangeStatus;
import org.meanders.settings.api.SettingPolicy.RestartPolicy;
import org.meanders.settings.api.SettingValue.DecimalVal;
import org.meanders.settings.api.WeekendTime;
import org.meanders.settings.internal.M110KillSwitchRegistry;

/** Guava EqualsTester and NullPointerTester contract gates (ADR-0104). */
class GuavaContractTest {

    private static final SiteId SITE_A = SiteId.parse(
            "11111111-1111-4111-8111-111111111111");
    private static final SiteId SITE_B = SiteId.parse(
            "22222222-2222-4222-8222-222222222222");
    private static final ErrorCode ERR_CODE = ErrorCode.of("kernel.test.err");

    @Test
    void equalsTesterValidatesKernelValueAndErrorContracts() {
        new EqualsTester()
                .addEqualityGroup(new Score(0.0), new Score(-0.0))
                .addEqualityGroup(new Score(0.75), new Score(0.75))
                .testEquals();
        new EqualsTester()
                .addEqualityGroup(
                        PageKey.firstPage(SITE_A, ContentType.THREAD, 42L),
                        new PageKey(SITE_A, ContentType.THREAD, 42L, 1))
                .addEqualityGroup(
                        new PageKey(SITE_B, ContentType.THREAD, 42L, 2))
                .testEquals();
        new EqualsTester()
                .addEqualityGroup(
                        CanonicalUrl.parse("https://example.com/threads/a.1/"),
                        new CanonicalUrl("https://example.com/threads/a.1/"))
                .addEqualityGroup(
                        CanonicalUrl.parse("https://example.com/threads/b.2/"))
                .testEquals();
        new EqualsTester()
                .addEqualityGroup(
                        ErrorMetadata.of("k", "v"),
                        ErrorMetadata.of(Map.of("k", "v")))
                .addEqualityGroup(ErrorMetadata.empty())
                .testEquals();
        new EqualsTester()
                .addEqualityGroup(Result.ok("a"), new Result.Ok<>("a"))
                .addEqualityGroup(Result.err(
                        new DomainError.Validation(ERR_CODE, "bad")))
                .testEquals();
    }

    @Test
    void equalsTesterValidatesSecurityAndSettingsContracts() {
        byte[] sig = new byte[64];
        sig[0] = 7;
        byte[] sigDiff = new byte[64];
        new EqualsTester()
                .addEqualityGroup(
                        new Ed25519Signature("k1", "meanders:test", sig),
                        new Ed25519Signature(
                                "k1", "meanders:test", sig.clone()))
                .addEqualityGroup(
                        new Ed25519Signature("k1", "meanders:test", sigDiff))
                .testEquals();
        new EqualsTester()
                .addEqualityGroup(
                        RedactedSecret.ofUtf8("tok"),
                        RedactedSecret.ofBytes("tok".getBytes(
                                StandardCharsets.UTF_8)))
                .addEqualityGroup(RedactedSecret.ofUtf8("other"))
                .testEquals();
        new EqualsTester()
                .addEqualityGroup(
                        new DecimalVal(new BigDecimal("13.0")),
                        new DecimalVal(new BigDecimal("13.00")))
                .addEqualityGroup(new DecimalVal(new BigDecimal("14.0")))
                .testEquals();
        new EqualsTester()
                .addEqualityGroup(
                        EntityTag.strong(1L),
                        EntityTag.parse("\"1\"").orElseThrow())
                .addEqualityGroup(EntityTag.weak(1L))
                .testEquals();
    }

    @Test
    void equalsTesterValidatesIncidentKeyNormalization() {
        new EqualsTester()
                .addEqualityGroup(
                        IncidentKey.of("settings", ERR_CODE,
                                FailureClass.INVALID_INPUT, "loc-1"),
                        IncidentKey.of("settings", ERR_CODE,
                                FailureClass.INVALID_INPUT, "loc-2"))
                .addEqualityGroup(IncidentKey.of("settings", ERR_CODE,
                        FailureClass.INVALID_INPUT, "other-loc"))
                .testEquals();
    }

    @Test
    void equalsTesterCatchesBrokenEqualsContract() {
        assertThatThrownBy(() -> new EqualsTester()
                .addEqualityGroup(
                        new BrokenEquals("x"), new BrokenEquals("x"))
                .testEquals())
                .isInstanceOf(AssertionError.class);
    }

    @Test
    void nullPointerTesterValidatesCoreContractsAndCatchesMissingGuard() {
        NullPointerTester tester = configuredTester();
        tester.testAllPublicConstructors(PageKey.class);
        tester.testAllPublicStaticMethods(PageKey.class);
        tester.testAllPublicStaticMethods(ErrorMetadata.class);
        tester.testAllPublicStaticMethods(IncidentKey.class);
        tester.testAllPublicStaticMethods(Result.class);
        tester.testAllPublicInstanceMethods(new M110KillSwitchRegistry());
        tester.testAllPublicInstanceMethods(
                PageKey.firstPage(SITE_A, ContentType.THREAD, 1L));
        tester.testAllPublicInstanceMethods(EntityTag.strong(1L));
        tester.testAllPublicInstanceMethods(
                new WeekendTime(java.time.DayOfWeek.SUNDAY, LocalTime.NOON));

        assertThatThrownBy(() -> tester.testAllPublicInstanceMethods(
                new MissingNullGuard()))
                .isInstanceOf(AssertionError.class);
    }

    private static NullPointerTester configuredTester() {
        Instant now = Instant.parse("2026-12-06T00:00:00Z");
        var policy = new SettingPolicy(
                ChangeAuthority.OWNER, RestartPolicy.HOT, RangeStatus.APPROVED);
        return new NullPointerTester()
                .setDefault(String.class, "settings")
                .setDefault(SiteId.class, SITE_A)
                .setDefault(RunId.class, new RunId(UUID.randomUUID()))
                .setDefault(ThreadId.class, new ThreadId(1L))
                .setDefault(PostId.class, new PostId(1L))
                .setDefault(PageKey.class,
                        PageKey.firstPage(SITE_A, ContentType.THREAD, 1L))
                .setDefault(CanonicalUrl.class,
                        CanonicalUrl.parse("https://example.com/threads/a.1/"))
                .setDefault(CorrelationId.class, new CorrelationId("corr-1"))
                .setDefault(DerivationKey.class, DerivationKey.of("seed"))
                .setDefault(SchemaVersion.class, SchemaVersion.V1)
                .setDefault(Score.class, new Score(0.5))
                .setDefault(ExemplarScore.class, new ExemplarScore(0.5))
                .setDefault(ExemplarDecision.class,
                        new ExemplarDecision.Accepted(new ExemplarScore(0.5)))
                .setDefault(ErrorCode.class, ERR_CODE)
                .setDefault(ErrorMetadata.class, ErrorMetadata.empty())
                .setDefault(DomainError.class,
                        new DomainError.Validation(ERR_CODE, "invalid"))
                .setDefault(TimeWindow.class, new TimeWindow(now, now))
                .setDefault(RedactedSecret.class, RedactedSecret.ofUtf8("sec"))
                .setDefault(ChangePrincipal.class, new ChangePrincipal(
                        Role.OWNER, "owner-1", "webauthn", null, null))
                .setDefault(SettingPolicy.Meta.class,
                        new SettingPolicy.Meta("count", policy))
                .setDefault(EntityTag.class, EntityTag.strong(1L))
                .setDefault(Clock.class, Clock.fixed(now, ZoneOffset.UTC))
                .setDefault(Instant.class, now)
                .setDefault(LocalDate.class, LocalDate.of(2026, 12, 6))
                .setDefault(LocalTime.class, LocalTime.NOON);
    }

    private static final class BrokenEquals {
        private final String value;

        private BrokenEquals(String value) {
            this.value = value;
        }

        @Override
        public boolean equals(@Nullable Object other) {
            return this == other;
        }

        @Override
        public int hashCode() {
            return Objects.hashCode(value);
        }
    }

    @NullUnmarked
    public static final class MissingNullGuard {
        public int acceptNullSilently(String input) {
            return Objects.hashCode(input);
        }
    }
}
