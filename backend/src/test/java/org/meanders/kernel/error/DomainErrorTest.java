// REQ: REQ-25-006
// REQ: REQ-28-001
package org.meanders.kernel.error;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.Provide;
import org.jspecify.annotations.NullUnmarked;
import org.junit.jupiter.api.Test;

/** Unit and jqwik property tests for FailureClass, ErrorCode, DomainError. */
class DomainErrorTest {

    private static final ErrorCode CODE = ErrorCode.of("TEST_ERROR_01");

    @Test
    void failureClassRetryableMatchesPart28SingleLayerRule() {
        assertThat(FailureClass.values()).hasSize(8);
        for (FailureClass fc : FailureClass.values()) {
            boolean expectedRetry = fc == FailureClass.TRANSIENT
                    || fc == FailureClass.RESOURCE_EXHAUSTION;
            assertThat(fc.isRetryable()).isEqualTo(expectedRetry);
            assertThat(fc.wireName()).isNotBlank();
        }
        assertThat(FailureClass.TRANSIENT.wireName()).isEqualTo("transient");
        assertThat(FailureClass.SOURCE_GONE.wireName())
                .isEqualTo("source_gone");
        assertThat(FailureClass.AUTH_OR_PERMISSION.wireName())
                .isEqualTo("auth_or_permission");
        assertThat(FailureClass.INVALID_INPUT.wireName())
                .isEqualTo("invalid_input");
        assertThat(FailureClass.POLICY_MISMATCH.wireName())
                .isEqualTo("policy_mismatch");
        assertThat(FailureClass.RESOURCE_EXHAUSTION.wireName())
                .isEqualTo("resource_exhaustion");
        assertThat(FailureClass.INTERNAL_DEFECT.wireName())
                .isEqualTo("internal_defect");
        assertThat(FailureClass.UNKNOWN.wireName()).isEqualTo("unknown");
    }

    @Test
    void errorCodeEnforcesAsciiFormatAndLengthBounds() {
        assertThat(ErrorCode.of("AZ").value()).isEqualTo("AZ");
        assertThat(ErrorCode.of("a0").value()).isEqualTo("a0");
        assertThat(ErrorCode.of("z9").value()).isEqualTo("z9");
        assertThat(ErrorCode.of("xenforo.sync.rate_limited").value())
                .isEqualTo("xenforo.sync.rate_limited");
        String max = "a" + "AzZ09_.-".repeat(7) + "A012349";
        assertThat(max).hasSize(ErrorCode.MAX_LENGTH);
        assertThat(ErrorCode.of(max).value()).isEqualTo(max);
        assertThat(ErrorCode.of("TAINTED_SESSION_MUTATION_BLOCKED").value())
                .isEqualTo("TAINTED_SESSION_MUTATION_BLOCKED");

        for (String bad : List.of("", "A", "A".repeat(65), "0A", "@A", "[A",
                "`a", "{a", "A.", "A-", "A_", "A/", "A:", "A!B", "A/B", "A:B",
                "A@B", "A[B", "A`B", "A{B", "A B", "A\nB", "A\u007FB")) {
            assertThatThrownBy(() -> ErrorCode.of(bad))
                    .as("invalid code %s", bad)
                    .isInstanceOf(IllegalArgumentException.class);
        }
    }

    @Test
    void errorMetadataCopiesDefensivelyAndEnforcesBounds() {
        assertThat(ErrorMetadata.empty().isEmpty()).isTrue();
        assertThat(ErrorMetadata.empty().size()).isZero();
        assertThat(ErrorMetadata.of(Map.of())).isSameAs(ErrorMetadata.empty());

        Map<String, String> src = new HashMap<>();
        src.put("integration", "xenforo");
        src.put("aAzZ09_.-", "");
        ErrorMetadata meta = ErrorMetadata.of(src);
        src.put("mutated", "yes");

        assertThat(meta.isEmpty()).isFalse();
        assertThat(meta.size()).isEqualTo(2);
        assertThat(meta.get("integration")).contains("xenforo");
        assertThat(meta.get("aAzZ09_.-")).contains("");
        assertThat(meta.get("missing")).isEmpty();
        assertThat(meta.asMap()).containsOnlyKeys("integration", "aAzZ09_.-");
        assertThatThrownBy(() -> meta.asMap().put("x", "y"))
                .isInstanceOf(UnsupportedOperationException.class);

        ErrorMetadata same = ErrorMetadata.of(
                Map.of("integration", "xenforo", "aAzZ09_.-", ""));
        ErrorMetadata diff = ErrorMetadata.of("integration", "gsc");
        Object alias = meta;
        assertThat(meta).isEqualTo(alias).isEqualTo(same).isNotEqualTo(diff)
                .isNotEqualTo("not-meta").isNotEqualTo(null);
        assertThat(meta.hashCode()).isEqualTo(same.hashCode())
                .isEqualTo(meta.asMap().hashCode())
                .isNotEqualTo(diff.hashCode());
        assertThat(meta.toString()).contains("xenforo");
    }

