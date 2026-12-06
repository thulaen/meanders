// REQ: REQ-26-007
package org.meanders.settings.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.List;
import java.util.UUID;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.LongRange;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.SiteId;
import org.meanders.settings.api.EntityTag.IfMatch;
import org.meanders.settings.api.SettingValue.IntVal;
import org.meanders.settings.api.VersionConflict.SettingDiff;
import org.meanders.settings.internal.DefaultSettingRegistry;
import org.meanders.settings.internal.DefaultSettingsValidator;

/** Unit and property tests for EntityTag, IfMatch, and VersionConflict. */
class EntityTagAndConflictTest {

    private static final SiteId SITE = new SiteId(
            UUID.fromString("11111111-1111-4111-8111-111111111111"));

    @Test
    void formatsParsesAndComparesStrongAndWeakEntityTags() {
        EntityTag strong = EntityTag.strong(4L);
        EntityTag weak = EntityTag.weak(4L);
        assertThat(strong.headerValue()).isEqualTo("\"v4\"");
        assertThat(weak.headerValue()).isEqualTo("W/\"v4\"");

        assertThat(EntityTag.parse("\"v4\"")).contains(strong);
        assertThat(EntityTag.parse(" \"4\" ")).contains(strong);
        assertThat(EntityTag.parse("W/\"v4\"")).contains(weak);
        assertThat(EntityTag.parse("W/\"4\"")).contains(weak);
        assertThat(strong.strongMatches(EntityTag.strong(4L))).isTrue();
        assertThat(strong.strongMatches(EntityTag.strong(5L))).isFalse();
        assertThat(strong.strongMatches(weak)).isFalse();
        assertThat(weak.strongMatches(strong)).isFalse();
        assertThat(weak.weakMatches(strong)).isTrue();
        assertThat(weak.weakMatches(EntityTag.strong(5L))).isFalse();

        for (String bad : new String[] {
                "", "v4", "\"\"", "\"v\"", "\"v0\"", "\"v-1\"", "\"+1\"",
                "\"v+1\"", "\"v:1\"", "\"v1\u0661\"", "w/\"v4\"",
                "\"v99999999999999999999999\"", "\"v1a\"",
                "\"12", "v1\"", "W/"}) {
            assertThat(EntityTag.parse(bad)).isEmpty();
        }
        assertThatThrownBy(() -> EntityTag.strong(0L))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void parsesIfMatchHeadersAndRejectsInvalidForms() {
        EntityTag v3 = EntityTag.strong(3L);
        assertThat(EntityTag.parseIfMatch(null)).isEmpty();
        assertThat(EntityTag.parseIfMatch("   ")).isEmpty();
        assertThat(EntityTag.parseIfMatch("*").orElseThrow().matches(v3))
                .isTrue();
        assertThat(EntityTag.parseIfMatch("\"v1\", W/\"v3\"")
                .orElseThrow().matches(v3)).isFalse();
        var parsedTags = EntityTag.parseIfMatch("\"v1\", \"v3\"").orElseThrow();
        assertThat(parsedTags.matches(v3)).isTrue();
        assertThat(parsedTags).isEqualTo(new IfMatch.Tags(
                List.of(EntityTag.strong(1L), EntityTag.strong(3L))));
        assertThat(parsedTags.toString()).contains("EntityTag");
        assertThat(EntityTag.parseIfMatch("\"v1\",")).isEmpty();
        assertThat(EntityTag.parseIfMatch("bad")).isEmpty();
        assertThatThrownBy(() -> new IfMatch.Tags(List.of()))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void buildsVersionConflictDomainError() {
        var diff = new SettingDiff("lease.claim_batch",
                new IntVal(1), new IntVal(3), new IntVal(2), true);
        assertThat(diff).isEqualTo(new SettingDiff("lease.claim_batch",
                new IntVal(1), new IntVal(3), new IntVal(2), true));
        assertThat(diff.toString()).contains("lease.claim_batch");
        var conflict = new VersionConflict(
                SITE, 1L, 2L, EntityTag.strong(2L), List.of(diff));
        assertThat(conflict).isEqualTo(new VersionConflict(
                SITE, 1L, 2L, EntityTag.strong(2L), List.of(diff)));
        assertThat(conflict.toString()).contains("VersionConflict");
        var err = conflict.toDomainError();
        assertThat(err.eventCode().value())
                .isEqualTo("SETTINGS.VERSION_CONFLICT");
        assertThat(err.summary()).contains("expected v1, actual v2");
        assertThat(err.metadata().get("etag")).contains("\"v2\"");

        var zeroExp = new VersionConflict(
                SITE, 0L, 1L, EntityTag.strong(1L), List.of());
        assertThat(zeroExp.expectedVersion()).isZero();
        assertThatThrownBy(() -> new SettingDiff(
                " ", null, null, null, false))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new VersionConflict(
                SITE, -1L, 1L, EntityTag.strong(1L), List.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new VersionConflict(
                SITE, 1L, 0L, EntityTag.strong(1L), List.of()))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void validatesSettingsSnapshotVersionAndEtag() {
        var reg = new DefaultSettingRegistry();
        var ok = new DefaultSettingsValidator(reg)
                .validateAll(reg.defaults()).orElseThrow();
        Instant now = Instant.parse("2026-12-06T12:00:00Z");
        var snap = new SettingsSnapshot(
                SITE, 1L, EntityTag.strong(1L), ok, now);
        assertThat(snap.version()).isEqualTo(1L);
        assertThatThrownBy(() -> new SettingsSnapshot(
                SITE, 0L, EntityTag.strong(1L), ok, now))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("etag must match version");
        assertThatThrownBy(() -> new SettingsSnapshot(
                SITE, 1L, EntityTag.weak(1L), ok, now))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("etag must match version");
        assertThatThrownBy(() -> new SettingsSnapshot(
                SITE, 1L, EntityTag.strong(2L), ok, now))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("etag must match version");
    }

    @Property
    void strongEntityTagRoundTripsThroughHeaderFormatting(
            @ForAll @LongRange(min = 1L, max = 1_000_000L) long version) {
        EntityTag tag = EntityTag.strong(version);
        assertThat(EntityTag.parse(tag.headerValue())).contains(tag);
        assertThat(EntityTag.parseIfMatch(tag.headerValue())
                .orElseThrow().matches(tag)).isTrue();
    }
}
