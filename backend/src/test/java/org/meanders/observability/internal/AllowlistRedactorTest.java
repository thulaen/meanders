// REQ: REQ-12-046
// REQ: REQ-28-009
package org.meanders.observability.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.meanders.observability.api.Redactor;
import org.meanders.security.api.RedactedSecret;
import org.meanders.security.api.SecretStore;

/** Tests for AllowlistRedactor and multi-encoding BlocklistMatcher. */
class AllowlistRedactorTest {

    private static final String SECRET = "super-secret-value-42";
    private static final String PLUS_SECRET = "sec+ret";
    private static final String LONG_SECRET = "k".repeat(72);
    private static final String DOMAIN = "synth-forum.invalid";
    private static final String PREFIX_TERM = "synth";
    private static final String IDN_DOMAIN = "münchen.invalid";
    private static final String SUB_IDN = "sub.münchen.invalid";
    private static final String IDN_TLD = "forum.рф";
    private static final String IDN_PUNY = "xn--mnchen-3ya.invalid";
    private static final String PREFIX_TAIL = "sk-live123456/secret-tail";

    private static SecretStore sampleStore() {
        return SecretStore.of(
                Map.of(
                        "xenforo.key", RedactedSecret.ofUtf8(SECRET),
                        "plus.key", RedactedSecret.ofUtf8(PLUS_SECRET),
                        "long.key", RedactedSecret.ofUtf8(LONG_SECRET),
                        "tail.key", RedactedSecret.ofUtf8(PREFIX_TAIL),
                        "short3.key", RedactedSecret.ofUtf8("xyz"),
                        "tiny.key", RedactedSecret.ofUtf8("ab")),
                Set.of(DOMAIN, PREFIX_TERM, SUB_IDN, IDN_DOMAIN,
                        IDN_TLD, "xy"));
    }

    private static String percentEncodeAll(String raw) {
        StringBuilder sb = new StringBuilder();
        for (byte b : raw.getBytes(StandardCharsets.UTF_8)) {
            sb.append(String.format(Locale.ROOT, "%%%02x", b & 0xFF));
        }
        return sb.toString();
    }

    @Test
    void scrubsOAuthTokensHeadersPemKeysEmailsAndUserFields() {
        Redactor r = new AllowlistRedactor(sampleStore());
        String msg = "GET /cb?code=auth123&state=st99&access_token=at1"
                + "&refresh_token=rt2&client_secret=cs3 "
                + "Authorization: Bearer tok.abc.def "
                + "X-Api-Key: k99999999 "
                + "Basic dXNlcjpwYXNz "
                + "jwt=eyJhbGciOi.eyJzdWIiOi.SflKxwRJ "
                + "key sk-live123456789 "
                + "contact alice.smith@host.invalid "
                + "username=\"alice smith\" title='Private Thread'\r\n"
                + "-----BEGIN PRIVATE KEY-----\nABC123\n"
                + "-----END PRIVATE KEY-----";

        String out = r.redactText(msg);
        assertThat(out)
                .doesNotContain("auth123", "st99", "at1", "rt2", "cs3")
                .doesNotContain("tok.abc.def", "k99999999", "dXNlcjpwYXNz")
                .doesNotContain("eyJhbGciOi", "sk-live123456789")
                .doesNotContain("alice.smith@host.invalid", "alice smith")
                .doesNotContain("Private Thread", "ABC123", "\r", "\n")
                .contains("code=[REDACTED]", "state=[REDACTED]");
    }

    @Test
    void scrubsBlocklistAndSecretsAcrossAllEncodingsAndSortOrder() {
        Redactor r = new AllowlistRedactor(sampleStore());
        String pct = percentEncodeAll(DOMAIN);
        String pctPlus = percentEncodeAll(PLUS_SECRET);
        String dblPct = percentEncodeAll(pct);
        String b64 = Base64.getEncoder().encodeToString(
                SECRET.getBytes(StandardCharsets.UTF_8));
        String b64Url = Base64.getUrlEncoder().withoutPadding().encodeToString(
                DOMAIN.getBytes(StandardCharsets.UTF_8));
        String shifted3 = "abc" + b64 + "d";
        String minB64 = Base64.getUrlEncoder().withoutPadding().encodeToString(
                "xyz123".getBytes(StandardCharsets.UTF_8));
        String upper = DOMAIN.toUpperCase(Locale.ROOT);

        assertThat(r.redactText(DOMAIN)).isEqualTo("[REDACTED]");
        assertThat(r.redactText("plain " + SECRET + " " + upper + " xyz ab"))
                .doesNotContain(SECRET, DOMAIN, upper, "xyz")
                .contains("[REDACTED]", "ab");
        assertThat(r.redactText("long " + LONG_SECRET))
                .doesNotContain(LONG_SECRET);
        assertThat(r.redactText("url https://h.invalid/q=" + pct + " ok"))
                .doesNotContain(pct, DOMAIN).contains("[REDACTED]", "ok");
        assertThat(r.redactText("plus " + pctPlus + " ok"))
                .doesNotContain(pctPlus, PLUS_SECRET).contains("[REDACTED]");
        assertThat(r.redactText("dbl " + dblPct + " ok"))
                .doesNotContain(dblPct, DOMAIN).contains("[REDACTED]", "ok");
        assertThat(r.redactText("idn " + IDN_PUNY + " and " + IDN_DOMAIN))
                .doesNotContain(IDN_PUNY, IDN_DOMAIN).contains("[REDACTED]");
        assertThat(r.redactText("b64 " + b64 + " " + b64Url + " " + shifted3))
                .doesNotContain(b64, b64Url, SECRET, DOMAIN);
        assertThat(r.redactText("min " + minB64 + " tail"))
                .isEqualTo("min [REDACTED] tail");
        assertThat(r.redactText("off3 xxx" + minB64))
                .isEqualTo("off3 [REDACTED]");
    }

