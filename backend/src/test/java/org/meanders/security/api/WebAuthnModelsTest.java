// REQ: REQ-13-020
// REQ: REQ-13-066
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.security.*;
import java.time.Instant;
import java.util.Arrays;
import org.junit.jupiter.api.Test;
import org.meanders.security.api.WebAuthnVerifier.*;

/** Unit tests for WebAuthnVerifier API value types and validation rules. */
class WebAuthnModelsTest {

    @Test
    void validatesCredentialAndLongHardwareKeyIds()
            throws GeneralSecurityException {
        PublicKey pub = KeyPairGenerator.getInstance("Ed25519")
                .generateKeyPair().getPublic();
        Credential c = new Credential("cred-1", pub, 42L);
        assertThat(c.toString())
                .isEqualTo("WebAuthnCredential[id=cred-1,signCount=42]");
        assertThat(new Credential("c", pub, 0L).signCount()).isZero();
        String yubikeyId = "Y".repeat(86);
        String maxId = "Z".repeat(WebAuthnVerifier.MAX_CRED_ID_LEN);
        assertThat(new Credential(yubikeyId, pub, 1L).credentialId())
                .isEqualTo(yubikeyId);
        assertThat(new Credential(maxId, pub, 1L).credentialId())
                .isEqualTo(maxId);
        assertThat(new Credential("c", pub, WebAuthnVerifier.MAX_SIGN_COUNT)
                .signCount()).isEqualTo(WebAuthnVerifier.MAX_SIGN_COUNT);
        assertThatThrownBy(() -> new Credential("", pub, 0L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Credential(
                "Z".repeat(WebAuthnVerifier.MAX_CRED_ID_LEN + 1), pub, 0L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Credential("bad/id", pub, 0L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Credential("c", pub, -1L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Credential(
                "c", pub, WebAuthnVerifier.MAX_SIGN_COUNT + 1L))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void validatesChallengeAndVerifiedAssertion() {
        Challenge ch = new Challenge("AbCdEf0123456789_-",
                "https://dell.local.example", "dell.local.example",
                Instant.ofEpochSecond(100L), true);
        assertThat(ch.toString())
                .startsWith("WebAuthnChallenge[rpId=dell.local.example")
                .doesNotContain("AbCdEf0123456789_-");
        VerifiedAssertion va = new VerifiedAssertion("cred-1", 43L);
        assertThat(va.newSignCount()).isEqualTo(43L);
        assertThat(new VerifiedAssertion("c", 0L).newSignCount()).isZero();
        assertThat(new VerifiedAssertion("c", WebAuthnVerifier.MAX_SIGN_COUNT)
                .newSignCount()).isEqualTo(WebAuthnVerifier.MAX_SIGN_COUNT);
        assertThatThrownBy(() -> new VerifiedAssertion("bad/id", 1L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new VerifiedAssertion("c", -1L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new VerifiedAssertion(
                "c", WebAuthnVerifier.MAX_SIGN_COUNT + 1L))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void validatesAssertionDefensiveCloningAndEquality() {
        byte[] j = new byte[] {'{', '}'};
        byte[] a = new byte[37];
        byte[] s = new byte[] {1, 2, 3};
        Assertion a1 = new Assertion("cred-1", j, a, s);
        j[0] = 0;
        a[0] = 9;
        s[0] = 9;
        assertThat(a1.clientDataJson()[0]).isEqualTo((byte) '{');
        assertThat(a1.authenticatorData()[0]).isZero();
        assertThat(a1.signature()[0]).isEqualTo((byte) 1);
        a1.clientDataJson()[0] = 0;
        a1.authenticatorData()[0] = 9;
        a1.signature()[0] = 9;
        assertThat(a1.clientDataJson()[0]).isEqualTo((byte) '{');
        assertThat(a1.authenticatorData()[0]).isZero();
        assertThat(a1.signature()[0]).isEqualTo((byte) 1);
        assertThat(a1.toString()).isEqualTo("WebAuthnAssertion[id=cred-1]");

        Assertion same = new Assertion("cred-1", new byte[] {'{', '}'},
                new byte[37], new byte[] {1, 2, 3});
        assertThat(a1).isEqualTo(same).hasSameHashCodeAs(same);
        assertThat(a1.hashCode()).isNotZero();
        assertThat(a1).isNotEqualTo("x")
                .isNotEqualTo(new Assertion("cred-2", new byte[] {'{', '}'},
                        new byte[37], new byte[] {1, 2, 3}))
                .isNotEqualTo(new Assertion("cred-1", new byte[] {'{', ' '},
                        new byte[37], new byte[] {1, 2, 3}))
                .isNotEqualTo(new Assertion("cred-1", new byte[] {'{', '}'},
                        filled(37, (byte) 1), new byte[] {1, 2, 3}))
                .isNotEqualTo(new Assertion("cred-1", new byte[] {'{', '}'},
                        new byte[37], new byte[] {9, 2, 3}));
    }

    @Test
    void rejectsOutOfBoundsAssertionArrays() {
        byte[] j = new byte[] {'{', '}'};
        byte[] a = new byte[37];
        byte[] s = new byte[] {1};
        assertThat(new Assertion("c", new byte[4096], new byte[4096],
                new byte[256]).credentialId()).isEqualTo("c");
        assertThatThrownBy(() -> new Assertion("bad/id", j, a, s))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Assertion("c", new byte[0], a, s))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Assertion("c", new byte[4097], a, s))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Assertion("c", j, new byte[36], s))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Assertion("c", j, new byte[4097], s))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Assertion("c", j, a, new byte[0]))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Assertion("c", j, a, new byte[257]))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void validatesBase64UrlOriginAndRpIdHelperBoundaries() {
        assertThat(WebAuthnVerifier.isBase64Url("azAZ09_-12345678")).isTrue();
        assertThat(WebAuthnVerifier.isBase64Url("a".repeat(128))).isTrue();
        for (String bad : new String[] {
                "a".repeat(15), "a".repeat(129), "azAZ09_-1234567=",
                "azAZ09_-1234567`", "azAZ09_-1234567{", "azAZ09_-1234567@",
                "azAZ09_-1234567[", "azAZ09_-1234567/", "azAZ09_-1234567:"}) {
            assertThat(WebAuthnVerifier.isBase64Url(bad)).isFalse();
        }
        assertThat(WebAuthnVerifier.isValidOrigin("https://a")).isTrue();
        assertThat(WebAuthnVerifier.isValidOrigin(
                "https://" + "a".repeat(247))).isTrue();
        assertThat(WebAuthnVerifier.isValidOrigin("https://")).isFalse();
        assertThat(WebAuthnVerifier.isValidOrigin("http://a.example"))
                .isFalse();
        assertThat(WebAuthnVerifier.isValidOrigin(
                "https://" + "a".repeat(248))).isFalse();
        assertThat(WebAuthnVerifier.isValidOrigin("https://a b")).isFalse();
        assertThat(WebAuthnVerifier.isValidOrigin("https://a\u00A0b"))
                .isFalse();
        assertThat(WebAuthnVerifier.isValidOrigin("https://a\u0007b"))
                .isFalse();
        assertThat(WebAuthnVerifier.isValidRpId("a")).isTrue();
        assertThat(WebAuthnVerifier.isValidRpId("a".repeat(253))).isTrue();
        assertThat(WebAuthnVerifier.isValidRpId("")).isFalse();
        assertThat(WebAuthnVerifier.isValidRpId("a".repeat(254))).isFalse();
        assertThat(WebAuthnVerifier.isValidRpId("bad host")).isFalse();
        Instant exp = Instant.ofEpochSecond(10L);
        assertThatThrownBy(() -> new Challenge(
                "short", "https://a.example", "a.example", exp, true))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Challenge(
                "a".repeat(16), "http://a.example", "a.example", exp, true))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Challenge(
                "a".repeat(16), "https://a.example", "", exp, true))
                .isInstanceOf(IllegalArgumentException.class);
    }

    private static byte[] filled(int n, byte v) {
        byte[] b = new byte[n];
        Arrays.fill(b, v);
        return b;
    }
}
