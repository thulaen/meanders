// REQ: REQ-28-009
package org.meanders.observability.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.StringLength;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.DerivationKey;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.FailureClass;

/** Tests for deterministic IncidentKey hashing and normalization. */
class IncidentKeyTest {

    @Test
    void producesDeterministicSha256AcrossDynamicIdsAndTimestamps() {
        ErrorCode code = ErrorCode.of("xenforo.sync.rate_limited");
        IncidentKey k1 = IncidentKey.of(
                "xenforo", code, FailureClass.RESOURCE_EXHAUSTION,
                "Sync failed at 2026-12-06T08:15:30.123Z for thread 12345 "
                        + "req 550e8400-e29b-41d4-a716-446655440000 "
                        + "hash deadbeefcafebabe0123");
        IncidentKey k2 = IncidentKey.of(
                "xenforo", code, FailureClass.RESOURCE_EXHAUSTION,
                "  sync failed at 2026-12-07t19:00:00z for thread 99999 "
                        + "req 11111111-2222-3333-4444-555555555555 "
                        + "hash 0123456789abcdef9999  ");

        assertThat(k1).isEqualTo(k2);
        assertThat(k1.digest()).hasSize(64).matches("[0-9a-f]{64}");
        assertThat(k1.shortId()).isEqualTo(k1.digest().substring(0, 16));
        assertThat(k1.normalizedFingerprint())
                .isEqualTo("sync failed at <ts> for thread <n> req <id> "
                        + "hash <hex>");
    }

    @Test
    void fromDomainErrorAndLengthFramingPreventCollisions() {
        DomainError err = new DomainError.ExternalUnavailable(
                ErrorCode.of("retrieval.search.timeout"), "timeout");
        IncidentKey fromErr = IncidentKey.from("retrieval", err, "query");
        IncidentKey direct = IncidentKey.of(
                "retrieval", err.eventCode(),
                FailureClass.TRANSIENT, "query");
        assertThat(fromErr).isEqualTo(direct);

        IncidentKey a = IncidentKey.of(
                "ab", ErrorCode.of("c.d"), FailureClass.TRANSIENT, "ef");
        IncidentKey b = IncidentKey.of(
                "a", ErrorCode.of("bc.d"), FailureClass.TRANSIENT, "ef");
        assertThat(a.digest()).isNotEqualTo(b.digest());
    }

    @Test
    void handlesAdversarialTruncationBoundariesIdempotently() {
        ErrorCode code = ErrorCode.of("obs.boundary");
        String[] inputs = {
                "z".repeat(127) + " b",
                "z".repeat(126) + " 1z",
                "z".repeat(111) + " 0123456789abcdefz",
                "failed at 2026-12-06t08:15:30z",
                "failed at 2026-12-07t23:59:59+02:00"
        };
        for (String in : inputs) {
            IncidentKey k = IncidentKey.of(
                    "obs", code, FailureClass.TRANSIENT, in);
            assertThat(IncidentKey.normalizeFingerprint(
                    k.normalizedFingerprint()))
                    .isEqualTo(k.normalizedFingerprint());
        }
        assertThat(IncidentKey.normalizeFingerprint("@AZ["))
                .isEqualTo("@az[");
        assertThat(IncidentKey.of("obs", code, FailureClass.TRANSIENT,
                inputs[3])).isEqualTo(
                IncidentKey.of("obs", code, FailureClass.TRANSIENT, inputs[4]));
    }

    @Property(tries = 200)
    void normalizationIsIdempotentForArbitraryNonBlankStrings(
            @ForAll @StringLength(min = 1, max = 200) String raw) {
        if (raw.trim().isEmpty()) { return; }
        IncidentKey k = IncidentKey.of(
                "obs", ErrorCode.of("obs.prop"), FailureClass.TRANSIENT, raw);
        assertThat(k.normalizedFingerprint().length())
                .isBetween(1, IncidentKey.MAX_FINGERPRINT_LEN);
        assertThat(IncidentKey.normalizeFingerprint(k.normalizedFingerprint()))
                .isEqualTo(k.normalizedFingerprint());
    }

    @Test
    void boundsFingerprintLengthAndRejectsInvalidInputs() {
        String huge = "x".repeat(IncidentKey.MAX_FINGERPRINT_LEN + 50);
        IncidentKey bounded = IncidentKey.of(
                "mod_1-a", ErrorCode.of("obs.err"),
                FailureClass.UNKNOWN, huge);
        assertThat(bounded.normalizedFingerprint())
                .hasSize(IncidentKey.MAX_FINGERPRINT_LEN);

        assertThatThrownBy(() -> IncidentKey.of(
                "", ErrorCode.of("obs.err"), FailureClass.UNKNOWN, "fp"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> IncidentKey.of(
                "a".repeat(IncidentKey.MAX_MODULE_LEN + 1),
                ErrorCode.of("obs.err"), FailureClass.UNKNOWN, "fp"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> IncidentKey.of(
                "BadMod", ErrorCode.of("obs.err"), FailureClass.UNKNOWN, "fp"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> IncidentKey.of(
                "obs", ErrorCode.of("obs.err"), FailureClass.UNKNOWN, "   "))
                .isInstanceOf(IllegalArgumentException.class);
        String unnorm = "UPPER NOT NORMALIZED";
        String unnormDigest = DerivationKey.of(
                "incident-v1", "obs", "obs.err", "unknown", unnorm).digest();
        assertThatThrownBy(() -> new IncidentKey(
                unnormDigest, "obs", ErrorCode.of("obs.err"),
                FailureClass.UNKNOWN, unnorm))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("normalized");
        assertThatThrownBy(() -> new IncidentKey(
                "0".repeat(64), "obs", ErrorCode.of("obs.err"),
                FailureClass.UNKNOWN, "fp"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("digest");
    }

    @Test
    void acceptsBoundaryModuleLengthAndFingerprintLength() {
        String maxMod = "a0_-".repeat(8);
        String exactFp = "z".repeat(IncidentKey.MAX_FINGERPRINT_LEN);
        String overFp = "z".repeat(IncidentKey.MAX_FINGERPRINT_LEN + 1);
        IncidentKey k = IncidentKey.of(
                maxMod, ErrorCode.of("obs.ok"),
                FailureClass.TRANSIENT, exactFp);
        IncidentKey kOver = IncidentKey.of(
                maxMod, ErrorCode.of("obs.ok"),
                FailureClass.TRANSIENT, overFp);
        assertThat(k.module()).isEqualTo(maxMod);
        assertThat(k.normalizedFingerprint()).hasSize(128);
        assertThat(kOver.normalizedFingerprint()).hasSize(128);
        assertThat(kOver.digest()).isEqualTo(k.digest());
    }
}
