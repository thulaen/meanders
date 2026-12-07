// REQ: REQ-26-017
// REQ: REQ-32-004
package org.meanders.jobs.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.google.protobuf.ByteString;
import io.temporal.api.common.v1.Payload;
import io.temporal.common.converter.DataConverterException;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.meanders.jobs.internal.TemporalPayloadCodec.KeyProvider;
import org.meanders.security.api.RandomBytes;
import org.meanders.security.api.RedactedSecret;

/** Round trip, rotation, tamper, and redaction proof. */
class TemporalPayloadCodecTest {

    private static final String SECRET_BODY =
            "bespoke-secret-post-body-9f31";

    private final Map<String, RedactedSecret> ring =
            new HashMap<>();
    private final AtomicReference<String> active =
            new AtomicReference<>("k1");
    private final RandomBytes zeros =
            length -> new byte[length];

    @BeforeEach
    void seedRing() {
        ring.put("k1", RedactedSecret
                .ofBytes(keyBytes(0x11)));
        ring.put("k2", RedactedSecret
                .ofBytes(keyBytes(0x22)));
    }

    @Test
    void roundTripPreservesBytesAndMetadata() {
        TemporalPayloadCodec codec = codec();
        Payload first = payload("{\"page\":2}", "crawl");
        Payload second = payload("{\"page\":3}", "crawl");
        List<Payload> encoded =
                codec.encode(List.of(first, second));
        assertThat(encoded.get(0).getData().toByteArray())
                .isNotEqualTo(
                        first.getData().toByteArray());
        List<Payload> decoded = codec.decode(encoded);
        assertThat(decoded).containsExactly(first, second);
    }

    @Test
    void emptyListsRoundTrip() {
        TemporalPayloadCodec codec = codec();
        assertThat(codec.encode(List.of())).isEmpty();
        assertThat(codec.decode(List.of())).isEmpty();
    }

    @Test
    void tamperedCiphertextFailsWithoutPlaintextLeak() {
        TemporalPayloadCodec codec = codec();
        Payload encoded = codec.encode(
                List.of(payload(SECRET_BODY, "crawl")))
                .getFirst();
        byte[] cipher =
                encoded.getData().toByteArray();
        cipher[cipher.length - 1] ^= 0x01;
        Payload broken = Payload.newBuilder()
                .putAllMetadata(encoded.getMetadataMap())
                .setData(ByteString.copyFrom(cipher)).build();
        assertThatThrownBy(
                () -> codec.decode(List.of(broken)))
                .isInstanceOf(DataConverterException.class)
                .hasMessage("Payload decryption failed")
                .hasMessageNotContaining(SECRET_BODY);
    }

    @Test
    void foreignPayloadIsRejected() {
        TemporalPayloadCodec codec = codec();
        assertThatThrownBy(() -> codec.decode(
                List.of(payload("{}", "crawl"))))
                .isInstanceOf(DataConverterException.class)
                .hasMessage(
                        "Payload is not a meanders envelope");
    }

    @Test
    void wrongMarkerValueIsRejected() {
        TemporalPayloadCodec codec = codec();
        Payload encoded = codec.encode(
                List.of(payload("{}", "crawl"))).getFirst();
        Map<String, ByteString> meta =
                new HashMap<>(encoded.getMetadataMap());
        meta.put(TemporalPayloadCodec.MARKER_KEY,
                text("plain"));
        Payload broken = Payload.newBuilder()
                .putAllMetadata(meta)
                .setData(encoded.getData()).build();
        assertThatThrownBy(
                () -> codec.decode(List.of(broken)))
                .isInstanceOf(DataConverterException.class);
    }

    @Test
    void unknownKeyIdFailsWithoutPlaintextLeak() {
        TemporalPayloadCodec codec = codec();
        Payload encoded = codec.encode(
                List.of(payload(SECRET_BODY, "crawl")))
                .getFirst();
        ring.remove("k1");
        assertThatThrownBy(
                () -> codec.decode(List.of(encoded)))
                .isInstanceOf(DataConverterException.class)
                .hasMessage("Payload key is unknown or retired")
                .hasMessageNotContaining(SECRET_BODY);
    }

    @Test
    void rotationKeepsOldPayloadsReadable() {
        TemporalPayloadCodec codec = codec();
        Payload oldPayload =
                codec.encode(List.of(payload("{\"v\":1}",
                        "crawl"))).getFirst();
        active.set("k2");
        Payload newPayload =
                codec.encode(List.of(payload("{\"v\":2}",
                        "crawl"))).getFirst();
        List<Payload> decoded =
                codec.decode(List.of(oldPayload, newPayload));
        assertThat(decoded.get(0).getData().toStringUtf8())
                .isEqualTo("{\"v\":1}");
        assertThat(decoded.get(1).getData().toStringUtf8())
                .isEqualTo("{\"v\":2}");
    }

