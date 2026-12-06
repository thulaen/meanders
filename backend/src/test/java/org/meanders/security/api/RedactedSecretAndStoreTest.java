// REQ: REQ-13-006
// REQ: REQ-13-008
// REQ: REQ-28-001
package org.meanders.security.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.Result;

/** Unit tests for RedactedSecret and SecretStore public API. */
class RedactedSecretAndStoreTest {

    @Test
    void redactedSecretProtectsBytesAndNeverLeaksInToString() {
        byte[] raw = "CANARY_TOKEN_987654".getBytes(StandardCharsets.UTF_8);
        RedactedSecret secret = RedactedSecret.ofBytes(raw);
        raw[0] = 'X';
        assertThat(secret.asUtf8()).isEqualTo("CANARY_TOKEN_987654");
        assertThat(secret.byteLength()).isEqualTo(19);
        assertThat(secret.toString()).isEqualTo("[REDACTED]");
        assertThat(secret.toString()).doesNotContain("CANARY");

        byte[] copy = secret.copyBytes();
        copy[0] = 'Z';
        assertThat(secret.asUtf8()).isEqualTo("CANARY_TOKEN_987654");

        RedactedSecret.clear(copy);
        assertThat(copy).containsOnly((byte) 0);
    }

    @Test
    void redactedSecretEqualityMatchingAndValidation() {
        RedactedSecret a = RedactedSecret.ofUtf8("alpha-secret");
        RedactedSecret b = RedactedSecret.ofUtf8("alpha-secret");
        RedactedSecret c = RedactedSecret.ofUtf8("beta-secret");
        assertThat(a.matches(b)).isTrue();
        assertThat(a.matches(c)).isFalse();
        assertThat(a).isEqualTo(b);
        assertThat(a).isNotEqualTo(c);
        assertThat(a).isNotEqualTo("alpha-secret");
        assertThat(a.hashCode()).isEqualTo(b.hashCode());
        assertThat(a.hashCode()).isNotZero().isNotEqualTo(c.hashCode());

        assertThatThrownBy(() -> RedactedSecret.ofBytes(new byte[0]))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> RedactedSecret.ofUtf8("   \t\n"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void secretStoreExportsNamesBlocklistAndFailsClosedOnMissing() {
        RedactedSecret tok = RedactedSecret.ofUtf8("CANARY_API_KEY_42");
        SecretStore store = SecretStore.of(
                Map.of("api.token_1-a", tok),
                Set.of("private-host.example", "canary-term"));

        assertThat(store.names()).containsExactly("api.token_1-a");
        assertThat(store.privacyBlocklist())
                .containsExactlyInAnyOrder(
                        "private-host.example", "canary-term");
        assertThat(store.require("api.token_1-a"))
                .isEqualTo(Result.ok(tok));
        assertThat(store.toString())
                .isEqualTo("SecretStore[secrets=1,blocklist=2]")
                .doesNotContain("CANARY")
                .doesNotContain("private-host");

        Result<RedactedSecret> missing = store.require("absent");
        assertThat(missing.isErr()).isTrue();
        DomainError err = missing.errorOption().orElseThrow();
        assertThat(err).isInstanceOf(DomainError.AuthFailed.class);
        assertThat(err.eventCode().value())
                .isEqualTo("security.secret.missing");
    }

    @Test
    void secretStoreAndNameValidationRejectMalformedInputs() {
        RedactedSecret tok = RedactedSecret.ofUtf8("v");
        assertThatThrownBy(() -> SecretStore.of(Map.of("", tok), Set.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SecretStore.of(Map.of(".", tok), Set.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SecretStore.of(Map.of("a..b", tok), Set.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SecretStore.of(Map.of("a/b", tok), Set.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SecretStore.of(
                Map.of("a".repeat(65), tok), Set.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SecretStore.of(Map.of(), Set.of("  ")))
                .isInstanceOf(IllegalArgumentException.class);
        Map<String, RedactedSecret> withNull = new HashMap<>();
        withNull.put("good", null);
        assertThatThrownBy(() -> SecretStore.of(withNull, Set.of()))
                .isInstanceOf(NullPointerException.class);

        assertThat(SecretStore.isValidName("azAZ09._-")).isTrue();
        assertThat(SecretStore.isValidName("a".repeat(64))).isTrue();
        assertThat(SecretStore.isValidName("bad`char")).isFalse();
        assertThat(SecretStore.isValidName("bad{char")).isFalse();
        assertThat(SecretStore.isValidName("bad@char")).isFalse();
        assertThat(SecretStore.isValidName("bad[char")).isFalse();
        assertThat(SecretStore.isValidName("bad/char")).isFalse();
        assertThat(SecretStore.isValidName("bad:char")).isFalse();
    }
}
