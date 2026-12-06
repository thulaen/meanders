// REQ: REQ-27-008
// REQ: REQ-32-006
package org.meanders.settings.internal;

import static org.assertj.core.api.Assertions.assertThat;

import dev.openfeature.sdk.ErrorCode;
import dev.openfeature.sdk.ImmutableContext;
import dev.openfeature.sdk.MutableContext;
import dev.openfeature.sdk.Reason;
import dev.openfeature.sdk.Value;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.settings.api.ChangePrincipal;
import org.meanders.settings.api.ChangePrincipal.Role;
import org.meanders.settings.api.SettingValue.FlagVal;

/** Unit tests for OpenFeature SettingsFeatureFlagProvider. */
class SettingsFeatureFlagProviderTest {

    private static final UUID SITE_UUID =
            UUID.fromString("33333333-3333-4333-8333-333333333333");
    private static final ChangePrincipal OWNER = new ChangePrincipal(
            Role.OWNER, "owner-1", "webauthn", null, null);

    @Test
    void evaluatesSiteFlagsFailClosedDefaultOffAndKillSwitchOverride() {
        var reg = new DefaultSettingRegistry();
        var val = new DefaultSettingsValidator(reg);
        Clock clock = Clock.fixed(
                Instant.parse("2026-12-06T13:00:00Z"), ZoneOffset.UTC);
        var repo = new InMemorySettingsRepository(reg, val, clock);
        var ks = new M110KillSwitchRegistry();
        var provider = new SettingsFeatureFlagProvider(
                new OpenFeatureFlagCatalog(), repo, ks);
        assertThat(provider.getMetadata().getName())
                .isEqualTo("meanders-settings");

        var siteCtx = new ImmutableContext(SITE_UUID.toString());
        var uninit = provider.getBooleanEvaluation(
                "knowledge.graphrag", Boolean.TRUE, siteCtx);
        assertThat(uninit.getValue()).isFalse();
        assertThat(uninit.getVariant()).isEqualTo("off");

        repo.compareAndSet(new SiteId(SITE_UUID), 1L,
                Map.of("knowledge.graphrag", new FlagVal(true)));
        var enabled = provider.getBooleanEvaluation(
                "knowledge.graphrag", Boolean.FALSE, siteCtx);
        assertThat(enabled.getValue()).isTrue();
        assertThat(enabled.getVariant()).isEqualTo("on");
        assertThat(enabled.getReason())
                .isEqualTo(Reason.TARGETING_MATCH.name());

        ks.setKillSwitch("knowledge.graphrag", true, OWNER);
        var killed = provider.getBooleanEvaluation(
                "knowledge.graphrag", Boolean.TRUE, siteCtx);
        assertThat(killed.getValue()).isFalse();
        assertThat(killed.getReason()).isEqualTo(Reason.DISABLED.name());
        assertThat(killed.getErrorCode()).isNull();
    }

    @Test
    void rejectsUnknownFlagAndInvalidTargetingKeys() {
        var reg = new DefaultSettingRegistry();
        Clock clock = Clock.fixed(
                Instant.parse("2026-12-06T13:00:00Z"), ZoneOffset.UTC);
        var repo = new InMemorySettingsRepository(reg,
                new DefaultSettingsValidator(reg), clock);
        var provider = new SettingsFeatureFlagProvider(
                new OpenFeatureFlagCatalog(), repo,
                new M110KillSwitchRegistry());
        var siteCtx = new ImmutableContext(SITE_UUID.toString());

        var unknown = provider.getBooleanEvaluation(
                "unknown.flag", Boolean.TRUE, siteCtx);
        assertThat(unknown.getValue()).isFalse();
        assertThat(unknown.getErrorCode()).isEqualTo(ErrorCode.FLAG_NOT_FOUND);

        assertThat(provider.getBooleanEvaluation(
                "knowledge.graphrag", Boolean.TRUE, new MutableContext())
                .getErrorCode()).isEqualTo(ErrorCode.TARGETING_KEY_MISSING);
        assertThat(provider.getBooleanEvaluation(
                "knowledge.graphrag", Boolean.TRUE, new ImmutableContext(" "))
                .getErrorCode()).isEqualTo(ErrorCode.TARGETING_KEY_MISSING);
        assertThat(provider.getBooleanEvaluation(
                "knowledge.graphrag", Boolean.TRUE,
                new ImmutableContext("not-a-uuid")).getErrorCode())
                .isEqualTo(ErrorCode.TARGETING_KEY_MISSING);
    }

    @Test
    void rejectsNonBooleanEvaluationsWithTypeMismatch() {
        var reg = new DefaultSettingRegistry();
        Clock clock = Clock.fixed(
                Instant.parse("2026-12-06T13:00:00Z"), ZoneOffset.UTC);
        var repo = new InMemorySettingsRepository(reg,
                new DefaultSettingsValidator(reg), clock);
        var provider = new SettingsFeatureFlagProvider(
                new OpenFeatureFlagCatalog(), repo,
                new M110KillSwitchRegistry());
        var siteCtx = new ImmutableContext(SITE_UUID.toString());

        assertThat(provider.getStringEvaluation(
                "knowledge.graphrag", "x", siteCtx).getErrorCode())
                .isEqualTo(ErrorCode.TYPE_MISMATCH);
        assertThat(provider.getIntegerEvaluation(
                "knowledge.graphrag", 1, siteCtx).getErrorCode())
                .isEqualTo(ErrorCode.TYPE_MISMATCH);
        assertThat(provider.getDoubleEvaluation(
                "knowledge.graphrag", 1.0, siteCtx).getErrorCode())
                .isEqualTo(ErrorCode.TYPE_MISMATCH);
        assertThat(provider.getObjectEvaluation(
                "knowledge.graphrag", new Value("v"), siteCtx).getErrorCode())
                .isEqualTo(ErrorCode.TYPE_MISMATCH);
    }
}