    @Test
    void scrubsJsonKeysCookiesAndAuthSchemesAndIsIdempotent() {
        Redactor r = new AllowlistRedactor(sampleStore());
        String json = "{\"access_token\":\"at999\",\"refresh_token\":\"rt888\""
                + ",\"client_secret\":\"cs777\",\"code\":\"c1\""
                + ",\"state\":\"s1\",\"username\":\"alice\""
                + ",\"title\":\"Private \\\"T\\\"\",\"X-Api-Key\":\"k999\""
                + ",\"Cookie\":\"a=1; xf_session=s2\",\"status\":200}";
        assertThat(r.redactText(json))
                .doesNotContain("at999", "rt888", "cs777", "c1", "s1",
                        "alice", "Private", "k999", "xf_session", "s2")
                .contains("\"status\":200");

        String cookie = "Cookie: theme=dark; xf_session=SENS; xf_user=42%2CREM";
        assertThat(r.redactText(cookie))
                .doesNotContain("SENS", "42%2CREM", "xf_session", "xf_user");
        String auth = "Authorization: Token my_sec_tok Authorization: Digest "
                + "username=\"u1\", response=\"deadbeef\"";
        assertThat(r.redactText(auth))
                .doesNotContain("my_sec_tok", "u1", "deadbeef");

        String once = r.redactText("code=auth123");
        assertThat(once).isEqualTo("code=[REDACTED]");
        assertThat(r.redactText(once)).isEqualTo(once);
    }

    @Test
    void scrubsSubdomainsShortAndUrlBase64AndPunycode() {
        Redactor r = new AllowlistRedactor(sampleStore());
        String b64Puny = Base64.getEncoder().withoutPadding().encodeToString(
                IDN_PUNY.getBytes(StandardCharsets.UTF_8));
        String urlB64 = Base64.getEncoder().encodeToString(
                "my~super-secret-value-42".getBytes(StandardCharsets.UTF_8))
                .replace("+", "%2B").replace("/", "%2F").replace("=", "%3D");
        assertThat(r.redactText(b64Puny + " %78n--mnchen-3ya.invalid "
                + "xn%2d%2dmnchen-3ya.invalid " + urlB64 + " "
                + "c3ludGg= c3ludGg eHl6 XN--MNCHEN-3YA.INVALID"))
                .doesNotContain(b64Puny, "mnchen", "MNCHEN", urlB64,
                        "c3ludGg", "eHl6")
                .contains("[REDACTED]");
        assertThat(r.redactText("https://sub.xn--mnchen-3ya.invalid/ "
                + "https://forum.xn--p1ai/ " + PREFIX_TAIL
                + " ya29.tok123456 GOCSPX-sec123456"))
                .doesNotContain("mnchen", "p1ai", "secret-tail",
                        "ya29.", "GOCSPX-");
    }

    @Test
    void preservesSafeTextAcrossAllEncodings() {
        Redactor r = new AllowlistRedactor(sampleStore());
        String safePct = "price=$100%20benign%ZZ%2+ü€";
        String safePuny = "host=xn--bcher-kva.invalid";
        String safeB64 = "chunk=QUJDREVGR0hJSktMTU5PUA==";
        String shortB64 = "short=QUJDREV=";
        String unicodeCase = "İ" + DOMAIN + "İ";

        assertThat(r.redactText(safePct)).isEqualTo(safePct);
        assertThat(r.redactText(safePuny)).isEqualTo(safePuny);
        assertThat(r.redactText(safeB64)).isEqualTo(safeB64);
        assertThat(r.redactText(shortB64)).isEqualTo(shortB64);
        assertThat(r.redactText(unicodeCase))
                .doesNotContain(DOMAIN).contains("[REDACTED]");
    }