    @Test
    void shortKeyIsRejected() {
        ring.put("short",
                RedactedSecret.ofBytes(new byte[16]));
        active.set("short");
        assertThatThrownBy(() -> codec()
                .encode(List.of(payload("{}", "crawl"))))
                .isInstanceOf(DataConverterException.class)
                .hasMessage("Payload key is unknown or retired");
    }

    @Test
    void blankActiveKeyIsRejected() {
        active.set("  ");
        assertThatThrownBy(() -> codec()
                .encode(List.of(payload("{}", "crawl"))))
                .isInstanceOf(DataConverterException.class)
                .hasMessage(
                        "Payload is not a meanders envelope");
    }

    @Test
    void shortNonceIsRejected() {
        RandomBytes shortNonce = length -> new byte[10];
        TemporalPayloadCodec codec = new TemporalPayloadCodec(
                provider(), active::get, shortNonce);
        assertThatThrownBy(() -> codec
                .encode(List.of(payload("{}", "crawl"))))
                .isInstanceOf(DataConverterException.class);
    }

    @Test
    void brokenTransformFailsClosed() {
        TemporalPayloadCodec codec = new TemporalPayloadCodec(
                provider(), active::get, zeros,
                "AES/BAD/NoPadding");
        assertThatThrownBy(() -> codec
                .encode(List.of(payload("{}", "crawl"))))
                .isInstanceOf(DataConverterException.class)
                .hasMessage("Payload encryption failed");
    }

    @Test
    void nullActiveKeySupplierFailsFast() {
        TemporalPayloadCodec codec =
                new TemporalPayloadCodec(provider(),
                        () -> null, zeros);
        assertThatThrownBy(() -> codec.encode(
                List.of(payload("{}", "crawl"))))
                .isInstanceOf(NullPointerException.class);
    }

    @Test
    void missingNonceIsRejected() {
        TemporalPayloadCodec codec = codec();
        Payload encoded = codec.encode(
                List.of(payload("{}", "crawl"))).getFirst();
        Map<String, ByteString> meta =
                new HashMap<>(encoded.getMetadataMap());
        meta.remove(TemporalPayloadCodec.NONCE_KEY);
        Payload broken = Payload.newBuilder()
                .putAllMetadata(meta)
                .setData(encoded.getData()).build();
        assertThatThrownBy(
                () -> codec.decode(List.of(broken)))
                .isInstanceOf(DataConverterException.class);
    }

    @Test
    void missingKeyIdIsRejected() {
        TemporalPayloadCodec codec = codec();
        Payload encoded = codec.encode(
                List.of(payload("{}", "crawl"))).getFirst();
        Map<String, ByteString> meta =
                new HashMap<>(encoded.getMetadataMap());
        meta.remove(TemporalPayloadCodec.KEY_ID_KEY);
        Payload broken = Payload.newBuilder()
                .putAllMetadata(meta)
                .setData(encoded.getData()).build();
        assertThatThrownBy(
                () -> codec.decode(List.of(broken)))
                .isInstanceOf(DataConverterException.class)
                .hasMessage(
                        "Payload is not a meanders envelope");
    }

    @Test
    void shortNonceOnDecodeIsRejected() {
        TemporalPayloadCodec codec = codec();
        Payload encoded = codec.encode(
                List.of(payload("{}", "crawl"))).getFirst();
        Map<String, ByteString> meta =
                new HashMap<>(encoded.getMetadataMap());
        meta.put(TemporalPayloadCodec.NONCE_KEY,
                raw(new byte[5]));
        Payload broken = Payload.newBuilder()
                .putAllMetadata(meta)
                .setData(encoded.getData()).build();
        assertThatThrownBy(
                () -> codec.decode(List.of(broken)))
                .isInstanceOf(DataConverterException.class);
    }

    private TemporalPayloadCodec codec() {
        return new TemporalPayloadCodec(provider(),
                active::get, zeros);
    }

    private KeyProvider provider() {
        return id -> Optional.ofNullable(ring.get(id));
    }

    private static Payload payload(
            String json, String logicalName) {
        return Payload.newBuilder()
                .putMetadata("logical-name",
                        ByteString.copyFromUtf8(logicalName))
                .setData(ByteString.copyFromUtf8(json))
                .build();
    }

    private static ByteString text(String value) {
        return ByteString.copyFromUtf8(value);
    }

    private static ByteString raw(byte[] bytes) {
        return ByteString.copyFrom(bytes);
    }

    private static byte[] keyBytes(int fill) {
        byte[] out = new byte[32];
        for (int i = 0; i < out.length; i++) {
            out[i] = (byte) fill;
        }
        return out;
    }
}
