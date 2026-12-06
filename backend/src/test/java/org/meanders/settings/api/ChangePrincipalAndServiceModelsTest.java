// REQ: REQ-27-004
package org.meanders.settings.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.error.DomainError;
import org.meanders.kernel.error.ErrorCode;
import org.meanders.kernel.error.ErrorMetadata;
import org.meanders.observability.api.AuditEvent;
import org.meanders.settings.api.ChangePrincipal.Role;
import org.meanders.settings.api.SettingPolicy.ChangeAuthority;
import org.meanders.settings.api.SettingsService.UpdateMode;
import org.meanders.settings.api.SettingsService.UpdateResult;

/** Unit tests for ChangePrincipal and SettingsService model invariants. */
class ChangePrincipalAndServiceModelsTest {

    private static final SiteId SITE = new SiteId(
            UUID.fromString("22222222-2222-4222-8222-222222222222"));

    @Test
    void enforcesChangePrincipalAuthorityAndAdrValidation() {
        var ownerAdr = new ChangePrincipal(
                Role.OWNER_WITH_ADR, "o", "m", "ADR-0076", null);
        var owner = new ChangePrincipal(Role.OWNER, "o", "m", "ADR-0076", null);
        var system = new ChangePrincipal(Role.SYSTEM, "s", "m", null, null);
        var op = new ChangePrincipal(Role.OPERATOR, "op", "m", null, "c1");

        assertThat(ownerAdr.permits(ChangeAuthority.OWNER_ADR)).isTrue();
        assertThat(ownerAdr.permits(ChangeAuthority.OWNER)).isTrue();
        assertThat(owner.permits(ChangeAuthority.OWNER_ADR)).isFalse();
        assertThat(owner.permits(ChangeAuthority.OWNER)).isTrue();
        assertThat(system.permits(ChangeAuthority.OWNER)).isTrue();
        assertThat(op.permits(ChangeAuthority.OWNER)).isFalse();
        assertThat(op.permits(ChangeAuthority.OPERATOR)).isTrue();
        assertThat(ownerAdr.auditActorType())
                .isEqualTo(AuditEvent.ActorType.OWNER);
        assertThat(op.auditActorType()).isEqualTo(AuditEvent.ActorType.AGENT);
        assertThat(system.auditActorType())
                .isEqualTo(AuditEvent.ActorType.SYSTEM);
        assertThat(owner.adrRef()).isEqualTo("ADR-0076");
        assertThat(op.clientId()).isEqualTo("c1");

        assertThatThrownBy(() -> new ChangePrincipal(
                Role.OWNER_WITH_ADR, "o", "m", null, null))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ChangePrincipal(
                Role.OWNER_WITH_ADR, "o", "m", "bad-adr", null))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ChangePrincipal(
                Role.OWNER, " ", "m", null, null))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ChangePrincipal(
                Role.OWNER, "o", " ", null, null))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ChangePrincipal(
                Role.OWNER, "o", "m", "bad-adr", null))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void constructsAndValidatesUpdateResultVariants() {
        var err = new DomainError.Validation(
                ErrorCode.of("ERR.CODE"), "s", ErrorMetadata.empty());
        var conflict = new VersionConflict(SITE, 1L, 2L, EntityTag.strong(2L),
                List.of());
        var snap = new SettingsSnapshot(SITE, 1L, EntityTag.strong(1L),
                new ValidatedSettings(Map.of()),
                Instant.parse("2026-12-06T13:00:00Z"));

        assertThat(new UpdateResult.Applied(snap, false).snapshot())
                .isEqualTo(snap);
        assertThat(new UpdateResult.Conflict(conflict).conflict())
                .isEqualTo(conflict);
        assertThat(new UpdateResult.Denied(err).error()).isEqualTo(err);
        assertThat(new UpdateResult.Invalid(err).error()).isEqualTo(err);
        assertThat(new UpdateResult.RestartRequired(List.of("k"), err).keys())
                .containsExactly("k");
        assertThatThrownBy(() -> new UpdateResult.RestartRequired(
                List.of(), err))
                .isInstanceOf(IllegalArgumentException.class);
        assertThat(UpdateMode.values()).containsExactly(
                UpdateMode.LIVE, UpdateMode.STAGED_FOR_RESTART);
    }
}
