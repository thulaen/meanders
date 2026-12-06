// REQ: REQ-13-069
// REQ: REQ-28-001
package org.meanders.security.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.security.SecureRandom;
import java.util.Arrays;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;
import org.meanders.security.api.EncryptedEnvelope.Header;
import org.meanders.security.api.EncryptedEnvelope.SealedBlock;

/** Unit tests for KeyRing, EncryptedEnvelope, and RandomBytes API types. */
class KeyRingAndEnvelopeTest {

    @Test
    void keyRingCreatesRotatesRetiresAndRejectsInvalidKeys() {
        RedactedSecret k1 = keyOf((byte) 1);
        RedactedSecret k2 = keyOf((byte) 2);
        KeyRing ring = KeyRing.create("kek-1", Map.of("kek-1", k1))
                .orElseThrow();
        assertThat(ring.activeKeyId()).isEqualTo("kek-1");
        assertThat(ring.find("kek-1")).contains(k1);
        assertThat(ring.find("absent")).isEmpty();
        assertThat(ring.keyIds()).containsExactly("kek-1");
        assertThat(ring.toString()).isEqualTo("KeyRing[active=kek-1,count=1]");

        KeyRing rotated = ring.rotateTo("kek-2", k2).orElseThrow();
        assertThat(rotated.activeKeyId()).isEqualTo("kek-2");
        assertThat(rotated.keyIds())
                .containsExactlyInAnyOrder("kek-1", "kek-2");

        KeyRing retired = rotated.retire("kek-1").orElseThrow();
        assertThat(retired.keyIds()).containsExactly("kek-2");

        assertValErr(KeyRing.create("bad/id", Map.of("bad/id", k1)));
        assertValErr(KeyRing.create("missing", Map.of("kek-1", k1)));
        assertValErr(KeyRing.create("kek-1",
                Map.of("kek-1", k1, "bad/id", k2)));
        assertValErr(KeyRing.create("kek-1",
                Map.of("kek-1", RedactedSecret.ofBytes(new byte[16]))));
        assertValErr(rotated.rotateTo("kek-2", keyOf((byte) 3)));
        assertValErr(rotated.rotateTo("bad/id", keyOf((byte) 3)));
        assertValErr(rotated.rotateTo("kek-3",
                RedactedSecret.ofBytes(new byte[31])));
        assertValErr(rotated.retire("kek-2"));
        assertValErr(rotated.retire("unknown"));
    }

    @Test
    void encryptedEnvelopeValidatesDefensivelyClonesAndSupportsRewrap() {
        byte[] iv1 = filled(12, (byte) 3);
        byte[] wdek = filled(48, (byte) 4);
        byte[] iv2 = filled(12, (byte) 5);
        byte[] ct = filled(16, (byte) 6);
        Header h = new Header(1, "kek-1", "dek-1");
        SealedBlock dekBlock = new SealedBlock(iv1, wdek);
        SealedBlock payBlock = new SealedBlock(iv2, ct);
        EncryptedEnvelope env = new EncryptedEnvelope(h, dekBlock, payBlock);

        iv1[0] = 99;
        wdek[0] = 99;
        assertThat(env.dekIv()[0]).isEqualTo((byte) 3);
        assertThat(env.wrappedDek()[0]).isEqualTo((byte) 4);
        assertThat(env.payloadIv()[0]).isEqualTo((byte) 5);
        assertThat(env.ciphertext()[0]).isEqualTo((byte) 6);
        assertThat(env.version()).isEqualTo(1);
        assertThat(env.header()).isEqualTo(h);
        assertThat(env.toString())
                .isEqualTo("EncryptedEnvelope[v=1,kekId=kek-1,"
                        + "dekId=dek-1,bytes=16]");
        assertThat(dekBlock.toString()).isEqualTo("SealedBlock[bytes=48]");

        EncryptedEnvelope moved = env.withRewrappedDek("kek-2",
                new SealedBlock(filled(12, (byte) 7), filled(48, (byte) 8)));
        assertThat(moved.kekId()).isEqualTo("kek-2");
        assertThat(moved.dekId()).isEqualTo("dek-1");
        assertThat(moved.ciphertext()).isEqualTo(env.ciphertext());
        assertThat(moved).isNotEqualTo(env);
    }

    @Test
    void envelopeAndSealedBlockEqualityCoversEveryField() {
        Header h = new Header(1, "kek-1", "dek-1");
        SealedBlock dek = new SealedBlock(
                filled(12, (byte) 3), filled(48, (byte) 4));
        SealedBlock pay = new SealedBlock(
                filled(12, (byte) 5), filled(16, (byte) 6));
        EncryptedEnvelope env = new EncryptedEnvelope(h, dek, pay);
        EncryptedEnvelope same = new EncryptedEnvelope(
                h, new SealedBlock(filled(12, (byte) 3), filled(48, (byte) 4)),
                new SealedBlock(filled(12, (byte) 5), filled(16, (byte) 6)));
        assertThat(env).isEqualTo(same).hasSameHashCodeAs(same);
        assertThat(env.hashCode()).isNotZero();
        assertThat(env).isNotEqualTo("other");
        assertThat(dek).isNotEqualTo("other").isNotEqualTo(pay)
                .isNotEqualTo(new SealedBlock(
                        filled(12, (byte) 3), filled(48, (byte) 9)))
                .hasSameHashCodeAs(new SealedBlock(
                        filled(12, (byte) 3), filled(48, (byte) 4)));
        assertThat(dek.hashCode()).isNotZero();
        assertThat(env).isNotEqualTo(new EncryptedEnvelope(
                h, new SealedBlock(filled(12, (byte) 9), filled(48, (byte) 4)),
                pay));
        assertThat(env).isNotEqualTo(new EncryptedEnvelope(
                h, dek,
                new SealedBlock(filled(12, (byte) 9), filled(16, (byte) 6))));
    }

    @Test
    void envelopeHeaderBlockAndRandomBytesRejectInvalidInputs() {
        assertThatThrownBy(() -> new Header(2, "kek-1", "dek-1"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Header(1, "bad/id", "dek-1"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Header(1, "kek-1", "bad/id"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new SealedBlock(new byte[11], new byte[16]))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new SealedBlock(new byte[12], new byte[15]))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new EncryptedEnvelope(
                new Header(1, "kek-1", "dek-1"),
                new SealedBlock(new byte[12], new byte[47]),
                new SealedBlock(new byte[12], new byte[16])))
                .isInstanceOf(IllegalArgumentException.class);

        RandomBytes rb = RandomBytes.from(new SecureRandom());
        assertThat(rb.nextBytes(16)).hasSize(16);
        assertThatThrownBy(() -> rb.nextBytes(0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> rb.nextBytes(-1))
                .isInstanceOf(IllegalArgumentException.class);
    }

    private static RedactedSecret keyOf(byte fill) {
        return RedactedSecret.ofBytes(filled(32, fill));
    }

    private static byte[] filled(int len, byte v) {
        byte[] b = new byte[len];
        Arrays.fill(b, v);
        return b;
    }

    private static void assertValErr(Result<?> res) {
        assertThat(res.isErr()).isTrue();
        assertThat(res.errorOption().orElseThrow())
                .isInstanceOf(DomainError.Validation.class);
    }
}
