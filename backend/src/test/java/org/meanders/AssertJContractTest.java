// REQ: REQ-15-010
// REQ: REQ-15-122
// REQ: REQ-29-023
// REQ: REQ-33-007
package org.meanders;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.ContentType;
import org.meanders.kernel.core.PageKey;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;
import org.meanders.kernel.error.FailureClass;
import org.meanders.kernel.error.Result;
import org.meanders.observability.api.IncidentKey;
import org.meanders.settings.api.ChangePrincipal;
import org.meanders.settings.api.ChangePrincipal.Role;
import org.meanders.settings.api.EntityTag;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.SettingsSnapshot;
import org.meanders.settings.api.ValidatedSettings;
import org.meanders.settings.internal.DefaultSettingRegistry;
import org.meanders.settings.internal.M110KillSwitchRegistry;

/** AssertJ fluent structured assertion contract tests (ADR-0104). */
class AssertJContractTest {

    private static final SiteId SITE = SiteId.parse(
            "11111111-1111-4111-8111-111111111111");

    @Test
    void assertJVerifiesResultAndSealedDomainErrorStructure() {
        ErrorCode code = ErrorCode.of("settings.validation.bad");
        ErrorMetadata meta = ErrorMetadata.of(Map.of(
                "key", "crawler.concurrency", "module", "settings"));
        DomainError err = new DomainError.Validation(
                code, "value out of range", meta);
        Result<PageKey> failed = Result.err(err);
        Result<PageKey> ok = Result.ok(
                PageKey.firstPage(SITE, ContentType.THREAD, 99L));

        assertThat(failed.isErr()).isTrue();
        assertThat(failed.errorOption())
                .isPresent()
                .get()
                .isInstanceOfSatisfying(DomainError.Validation.class, v -> {
                    assertThat(v.eventCode()).isEqualTo(code);
                    assertThat(v.failureClass())
                            .isEqualTo(FailureClass.INVALID_INPUT);
                    assertThat(v.retryable()).isFalse();
                    assertThat(v.metadata().asMap())
                            .containsEntry("key", "crawler.concurrency")
                            .containsEntry("module", "settings");
                });
        assertThat(ok.valueOption())
                .isPresent()
                .get()
                .returns(SITE, PageKey::siteId)
                .returns(99L, PageKey::xenforoId)
                .returns(1, PageKey::pageNumber);
    }

    @Test
    void assertJVerifiesIncidentKeySettingsSnapshotAndKillSwitch() {
        ErrorCode code = ErrorCode.of("flags.kill_switch");
        DomainError.Transient err = new DomainError.Transient(
                code, "temporary upstream pause");
        IncidentKey key = IncidentKey.from("settings", err, "Registry.java:27");
        assertThat(key)
                .returns("settings", IncidentKey::module)
                .returns(FailureClass.TRANSIENT, IncidentKey::failureClass)
                .satisfies(k -> assertThat(k.digest()).hasSize(64))
                .satisfies(k -> assertThat(k.shortId()).hasSize(16));

        var registry = new DefaultSettingRegistry();
        var snapshot = new SettingsSnapshot(
                SITE, 3L, EntityTag.strong(3L),
                new ValidatedSettings(registry.defaults()),
                Instant.parse("2026-12-06T12:00:00Z"));
        assertThat(snapshot)
                .returns(3L, SettingsSnapshot::version)
                .extracting(s -> s.etag().weak())
                .isEqualTo(false);
        assertThat(List.of(new IntVal(1), new IntVal(2)))
                .extracting(IntVal::value)
                .containsExactlyInAnyOrder(2, 1);

        var killSwitches = new M110KillSwitchRegistry();
        var owner = new ChangePrincipal(
                Role.OWNER, "owner-1", "webauthn", null, null);
        assertThat(killSwitches.isKilled("knowledge.graphrag")).isFalse();
        assertThat(killSwitches.setKillSwitch("knowledge.graphrag", true, owner)
                .isOk()).isTrue();
        assertThat(killSwitches.isKilled("knowledge.graphrag")).isTrue();
    }

    @Test
    void assertJEmitsDiagnosticFailureOnMismatch() {
        assertThatThrownBy(() -> assertThat(List.of("alpha", "beta"))
                .as("expected list mismatch")
                .containsExactly("alpha", "gamma"))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining("expected list mismatch")
                .hasMessageContaining("gamma");
    }
}