    @Test
    void errorMetadataRejectsNullOverflowAndUnsafeCharacters() {
        Map<String, String> exactMax = new HashMap<>();
        for (int i = 0; i < ErrorMetadata.MAX_ENTRIES; i++) {
            exactMax.put("k" + i, "v".repeat(ErrorMetadata.MAX_VALUE_LENGTH));
        }
        assertThat(ErrorMetadata.of(exactMax).size())
                .isEqualTo(ErrorMetadata.MAX_ENTRIES);
        exactMax.put("overflow", "x");
        assertThatThrownBy(() -> ErrorMetadata.of(exactMax))
                .isInstanceOf(IllegalArgumentException.class);

        String maxKey = "a".repeat(ErrorMetadata.MAX_KEY_LENGTH);
        assertThat(ErrorMetadata.of(maxKey, " ~!\u00A0\u00E9").get(maxKey))
                .contains(" ~!\u00A0\u00E9");

        for (String badKey : List.of("", "a".repeat(65), "bad key", "k/1",
                "k:1", "k@1", "k[1", "k`1", "k{1")) {
            assertThatThrownBy(() -> ErrorMetadata.of(badKey, "ok"))
                    .isInstanceOf(IllegalArgumentException.class);
        }
        for (String badVal : List.of("v".repeat(257), "a\nb", "a\rb", "a\tb",
                "a\u0000b", "a\u001Fb", "a\u007Fb", "a\u0080b", "a\u009Fb",
                "a\u2028b", "a\u2029b")) {
            assertThatThrownBy(() -> ErrorMetadata.of("k", badVal))
                    .isInstanceOf(IllegalArgumentException.class);
        }
    }

