// REQ: REQ-27-008
// REQ: REQ-32-006
package org.meanders.settings.internal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.error.Result;
import org.meanders.settings.api.ChangePrincipal;
import org.meanders.settings.api.ChangePrincipal.Role;
import org.meanders.settings.api.FeatureFlagMeta;
import org.meanders.settings.api.FeatureFlagMeta.Lifecycle;
import org.meanders.settings.api.FeatureFlagMeta.Stage;
import org.meanders.settings.api.SettingRegistry;
import org.meanders.settings.api.SettingSpec;
import org.meanders.settings.api.SettingValue.FlagVal;

/** Tests for all 21 OpenFeature flags, lifecycle dates, and M1.10 switches. */
class OpenFeatureFlagCatalogTest {

    private static final ChangePrincipal OWNER = new ChangePrincipal(
            Role.OWNER, "owner-1", "webauthn", null, null);
    private static final ChangePrincipal OPERATOR = new ChangePrincipal(
            Role.OPERATOR, "op-1", "mcp", null, "cli-1");

    @Test
    void registersAll21Part27FlagsWithDefaultOffAndMatchesRegistry() {
        var settingsReg = new DefaultSettingRegistry();
        var flagCatalog = new OpenFeatureFlagCatalog();
        var clock = Clock.fixed(
                Instant.parse("2026-12-06T00:00:00Z"), ZoneOffset.UTC);

        assertThat(flagCatalog.all()).hasSize(21);
        assertThat(flagCatalog.find("knowledge.graphrag")).isPresent();
        for (SettingSpec spec : settingsReg.flagSpecs()) {
            assertThat(((FlagVal) spec.defaultValue()).enabled()).isFalse();
            assertThat(flagCatalog.find(spec.key())).isPresent();
        }
        Result<Integer> ok = flagCatalog.validateReadiness(
                settingsReg, clock, Set.of());
        assertThat(ok.isOk()).isTrue();
        assertThat(ok.orElseThrow()).isEqualTo(21);
    }

    @Test
    void failsReadinessOnExpiredRemovalDateUnlessExtendedByAdr() {
        var settingsReg = new DefaultSettingRegistry();
        var expiredClock = Clock.fixed(
                Instant.parse("2027-04-01T00:00:00Z"), ZoneOffset.UTC);
        var defaultCatalog = new OpenFeatureFlagCatalog();

        Result<Integer> expired = defaultCatalog.validateReadiness(
                settingsReg, expiredClock, Set.of());
        assertThat(expired.isErr()).isTrue();
        assertThat(expired.errorOption().orElseThrow().eventCode().value())
                .isEqualTo("FLAGS.EXPIRED_REMOVAL_DATE");

        var singleReg = singleFlagRegistry(false);
        var extendedCatalog = new OpenFeatureFlagCatalog(List.of(
                new FeatureFlagMeta("knowledge.graphrag", "knowledge", "test",
                        new Lifecycle(Stage.VERIFY, true,
                                LocalDate.of(2027, 3, 31),
                                "ADR-0099",
                                LocalDate.of(2027, 6, 30)))));
        assertThat(extendedCatalog.validateReadiness(
                singleReg, expiredClock, Set.of()).isOk()).isTrue();
    }

    @Test
    void enforcesM110KillSwitchOnGraduation() {
        var singleReg = singleFlagRegistry(false);
        var clock = Clock.fixed(
                Instant.parse("2026-12-06T00:00:00Z"), ZoneOffset.UTC);
        var graduating = new OpenFeatureFlagCatalog(List.of(
                new FeatureFlagMeta("knowledge.graphrag", "knowledge", "test",
                        new Lifecycle(Stage.GRADUATE_AND_REMOVE, true,
                                LocalDate.of(2027, 3, 31), null, null))));
        var noKsGraduating = new OpenFeatureFlagCatalog(List.of(
                new FeatureFlagMeta("knowledge.graphrag", "knowledge", "test",
                        new Lifecycle(Stage.GRADUATE_AND_REMOVE, false,
                                LocalDate.of(2027, 3, 31), null, null))));

        Result<Integer> missingKs = graduating.validateReadiness(
                singleReg, clock, Set.of());
        assertThat(missingKs.isErr()).isTrue();
        assertThat(missingKs.errorOption().orElseThrow().eventCode().value())
                .isEqualTo("FLAGS.KILL_SWITCH_UNVERIFIED");
        assertThat(noKsGraduating.validateReadiness(singleReg, clock, Set.of())
                .isOk()).isTrue();

        var ksRegistry = new M110KillSwitchRegistry();
        ksRegistry.markVerified("knowledge.graphrag");
        assertThat(graduating.validateReadiness(
                singleReg, clock, ksRegistry.verifiedSwitches()).isOk())
                .isTrue();
    }