    @Test
    void exercisesRfc3492PunycodeVectorsAndBoundaries() {
        assertThat(BlocklistMatcher.decodePunycodeHost(IDN_PUNY))
                .isEqualTo(IDN_DOMAIN);
        assertThat(BlocklistMatcher.decodePunycodeHost("xn--e1afmkfd.invalid"))
                .isEqualTo("пример.invalid");
        assertThat(BlocklistMatcher.decodePunycodeHost(
                "xn--wgv71a119e.invalid")).isEqualTo("日本語.invalid");
        assertThat(BlocklistMatcher.decodePunycodeHost(
                "xn--fiq228c5hs.invalid")).isEqualTo("中文网.invalid");
        assertThat(BlocklistMatcher.decodePunycodeHost(
                "xn--ihqwcrb4cv8a8dqg056pqjye.invalid"))
                .isEqualTo("他们为什么不说中文.invalid");
        String max63 = "xn--" + "a".repeat(62) + "-";
        assertThat(BlocklistMatcher.decodePunycodeHost(max63))
                .isEqualTo("a".repeat(62));
        for (String bad : new String[] {
                "xn--", "xn--" + "a".repeat(64), "xn--99", "xn--/",
                "xn--:", "xn--{", "xn--9999999", "xn--zzzz",
                "xn--99999a"
        }) {
            assertThat(BlocklistMatcher.decodePunycodeHost(bad))
                    .isEqualTo(bad);
        }
    }

    @Test
    void emptyBlocklistAndTruncationAndControlBoundariesWork() {
        SecretStore emptyStore = SecretStore.of(Map.of(), Set.of());
        Redactor empty = new AllowlistRedactor(emptyStore, 64);
        assertThat(empty.redactText(
                "a\u001f ~\u007f\u009f\u00a0\u2028\u2029b"))
                .isEqualTo("a  ~  \u00a0  b");
        assertThat(empty.redactText("a".repeat(64))).isEqualTo("a".repeat(64));
        assertThat(empty.redactText("a".repeat(65)))
                .isEqualTo("a".repeat(61) + "...");

        Redactor maxCap = new AllowlistRedactor(
                emptyStore, AllowlistRedactor.MAX_INPUT_LENGTH);
        String exactMax = "q".repeat(AllowlistRedactor.MAX_INPUT_LENGTH);
        String overMax = exactMax + "Z";
        assertThat(maxCap.redactText(exactMax)).isEqualTo(exactMax);
        assertThat(maxCap.redactText(overMax)).isEqualTo(exactMax);
        assertThat(empty.toString())
                .contains("AllowlistRedactor[maxOutputLength=64")
                .contains("BlocklistMatcher[terms=0]")
                .doesNotContain(SECRET);
    }

    @Test
    void redactFieldsEnforcesStrictAllowlistAndDropsUnknownOrUnsafeKeys() {
        Redactor r = new AllowlistRedactor(sampleStore());
        Map<String, String> raw = Map.of(
                "event_code", "obs.test",
                "correlation_id", "cid-1",
                "module", "obs " + SECRET,
                "forum_body", "private text",
                "signed_payload", "raw-sig",
                "", "empty-key",
                "bad key!", "unsafe-key");

        Map<String, String> bundle = r.diagnosticBundle(raw);
        assertThat(bundle)
                .containsOnlyKeys("event_code", "correlation_id", "module");
        assertThat(bundle.get("module"))
                .doesNotContain(SECRET).contains("[REDACTED]");

        Map<String, String> custom = r.redactFields(
                raw, Set.of("event_code", "", "bad key!"));
        assertThat(custom).containsOnlyKeys("event_code");
    }

    @Test
    void validatesConstructorBoundsAndDecodePercentEdgeCases() {
        SecretStore store = sampleStore();
        assertThatThrownBy(() -> new AllowlistRedactor(store, 63))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new AllowlistRedactor(
                store, AllowlistRedactor.MAX_INPUT_LENGTH + 1))
                .isInstanceOf(IllegalArgumentException.class);

        assertThat(BlocklistMatcher.decodePercent("a+b%20c%2G%G2%00%1%"))
                .isEqualTo("a b c%2G%G2\u0000%1%");
        assertThat(BlocklistMatcher.decodePercent("x%20"))
                .isEqualTo("x ");
        assertThat(BlocklistMatcher.decodePercent("€€€%20"))
                .isEqualTo("€€€ ");
        assertThat(BlocklistMatcher.decodePercent("ab€"))
                .isEqualTo("ab€");
    }
}
