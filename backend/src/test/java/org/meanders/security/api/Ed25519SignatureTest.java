// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Arrays;
import org.junit.jupiter.api.Test;

/** Unit tests for Ed25519Signature validation, cloning, and domain rules. */
class Ed25519SignatureTest {

    @Test
    void validatesDefensivelyClonesAndComparesAllFields() {
        byte[] raw = filled((byte) 1);
        Ed25519Signature s1 = new Ed25519Signature("k1", "addon:push.v1", raw);
        raw[0] = 99;
        assertThat(s1.bytes()[0]).isEqualTo((byte) 1);
        assertThat(s1.keyId()).isEqualTo("k1");
        assertThat(s1.domain()).isEqualTo("addon:push.v1");
        assertThat(s1.toString())
                .isEqualTo("Ed25519Signature[keyId=k1,domain=addon:push.v1]");

        Ed25519Signature same = new Ed25519Signature(
                "k1", "addon:push.v1", filled((byte) 1));
        assertThat(s1).isEqualTo(same).hasSameHashCodeAs(same);
        assertThat(s1.hashCode()).isNotZero();
        assertThat(s1).isNotEqualTo("other")
                .isNotEqualTo(new Ed25519Signature(
                        "k2", "addon:push.v1", filled((byte) 1)))
                .isNotEqualTo(new Ed25519Signature(
                        "k1", "other:dom", filled((byte) 1)))
                .isNotEqualTo(new Ed25519Signature(
                        "k1", "addon:push.v1", filled((byte) 2)));
    }

    @Test
    void rejectsMalformedKeyIdsDomainsAndSignatureLengths() {
        assertThatThrownBy(() -> new Ed25519Signature(
                "bad/id", "dom", filled((byte) 1)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Ed25519Signature(
                "k1", "", filled((byte) 1)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Ed25519Signature(
                "k1", "a".repeat(65), filled((byte) 1)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Ed25519Signature(
                "k1", "a..b", filled((byte) 1)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Ed25519Signature(
                "k1", "bad/dom", filled((byte) 1)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Ed25519Signature(
                "k1", "dom", new byte[63]))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Ed25519Signature(
                "k1", "dom", new byte[65]))
                .isInstanceOf(IllegalArgumentException.class);

        assertThat(Ed25519Signature.isValidDomain("azAZ09._-:")).isTrue();
        assertThat(Ed25519Signature.isValidDomain("a".repeat(64))).isTrue();
        assertThat(Ed25519Signature.isValidDomain("bad`c")).isFalse();
        assertThat(Ed25519Signature.isValidDomain("bad{c")).isFalse();
        assertThat(Ed25519Signature.isValidDomain("bad@c")).isFalse();
        assertThat(Ed25519Signature.isValidDomain("bad[c")).isFalse();
        assertThat(Ed25519Signature.isValidDomain("bad;c")).isFalse();
    }

    private static byte[] filled(byte v) {
        byte[] b = new byte[64];
        Arrays.fill(b, v);
        return b;
    }
}
