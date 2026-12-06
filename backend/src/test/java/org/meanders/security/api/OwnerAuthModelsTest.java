// REQ: REQ-13-020
// REQ: REQ-28-001
package org.meanders.security.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Arrays;
import org.junit.jupiter.api.Test;
import org.meanders.security.api.OwnerAuthModels.PasswordHash;
import org.meanders.security.api.OwnerAuthModels.SaltedDigest;

/** Unit tests for PasswordHash and SaltedDigest value types. */
class OwnerAuthModelsTest {

    @Test
    void passwordHashValidatesDefensivelyClonesAndRedacts() {
        byte[] s = filled(16, (byte) 1);
        byte[] h = filled(32, (byte) 2);
        PasswordHash p1 = new PasswordHash(100_000, s, h);
        s[0] = 99;
        h[0] = 99;
        assertThat(p1.iterations()).isEqualTo(100_000);
        assertThat(p1.salt()[0]).isEqualTo((byte) 1);
        assertThat(p1.hash()[0]).isEqualTo((byte) 2);
        assertThat(p1.toString()).isEqualTo("[REDACTED]");

        PasswordHash same = new PasswordHash(
                100_000, filled(16, (byte) 1), filled(32, (byte) 2));
        assertThat(p1).isEqualTo(same).hasSameHashCodeAs(same);
        assertThat(p1.hashCode()).isNotZero();
        assertThat(p1).isNotEqualTo("other")
                .isNotEqualTo(new PasswordHash(
                        100_001, filled(16, (byte) 1), filled(32, (byte) 2)))
                .isNotEqualTo(new PasswordHash(
                        100_000, filled(16, (byte) 9), filled(32, (byte) 2)))
                .isNotEqualTo(new PasswordHash(
                        100_000, filled(16, (byte) 1), filled(32, (byte) 9)));

        assertThatThrownBy(() -> new PasswordHash(99_999, s, h))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PasswordHash(2_000_001, s, h))
                .isInstanceOf(IllegalArgumentException.class);
        assertThat(new PasswordHash(2_000_000, s, h).iterations())
                .isEqualTo(2_000_000);
        assertThatThrownBy(() -> new PasswordHash(100_000, new byte[15], h))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PasswordHash(100_000, s, new byte[31]))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void saltedDigestValidatesDefensivelyClonesAndRedacts() {
        byte[] s = filled(16, (byte) 3);
        byte[] d = filled(32, (byte) 4);
        SaltedDigest d1 = new SaltedDigest(s, d);
        s[0] = 77;
        d[0] = 77;
        assertThat(d1.salt()[0]).isEqualTo((byte) 3);
        assertThat(d1.digest()[0]).isEqualTo((byte) 4);
        assertThat(d1.toString()).isEqualTo("[REDACTED]");

        SaltedDigest same = new SaltedDigest(
                filled(16, (byte) 3), filled(32, (byte) 4));
        assertThat(d1).isEqualTo(same).hasSameHashCodeAs(same);
        assertThat(d1.hashCode()).isNotZero();
        assertThat(d1).isNotEqualTo("other")
                .isNotEqualTo(new SaltedDigest(
                        filled(16, (byte) 9), filled(32, (byte) 4)))
                .isNotEqualTo(new SaltedDigest(
                        filled(16, (byte) 3), filled(32, (byte) 9)));

        assertThatThrownBy(() -> new SaltedDigest(new byte[15], d))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new SaltedDigest(s, new byte[31]))
                .isInstanceOf(IllegalArgumentException.class);
    }

    private static byte[] filled(int n, byte v) {
        byte[] b = new byte[n];
        Arrays.fill(b, v);
        return b;
    }
}
