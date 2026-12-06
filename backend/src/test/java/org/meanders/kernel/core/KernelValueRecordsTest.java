// REQ: REQ-02-031
// REQ: REQ-09-014
// REQ: REQ-25-006
// REQ: REQ-25-013
package org.meanders.kernel.core;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.UUID;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.DoubleRange;
import net.jqwik.api.constraints.IntRange;
import net.jqwik.api.constraints.LongRange;
import org.junit.jupiter.api.Test;

/** Unit and jqwik property tests for kernel core value records. */
class KernelValueRecordsTest {

    private static final UUID SITE_A =
            UUID.fromString("11111111-1111-4111-8111-111111111111");
    private static final UUID SITE_B =
            UUID.fromString("22222222-2222-4222-8222-222222222222");

    @Test
    void siteIdAndRunIdParseTrimmedUuidsAndRejectInvalid() {
        SiteId site = SiteId.parse("  " + SITE_A + "  ");
        RunId run = RunId.parse(" " + SITE_B + "\t");
        assertThat(site.value()).isEqualTo(SITE_A);
        assertThat(run.value()).isEqualTo(SITE_B);
        assertThatThrownBy(() -> SiteId.parse("not-a-uuid"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> RunId.parse(""))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void contentTypeRoundTripsWireNamesAndRejectsUnknown() {
        for (ContentType type : ContentType.values()) {
            assertThat(ContentType.fromWireName(type.wireName()))
                    .isEqualTo(type);
            assertThat(ContentType.fromWireName(
                    " " + type.wireName().toUpperCase(java.util.Locale.ROOT)))
                    .isEqualTo(type);
        }
        assertThatThrownBy(() -> ContentType.fromWireName("forum"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> ContentType.fromWireName("   "))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void pageKeySeparatesPagesContentTypesAndSitesAndValidatesBounds() {
        SiteId a = new SiteId(SITE_A);
        SiteId b = new SiteId(SITE_B);
        PageKey threadP1 = PageKey.firstPage(a, ContentType.THREAD, 500L);
        PageKey threadP4 = new PageKey(a, ContentType.THREAD, 500L, 4);
        PageKey resourceP1 = PageKey.firstPage(a, ContentType.RESOURCE, 500L);
        PageKey externalP1 = PageKey.firstPage(a, ContentType.EXTERNAL, 500L);
        PageKey otherSite = PageKey.firstPage(b, ContentType.THREAD, 500L);

        assertThat(threadP1.pageNumber()).isEqualTo(1);
        assertThat(threadP1).isNotEqualTo(threadP4);
        assertThat(threadP1).isNotEqualTo(resourceP1);
        assertThat(threadP1).isNotEqualTo(externalP1);
        assertThat(threadP1).isNotEqualTo(otherSite);
        assertThatThrownBy(() -> new PageKey(a, ContentType.THREAD, 0L, 1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PageKey(a, ContentType.THREAD, 1L, 0))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void threadIdPostIdAndSchemaVersionEnforcePositiveBounds() {
        assertThat(new ThreadId(1L).value()).isEqualTo(1L);
        assertThat(new PostId(1L).value()).isEqualTo(1L);
        assertThat(new SchemaVersion(1)).isEqualTo(SchemaVersion.V1);
        assertThat(SchemaVersion.V1.value()).isEqualTo(1);
        assertThat(SchemaVersion.V1.label()).isEqualTo("v1");
        SchemaVersion v2 = new SchemaVersion(2);
        assertThat(v2.label()).isEqualTo("v2");
        assertThat(SchemaVersion.V1.compareTo(v2)).isNegative();
        assertThat(v2.compareTo(SchemaVersion.V1)).isPositive();
        assertThat(v2.compareTo(new SchemaVersion(2))).isZero();
        assertThat(java.util.List.of(v2, SchemaVersion.V1).stream()
                .sorted().toList()).containsExactly(SchemaVersion.V1, v2);

        assertThatThrownBy(() -> new ThreadId(0L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ThreadId(-5L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PostId(0L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PostId(-1L))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new SchemaVersion(0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new SchemaVersion(-2))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void correlationIdEnforcesPrintableAsciiAndMaxLength() {
        String max = "a".repeat(CorrelationId.MAX_LENGTH);
        assertThat(new CorrelationId(max).value()).isEqualTo(max);
        assertThat(new CorrelationId("!~09azAZ-_").value())
                .isEqualTo("!~09azAZ-_");
        assertThatThrownBy(() -> new CorrelationId(""))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new CorrelationId("a".repeat(129)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new CorrelationId("bad space"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new CorrelationId("bad\nline"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new CorrelationId("del\u007Fchar"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void scoreEnforcesUnitIntervalAndOrdering() {
        Score zero = new Score(0.0);
        Score negZero = new Score(-0.0);
        Score half = new Score(0.5);
        Score one = new Score(1.0);
        assertThat(negZero).isEqualTo(zero);
        assertThat(Double.doubleToRawLongBits(negZero.value())).isZero();
        assertThat(negZero.meets(zero)).isTrue();
        assertThat(negZero.compareTo(zero)).isZero();
        assertThat(half.meets(zero)).isTrue();
        assertThat(half.meets(half)).isTrue();
        assertThat(half.meets(one)).isFalse();
        assertThat(zero.compareTo(one)).isNegative();
        assertThat(one.compareTo(zero)).isPositive();
        assertThat(half.compareTo(new Score(0.5))).isZero();
        assertThat(java.util.List.of(one, zero).stream().sorted().toList())
                .containsExactly(zero, one);

        assertThatThrownBy(() -> new Score(-0.001))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Score(1.001))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Score(Double.NaN))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Score(Double.POSITIVE_INFINITY))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new Score(Double.NEGATIVE_INFINITY))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void derivationKeyIsDeterministicFrameSafeAndValidatesHex() {
        DerivationKey k1 = DerivationKey.of("ab", "c");
        DerivationKey k2 = DerivationKey.of("a", "bc");
        DerivationKey k3 = DerivationKey.of("cd", "e");
        DerivationKey k1Again = DerivationKey.of("ab", "c");
        assertThat(k1).isEqualTo(k1Again);
        assertThat(k1).isNotEqualTo(k2);
        assertThat(k1).isNotEqualTo(k3);
        assertThat(DerivationKey.of("a").digest()).isEqualTo(
                "4162fddd39a3e4225e8e2392eced237f"
                        + "beb34e6e218b5647d27bd4d2b9c0da24");
        assertThat(k1.digest()).hasSize(64).matches("[0-9a-f]{64}");

        String allHex = "0123456789abcdef".repeat(4);
        assertThat(new DerivationKey(allHex).digest()).isEqualTo(allHex);
        assertThatThrownBy(() -> new DerivationKey("a".repeat(63)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DerivationKey("A".repeat(64)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DerivationKey("/" + "0".repeat(63)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DerivationKey(":" + "0".repeat(63)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DerivationKey("`" + "0".repeat(63)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DerivationKey("g" + "0".repeat(63)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> DerivationKey.of())
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> DerivationKey.digestWith("NO-SUCH-ALG", "x"))
                .isInstanceOf(IllegalStateException.class);
    }

    @Property
    void scoreOrderingIsReflexiveAndBounded(
            @ForAll @DoubleRange(min = 0.0, max = 1.0) double v) {
        Score s = new Score(v);
        assertThat(s.meets(s)).isTrue();
        assertThat(s.meets(new Score(0.0))).isTrue();
        assertThat(new Score(1.0).meets(s)).isTrue();
        assertThat(s.compareTo(new Score(v))).isZero();
    }

    @Property
    void pageKeyDistinctPageNumbersNeverCollide(
            @ForAll @LongRange(min = 1L, max = 1_000_000L) long id,
            @ForAll @IntRange(min = 2, max = 500) int page) {
        SiteId site = new SiteId(SITE_A);
        PageKey p1 = PageKey.firstPage(site, ContentType.THREAD, id);
        PageKey pk = new PageKey(site, ContentType.THREAD, id, page);
        assertThat(p1).isNotEqualTo(pk);
    }

    @Property
    void derivationKeyPrefixFramingPreventsConcatCollisions(
            @ForAll String left, @ForAll String right) {
        DerivationKey first = DerivationKey.of(left + "x", right);
        DerivationKey second = DerivationKey.of(left, "x" + right);
        assertThat(first).isNotEqualTo(second);
    }
}
