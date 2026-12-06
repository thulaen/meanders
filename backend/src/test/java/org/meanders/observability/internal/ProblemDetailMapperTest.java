// REQ: REQ-28-009
package org.meanders.observability.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.CorrelationId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.observability.api.ProblemDetail;
import org.meanders.observability.api.Redactor;
import org.meanders.security.api.RedactedSecret;
import org.meanders.security.api.SecretStore;

/** Tests for ProblemDetail and exhaustive DefaultProblemDetailMapper. */
class ProblemDetailMapperTest {

    private static final String SECRET = "secret-bearer-token-99";
    private static final Redactor REDACTOR = new AllowlistRedactor(
            SecretStore.of(
                    Map.of("api.tok", RedactedSecret.ofUtf8(SECRET)),
                    Set.of("private-host.invalid")));

    @Test
    void mapsAllElevenSealedDomainErrorSubtypesExhaustively() {
        DefaultProblemDetailMapper m = new DefaultProblemDetailMapper(REDACTOR);
        ErrorCode code = ErrorCode.of("xenforo.sync.failed");
        CorrelationId cid = new CorrelationId("cid-" + SECRET);
        String leak = "failed on " + SECRET + " at private-host.invalid";
        List<DomainError> errors = List.of(
                new DomainError.Validation(code, leak),
                new DomainError.NotFound(code, leak),
                new DomainError.Conflict(code, leak),
                new DomainError.AuthFailed(code, leak),
                new DomainError.PolicyDenied(code, leak),
                new DomainError.RateLimited(code, leak),
                new DomainError.ResourceExhausted(code, leak),
                new DomainError.ExternalUnavailable(code, leak),
                new DomainError.Transient(code, leak),
                new DomainError.Internal(code, leak),
                new DomainError.Unknown(code, leak));
        int[] st = {400, 404, 409, 401, 403, 429, 503, 503, 503, 500, 500};
        boolean[] ret = {false, false, false, false, false, true, true, true,
                true, false, false};
        for (int i = 0; i < errors.size(); i++) {
            ProblemDetail pd = m.map("xenforo", errors.get(i), "op", cid);
            assertThat(pd.status()).isEqualTo(st[i]);
            assertThat(pd.retryable()).isEqualTo(ret[i]);
            assertThat(pd.eventCode()).isEqualTo(code.value());
            assertThat(pd.correlationId()).doesNotContain(SECRET);
            assertThat(pd.incidentId()).hasSize(64);
            assertThat(pd.detail()).doesNotContain(SECRET, "private-host");
            assertThat(pd.toJson()).contains("\"status\":" + st[i],
                    "\"event_code\":\"" + code.value() + "\"",
                    "\"incident_id\":\"" + pd.incidentId() + "\"");
        }
        assertThat(DomainError.class.getPermittedSubclasses()).hasSize(11);
        assertThat(m.map("x", errors.get(0), "op", cid).detail())
                .isEqualTo("failed on [REDACTED] at [REDACTED]");
        assertThat(m.map("x", errors.get(9), "op", cid).detail())
                .isEqualTo("Internal processing error");
        assertThat(m.map("x", errors.get(10), "op", cid).detail())
                .isEqualTo("Unexpected failure occurred");
    }

    @Test
    void fallsBackWhenRedactedDetailIsBlankAndEscapesJson() {
        Redactor blanking = new Redactor() {
            @Override public String redactText(String in) { return "   "; }
            @Override public Map<String, String> redactFields(
                    Map<String, String> in, Set<String> allow) {
                return Map.of();
            }
        };
        DefaultProblemDetailMapper mapper =
                new DefaultProblemDetailMapper(blanking);
        ProblemDetail pd = mapper.map("obs",
                new DomainError.Validation(ErrorCode.of("obs.bad"), "bad"),
                "loc", new CorrelationId("c-1"));
        assertThat(pd.detail()).isEqualTo("Validation failed");
        assertThat(pd.correlationId()).isEqualTo("[REDACTED]");

        ProblemDetail escaped = new ProblemDetail(
                "urn:meanders:error:obs.esc", "Bad \"Title\"\\x", 400,
                "a\"b\\c\u001f ~\u007f\u009f\u00a0\u2028\u2029\uD800z",
                "obs.esc", "a".repeat(64), "c-2", false);
        assertThat(escaped.toJson()).isEqualTo(
                "{\"type\":\"urn:meanders:error:obs.esc\","
                        + "\"title\":\"Bad \\\"Title\\\"\\\\x\","
                        + "\"status\":400,"
                        + "\"detail\":\"a\\\"b\\\\c  ~  \u00a0   z\","
                        + "\"event_code\":\"obs.esc\","
                        + "\"incident_id\":\"" + "a".repeat(64) + "\","
                        + "\"correlation_id\":\"c-2\","
                        + "\"retryable\":false}");
    }

    @Test
    void validatesProblemDetailBoundsAndRequiredFields() {
        String key = "a".repeat(64);
        assertThat(new ProblemDetail(
                "urn:x", "t", 599, "d", "e", key, "c", true).status())
                .isEqualTo(599);
        assertThatThrownBy(() -> new ProblemDetail(
                "urn:x", "t", 399, "d", "e", key, "c", false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ProblemDetail(
                "urn:x", "t", 600, "d", "e", key, "c", false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ProblemDetail(
                "  ", "t", 400, "d", "e", key, "c", false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ProblemDetail(
                "urn:x", " ", 400, "d", "e", key, "c", false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ProblemDetail(
                "urn:x", "t", 400, "", "e", key, "c", false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ProblemDetail(
                "urn:x", "t", 400, "d", " ", key, "c", false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ProblemDetail(
                "urn:x", "t", 400, "d", "e", " ", "c", false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ProblemDetail(
                "urn:x", "t", 400, "d", "e", key, " ", false))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