    @Test
    void enforcesOwnerOnlyKillSwitchTogglesAndBlankValidation() {
        var ksRegistry = new M110KillSwitchRegistry();
        assertThatThrownBy(() -> ksRegistry.markVerified(" "))
                .isInstanceOf(IllegalArgumentException.class);

        var ownerAdr = new ChangePrincipal(
                Role.OWNER_WITH_ADR, "owner-1", "webauthn", "ADR-0099", null);
        assertThat(ksRegistry.isKilled("knowledge.graphrag")).isFalse();
        assertThat(ksRegistry.setKillSwitch(
                "knowledge.graphrag", true, OPERATOR).isErr()).isTrue();
        assertThat(ksRegistry.setKillSwitch(
                "knowledge.graphrag", true, ownerAdr).isOk()).isTrue();
        assertThat(ksRegistry.setKillSwitch(
                "knowledge.graphrag", true, OWNER).isOk()).isTrue();
        assertThat(ksRegistry.isKilled("knowledge.graphrag")).isTrue();
        assertThat(ksRegistry.setKillSwitch(
                "knowledge.graphrag", false, OWNER).isOk()).isTrue();
        assertThat(ksRegistry.isKilled("knowledge.graphrag")).isFalse();
    }

    @Test
    void rejectsDuplicateInvalidMetadataAndRegistryMismatches() {
        var meta = new FeatureFlagMeta("knowledge.graphrag", "knowledge",
                "desc", new Lifecycle(Stage.INTRODUCE, false,
                        LocalDate.of(2027, 3, 31), null, null));
        assertThatThrownBy(
                () -> new OpenFeatureFlagCatalog(List.of(meta, meta)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Lifecycle(Stage.INTRODUCE, false,
                LocalDate.of(2027, 3, 31), "bad-adr",
                LocalDate.of(2027, 6, 30)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Lifecycle(Stage.INTRODUCE, false,
                LocalDate.of(2027, 3, 31), "ADR-0099",
                LocalDate.of(2027, 3, 31)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Lifecycle(Stage.INTRODUCE, false,
                LocalDate.of(2027, 3, 31), null, LocalDate.of(2027, 6, 30)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new FeatureFlagMeta(" ", "k", "p",
                meta.lifecycle()))
                .isInstanceOf(IllegalArgumentException.class);

        var singleCat = new OpenFeatureFlagCatalog(List.of(meta));
        var onReg = singleFlagRegistry(true);
        var clock = Clock.fixed(
                Instant.parse("2026-12-06T00:00:00Z"), ZoneOffset.UTC);
        assertThat(singleCat.validateReadiness(onReg, clock, Set.of())
                .errorOption().orElseThrow().eventCode().value())
                .isEqualTo("FLAGS.NON_OFF_DEFAULT");
        assertThat(singleCat.validateReadiness(
                new DefaultSettingRegistry(), clock, Set.of())
                .errorOption().orElseThrow().eventCode().value())
                .isEqualTo("FLAGS.REGISTRY_MISMATCH");
    }

    private static SettingRegistry singleFlagRegistry(boolean defaultOn) {
        var real = new DefaultSettingRegistry();
        SettingSpec base = real.find("knowledge.graphrag").orElseThrow();
        SettingSpec custom = new SettingSpec(base.key(), base.ownerPart(),
                new FlagVal(defaultOn), base.constraint(), base.meta());
        return new SettingRegistry() {
            @Override public java.util.Optional<SettingSpec> find(String key) {
                return base.key().equals(key)
                        ? java.util.Optional.of(custom)
                        : java.util.Optional.empty();
            }

            @Override public java.util.Collection<SettingSpec> all() {
                return List.of(custom);
            }

            @Override public Set<String> keys() {
                return Set.of(custom.key());
            }

            @Override
            public java.util.Map<String, org.meanders.settings.api.SettingValue>
                    defaults() {
                return java.util.Map.of(custom.key(), custom.defaultValue());
            }

            @Override public java.util.Collection<SettingSpec> flagSpecs() {
                return List.of(custom);
            }
        };
    }
}