    @Test
    @NullUnmarked
    void nullArgumentsAreRejectedAtRuntime() {
        assertThatThrownBy(() -> new ErrorCode(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ErrorMetadata.of(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ErrorMetadata.of(null, "v"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ErrorMetadata.of("k", null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> ErrorMetadata.empty().get(null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new DomainError.Validation(null, "ok"))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new DomainError.Validation(CODE, null))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new DomainError.Validation(CODE, "ok", null))
                .isInstanceOf(NullPointerException.class);
    }

    @Test
    void allSealedDomainErrorSubtypesSupportExhaustiveSwitch() {
        ErrorMetadata m = ErrorMetadata.of("component", "bridge");
        List<DomainError> errors = List.of(
                new DomainError.Validation(CODE, "bad input", m),
                new DomainError.NotFound(CODE, "missing item", m),
                new DomainError.Conflict(CODE, "version conflict", m),
                new DomainError.AuthFailed(
                        ErrorCode.of("BLOCKED_BY_WAF"), "waf challenge", m),
                new DomainError.PolicyDenied(
                        ErrorCode.of("TAINTED_SESSION_MUTATION_BLOCKED"),
                        "tainted session blocked", m),
                new DomainError.RateLimited(CODE, "http 429", m),
                new DomainError.ResourceExhausted(CODE, "pool full", m),
                new DomainError.ExternalUnavailable(CODE, "opa down", m),
                new DomainError.Transient(CODE, "socket timeout", m),
                new DomainError.Internal(CODE, "invariant broken", m),
                new DomainError.Unknown(CODE, "unexpected failure", m));

        assertThat(errors).hasSize(11);
        for (DomainError err : errors) {
            assertThat(err.metadata()).isEqualTo(m);
            assertThat(describe(err)).isNotBlank();
            assertThat(err.retryable())
                    .isEqualTo(err.failureClass().isRetryable());
        }
        verifyTwoArgConstructorsAndClasses();
    }

    private void verifyTwoArgConstructorsAndClasses() {
        assertThat(new DomainError.Validation(CODE, "s").failureClass())
                .isEqualTo(FailureClass.INVALID_INPUT);
        assertThat(new DomainError.NotFound(CODE, "s").failureClass())
                .isEqualTo(FailureClass.SOURCE_GONE);
        assertThat(new DomainError.Conflict(CODE, "s").failureClass())
                .isEqualTo(FailureClass.INVALID_INPUT);
        assertThat(new DomainError.AuthFailed(CODE, "s").failureClass())
                .isEqualTo(FailureClass.AUTH_OR_PERMISSION);
        assertThat(new DomainError.PolicyDenied(CODE, "s").failureClass())
                .isEqualTo(FailureClass.POLICY_MISMATCH);
        assertThat(new DomainError.RateLimited(CODE, "s").failureClass())
                .isEqualTo(FailureClass.RESOURCE_EXHAUSTION);
        assertThat(new DomainError.ResourceExhausted(CODE, "s").failureClass())
                .isEqualTo(FailureClass.RESOURCE_EXHAUSTION);
        assertThat(new DomainError.ExternalUnavailable(CODE, "s")
                .failureClass()).isEqualTo(FailureClass.TRANSIENT);
        assertThat(new DomainError.Transient(CODE, "s").failureClass())
                .isEqualTo(FailureClass.TRANSIENT);
        assertThat(new DomainError.Internal(CODE, "s").failureClass())
                .isEqualTo(FailureClass.INTERNAL_DEFECT);
        assertThat(new DomainError.Unknown(CODE, "s").failureClass())
                .isEqualTo(FailureClass.UNKNOWN);
        assertThat(new DomainError.Transient(CODE, "s").metadata())
                .isSameAs(ErrorMetadata.empty());
    }

    @Test
    void domainErrorRejectsUnsafeSummaries() {
        String max = "x".repeat(DomainError.MAX_SUMMARY_LENGTH);
        assertThat(new DomainError.Validation(CODE, max).summary())
                .isEqualTo(max);

        for (String bad : List.of("", "   ", "x".repeat(257), "line1\nline2",
                "a\rb", "a\u001Fb", "a\u007Fb", "a\u009Fb")) {
            assertThatThrownBy(() -> new DomainError.Internal(CODE, bad))
                    .isInstanceOf(IllegalArgumentException.class);
        }
        assertEverySubtypeValidatesSummary();
    }

    private void assertEverySubtypeValidatesSummary() {
        assertThatThrownBy(() -> new DomainError.Validation(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.NotFound(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.Conflict(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.AuthFailed(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.PolicyDenied(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.RateLimited(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.ResourceExhausted(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.ExternalUnavailable(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.Transient(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.Internal(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DomainError.Unknown(CODE, " "))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Property
    void validErrorCodesAlwaysConstructAndPreserveValue(
            @ForAll("validCodes") String raw) {
        ErrorCode code = ErrorCode.of(raw);
        assertThat(code.value()).isEqualTo(raw);
        DomainError err = new DomainError.Transient(code, "summary");
        assertThat(err.retryable()).isTrue();
    }

    @Provide
    Arbitrary<String> validCodes() {
        Arbitrary<String> first = Arbitraries.strings()
                .withCharRange('a', 'z').withCharRange('A', 'Z').ofLength(1);
        Arbitrary<String> mid = Arbitraries.strings()
                .withCharRange('a', 'z').withCharRange('A', 'Z')
                .withCharRange('0', '9').withChars('_', '.', '-')
                .ofMinLength(0).ofMaxLength(62);
        Arbitrary<String> last = Arbitraries.strings()
                .withCharRange('a', 'z').withCharRange('A', 'Z')
                .withCharRange('0', '9').ofLength(1);
        return first.flatMap(f -> mid.flatMap(m -> last.map(l -> f + m + l)));
    }

    private static String describe(DomainError error) {
        return switch (error) {
            case DomainError.Validation _, DomainError.Conflict _ -> "invalid";
            case DomainError.NotFound _ -> "not_found";
            case DomainError.AuthFailed _ -> "auth";
            case DomainError.PolicyDenied _ -> "policy";
            case DomainError.RateLimited _, DomainError.ResourceExhausted _ ->
                    "exhausted";
            case DomainError.ExternalUnavailable _, DomainError.Transient _ ->
                    "transient";
            case DomainError.Internal _ -> "internal";
            case DomainError.Unknown _ -> "unknown";
        };
    }
}
