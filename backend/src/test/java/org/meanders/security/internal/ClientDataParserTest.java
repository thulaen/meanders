// REQ: REQ-13-020
// REQ: REQ-13-066
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.internal;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.WebAuthnVerifier;

/** Unit tests for strict flat JSON WebAuthn ClientDataParser. */
class ClientDataParserTest {

    private static final String BASE =
            "\"type\":\"webauthn.get\",\"challenge\":\"ch\","
                    + "\"origin\":\"https://dell.local.example\"";

    @Test
    void parsesValidEscapedWhitespaceAndCrossOriginTrue() {
        String valid = " {\t\n\r\"type\" : \"webauthn.get\" , "
                + "\"challenge\" : \"a\\\"b\\\\c\\/d e\" , "
                + "\"origin\" : \"https://dell.local.example\" , "
                + "\"crossOrigin\" : false } ";
        var parsed = ClientDataParser.parse(
                valid.getBytes(StandardCharsets.UTF_8)).orElseThrow();
        assertThat(parsed.type()).isEqualTo("webauthn.get");
        assertThat(parsed.challenge()).isEqualTo("a\"b\\c/d e");
        assertThat(parsed.origin()).isEqualTo("https://dell.local.example");
        assertThat(parsed.crossOrigin()).isFalse();

        var cross = ClientDataParser.parse(
                ("{" + BASE + ",\"crossOrigin\":true}")
                        .getBytes(StandardCharsets.UTF_8)).orElseThrow();
        assertThat(cross.crossOrigin()).isTrue();
        String baseObj = "{" + BASE + "}";
        String exactMax = baseObj + " ".repeat(
                WebAuthnVerifier.MAX_JSON_BYTES - baseObj.length());
        assertThat(ClientDataParser.parse(
                exactMax.getBytes(StandardCharsets.UTF_8)).isOk()).isTrue();
    }

    @Test
    void rejectsInvalidUtf8OversizedAndMalformedJsonWithCompleteFields() {
        String baseObj = "{" + BASE + "}";
        String overMax = baseObj + " ".repeat(
                WebAuthnVerifier.MAX_JSON_BYTES + 1 - baseObj.length());
        assertErr(ClientDataParser.parse(
                overMax.getBytes(StandardCharsets.UTF_8)));
        assertErr(ClientDataParser.parse(
                new byte[] {(byte) 0xFF, (byte) 0xFE}));
        for (String bad : new String[] {
                "", "{", "[]", "{}",
                BASE + "}",
                "{" + BASE,
                "{" + BASE + "}x",
                "{" + BASE + ",}",
                "{" + BASE + ",\"type\":\"webauthn.get\"}",
                "{" + BASE + ",\"k\" \"v\"}",
                "{" + BASE + ",k:\"v\"}",
                "{" + BASE + ",\"k\":1}",
                "{" + BASE + ",\"k\":\"\\x\"}",
                "{" + BASE + ",\"k\":\"\u001f\"}",
                "{" + BASE + ",\"k\":\"unterm",
                "{" + BASE + ",\"k\":\"\\",
                "{" + BASE + ",\"crossOrigin\":\"no\"}",
                "{\"type\":\"t\",\"challenge\":\"c\"}",
                "{\"type\":\"t\",\"origin\":\"o\"}",
                "{\"challenge\":\"c\",\"origin\":\"o\"}"}) {
            assertErr(ClientDataParser.parse(
                    bad.getBytes(StandardCharsets.UTF_8)));
        }
    }

    @Property(tries = 250)
    void neverThrowsOnArbitraryRawBytes(@ForAll byte[] raw) {
        assertThat(ClientDataParser.parse(raw)).isNotNull();
    }

    @Property(tries = 250)
    void neverThrowsOnArbitraryStrings(@ForAll String text) {
        assertThat(ClientDataParser.parse(
                text.getBytes(StandardCharsets.UTF_8))).isNotNull();
    }

    private static void assertErr(Result<?> res) {
        assertThat(res.isErr()).isTrue();
        DomainError err = res.errorOption().orElseThrow();
        assertThat(err).isInstanceOf(DomainError.AuthFailed.class);
        assertThat(err.eventCode().value())
                .isEqualTo("security.webauthn.invalid_client_data");
    }
}
