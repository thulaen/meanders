// REQ: REQ-12-046
// REQ: REQ-28-009
package org.meanders.observability;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.Provide;
import org.junit.jupiter.api.Test;
import org.meanders.observability.api.Redactor;
import org.meanders.observability.internal.AllowlistRedactor;
import org.meanders.security.api.RedactedSecret;
import org.meanders.security.api.SecretStore;

/** Jazzer-compatible fuzz target and regression harness for Redactor. */
public final class RedactorFuzzTest {

    private static final String CANARY_SECRET = "canary-example-value";
    private static final String CANARY_DOMAIN = "synth-private.invalid";
    private static final String CANARY_IDN = "münchen.invalid";
    private static final String CANARY_PUNY = "xn--mnchen-3ya.invalid";
    private static final Redactor REDACTOR = new AllowlistRedactor(
            SecretStore.of(
                    Map.of("canary.api", RedactedSecret.ofUtf8(CANARY_SECRET)),
                    Set.of(CANARY_DOMAIN, CANARY_IDN)),
            512);

    /** Jazzer fuzzing entry point: never throws, bounded, zero secret leak. */
    public static void fuzzerTestOneInput(byte[] data) {
        String raw = new String(data, StandardCharsets.UTF_8);
        String out = REDACTOR.redactText(raw);
        if (out.length() > 512) {
            throw new AssertionError("Redactor output exceeded max bound");
        }
        assertNoControlChars(out);
        assertZeroLeak(out, CANARY_SECRET);
        assertZeroLeak(out, CANARY_DOMAIN);
        assertZeroLeak(out, CANARY_IDN);
        assertZeroLeak(out, CANARY_PUNY);
    }

    private static void assertNoControlChars(String out) {
        for (int i = 0; i < out.length(); i++) {
            char c = out.charAt(i);
            if (c < 0x20 || (c >= 0x7F && c <= 0x9F)
                    || c == '\u2028' || c == '\u2029') {
                throw new AssertionError("Control char leaked at " + i);
            }
        }
    }

    private static void assertZeroLeak(String out, String token) {
        String lowOut = out.toLowerCase(Locale.ROOT);
        String lowTok = token.toLowerCase(Locale.ROOT);
        if (lowOut.contains(lowTok)) {
            throw new AssertionError("Leaked plaintext token");
        }
        String b64 = Base64.getEncoder()
                .withoutPadding()
                .encodeToString(token.getBytes(StandardCharsets.UTF_8));
        if (out.contains(b64)) {
            throw new AssertionError("Leaked Base64 token");
        }
    }

    private static String percentAll(String raw) {
        StringBuilder sb = new StringBuilder();
        for (byte b : raw.getBytes(StandardCharsets.UTF_8)) {
            sb.append(String.format(Locale.ROOT, "%%%02x", b & 0xFF));
        }
        return sb.toString();
    }

    @Property(tries = 250)
    void arbitraryBytesNeverCrashOrLeak(@ForAll byte[] data) {
        fuzzerTestOneInput(data);
    }

    @Property(tries = 150)
    void injectedCanaryInAnyEncodingNeverLeaks(
            @ForAll("safePadding") String prefix,
            @ForAll("safePadding") String suffix) {
        String urlEnc = percentAll(CANARY_SECRET);
        String dblEnc = percentAll(urlEnc);
        String b64 = Base64.getEncoder().encodeToString(
                CANARY_SECRET.getBytes(StandardCharsets.UTF_8));
        String b64Url = Base64.getUrlEncoder().withoutPadding().encodeToString(
                CANARY_DOMAIN.getBytes(StandardCharsets.UTF_8));

        for (String payload : new String[] {
                prefix + CANARY_SECRET + suffix,
                prefix + CANARY_SECRET.toUpperCase(Locale.ROOT) + suffix,
                prefix + urlEnc + suffix,
                prefix + dblEnc + suffix,
                prefix + b64 + suffix,
                prefix + b64Url + suffix,
                prefix + CANARY_PUNY + suffix,
                prefix + "xx" + b64 + "yy" + suffix
        }) {
            fuzzerTestOneInput(payload.getBytes(StandardCharsets.UTF_8));
        }
    }

    @Provide
    Arbitrary<String> safePadding() {
        return Arbitraries.strings().ascii().ofMinLength(0).ofMaxLength(24);
    }

    @Test
    void regressionCorpusHandlesAdversarialPayloads() {
        String[] corpus = {
                "",
                "%ZZ%2%G0$1\\1" + CANARY_SECRET,
                "İİİ" + CANARY_DOMAIN + "İİİ",
                "a".repeat(32_000) + CANARY_SECRET,
                "\r\n\u0000\u007f\u2028\u2029" + CANARY_DOMAIN,
                "https://cb.invalid/?code=abc&state=xyz&access_token=tok99",
                "eG4tLW1uY2hlbi0zeWEuaW52YWxpZA",
                "%78n--mnchen-3ya.invalid",
                "{\"access_token\":\"tok99\",\"X-Api-Key\":\"k9\"}",
                "Cookie: theme=dark; xf_session=tok99; xf_user=42",
                "-----BEGIN PRIVATE KEY-----\nMIIEvA\n-----END PRIVATE KEY-----"
        };
        for (String item : corpus) {
            fuzzerTestOneInput(item.getBytes(StandardCharsets.UTF_8));
            assertThat(REDACTOR.redactText(item)).doesNotContain("tok99");
        }
    }
}
