// REQ: REQ-25-003
// REQ: REQ-25-006
package org.meanders.kernel.snapshot;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.IntRange;
import net.jqwik.api.constraints.LongRange;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.CanonicalUrl;
import org.meanders.kernel.core.ContentType;
import org.meanders.kernel.core.DerivationKey;
import org.meanders.kernel.core.PageKey;
import org.meanders.kernel.core.PostId;
import org.meanders.kernel.core.SchemaVersion;
import org.meanders.kernel.core.Score;
import org.meanders.kernel.core.SiteId;
import org.meanders.kernel.core.ThreadId;

/** Unit and property tests for TimeWindow, PageSnapshot, and PostSnapshot. */
class PageAndPostSnapshotTest {

    private static final SiteId SITE_A = new SiteId(
            UUID.fromString("11111111-1111-4111-8111-111111111111"));
    private static final Instant T0 = Instant.parse("2026-12-01T00:00:00Z");
    private static final Instant T1 = Instant.parse("2026-12-02T00:00:00Z");
    private static final Instant T2 = Instant.parse("2026-12-03T00:00:00Z");
    private static final DerivationKey HASH = DerivationKey.of("snapshot-body");

    @Test
    void timeWindowEnforcesOrderAndInclusiveBoundaries() {
        TimeWindow win = new TimeWindow(T0, T2);
        assertThat(win.start()).isEqualTo(T0);
        assertThat(win.end()).isEqualTo(T2);
        assertThat(win.contains(T0)).isTrue();
        assertThat(win.contains(T1)).isTrue();
        assertThat(win.contains(T2)).isTrue();
        assertThat(win.contains(T0.minusNanos(1L))).isFalse();
        assertThat(win.contains(T2.plusNanos(1L))).isFalse();

        TimeWindow point = new TimeWindow(T1, T1);
        assertThat(point.contains(T1)).isTrue();
        assertThatThrownBy(() -> new TimeWindow(T2, T0))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void pageSnapshotDefensivelyCopiesAndExposesConvenienceAccessors() {
        PageKey key = PageKey.firstPage(SITE_A, ContentType.THREAD, 42L);
        CanonicalUrl url = CanonicalUrl.parse(
                "https://forum.example/threads/topic.42/");
        PageSnapshot.Identity id = new PageSnapshot.Identity(
                key, url, Optional.of(new ThreadId(42L)), SchemaVersion.V1);
        List<PostId> posts = new ArrayList<>(List.of(new PostId(10L)));
        Map<String, Score> signals = new HashMap<>();
        signals.put("freshness", new Score(0.8));

        PageSnapshot snap = new PageSnapshot(id, HASH, T1, posts, signals);
        posts.add(new PostId(11L));
        signals.put("extra", new Score(0.2));

        assertThat(snap.pageKey()).isEqualTo(key);
        assertThat(snap.canonicalUrl()).isEqualTo(url);
        assertThat(snap.threadId()).contains(new ThreadId(42L));
        assertThat(snap.schemaVersion()).isEqualTo(SchemaVersion.V1);
        assertThat(snap.postIds()).containsExactly(new PostId(10L));
        assertThat(snap.signals())
                .containsExactlyEntriesOf(Map.of("freshness", new Score(0.8)));
        assertThatThrownBy(() -> snap.postIds().add(new PostId(99L)))
                .isInstanceOf(UnsupportedOperationException.class);
        assertThatThrownBy(() -> snap.signals().put("x", new Score(0.1)))
                .isInstanceOf(UnsupportedOperationException.class);
        assertThatThrownBy(() -> new PageSnapshot(
                id, HASH, T1, List.of(new PostId(1L), new PostId(1L)),
                Map.of())).isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void pageIdentityValidatesThreadAndNonThreadConsistency() {
        PageKey threadKey = PageKey.firstPage(SITE_A, ContentType.THREAD, 7L);
        PageKey resKey = PageKey.firstPage(SITE_A, ContentType.RESOURCE, 7L);
        CanonicalUrl url = CanonicalUrl.parse(
                "https://forum.example/resources/guide.7/");

        PageSnapshot.Identity resId = new PageSnapshot.Identity(
                resKey, url, Optional.empty(), SchemaVersion.V1);
        assertThat(resId.threadId()).isEmpty();

        assertThatThrownBy(() -> new PageSnapshot.Identity(
                threadKey, url, Optional.empty(), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PageSnapshot.Identity(
                threadKey, url, Optional.of(new ThreadId(8L)),
                SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PageSnapshot.Identity(
                resKey, url, Optional.of(new ThreadId(7L)), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void postSnapshotEnforcesImmutabilityVisibilityAndLanguageTags() {
        Set<String> tags = new HashSet<>(Set.of("guide", "faq"));
        PostSnapshot.Body body = new PostSnapshot.Body(
                HASH, T1, 0, tags, SchemaVersion.V1);
        tags.add("mutated");
        assertThat(body.tags()).containsExactlyInAnyOrder("guide", "faq");
        assertThat(body.schemaVersion()).isEqualTo(SchemaVersion.V1);
        assertThatThrownBy(() -> body.tags().add("x"))
                .isInstanceOf(UnsupportedOperationException.class);

        PostSnapshot.Visibility pub = new PostSnapshot.Visibility(
                true, false, "en-US");
        PostSnapshot.Visibility hidden = new PostSnapshot.Visibility(
                false, false, "fr-01");
        PostSnapshot.Visibility tomb = new PostSnapshot.Visibility(
                false, true, "azAZ09");
        PostSnapshot snap = new PostSnapshot(
                SITE_A, new ThreadId(1L), new PostId(2L), body, pub);
        assertThat(snap.visibility()).isEqualTo(pub);
        assertThat(hidden.guestVisible()).isFalse();
        assertThat(tomb.tombstoned()).isTrue();

        assertThatThrownBy(() -> new PostSnapshot.Body(
                HASH, T1, -1, Set.of(), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PostSnapshot.Visibility(true, true, "en"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void snapshotTextValidatesTokenLanguageAndFiniteNonNegBoundaries() {
        String maxTok = "a".repeat(64);
        assertThat(SnapshotText.requireToken(maxTok, 64, "k"))
                .isEqualTo(maxTok);
        assertThat(SnapshotText.requireToken("a b", 64, "k")).isEqualTo("a b");
        assertThat(SnapshotText.requireToken("a~z", 64, "k")).isEqualTo("a~z");
        assertThat(SnapshotText.requireLanguageTag("en")).isEqualTo("en");
        String maxLang = "a".repeat(35);
        assertThat(SnapshotText.requireLanguageTag(maxLang)).isEqualTo(maxLang);
        assertThat(Double.doubleToRawLongBits(
                SnapshotText.requireFiniteNonNeg(-0.0, "v"))).isZero();
        assertThat(SnapshotText.requireFiniteNonNeg(1.5, "v")).isEqualTo(1.5);

        for (String bad : List.of("", " lead", "trail ", "a\tb", "a\u001Fb",
                "a\u007Fb", "a".repeat(65))) {
            assertThatThrownBy(() -> SnapshotText.requireToken(bad, 64, "k"))
                    .isInstanceOf(IllegalArgumentException.class);
        }
        for (String badLang : List.of("a", "a".repeat(36), "-en", "en-",
                "en--US", "en_US", "en@US", "en[US", "en`US", "en{US",
                "en/US", "en:US")) {
            assertThatThrownBy(() -> SnapshotText.requireLanguageTag(badLang))
                    .isInstanceOf(IllegalArgumentException.class);
        }
        assertThatThrownBy(() -> SnapshotText.requireFiniteNonNeg(-0.01, "v"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SnapshotText.requireFiniteNonNeg(
                Double.NaN, "v")).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> SnapshotText.requireFiniteNonNeg(
                Double.POSITIVE_INFINITY, "v"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Property
    void timeWindowOrderingHoldsForAnyNonNegativeSpan(
            @ForAll @LongRange(min = 0L, max = 1_000_000L) long startSec,
            @ForAll @LongRange(min = 0L, max = 1_000_000L) long deltaSec) {
        Instant s = T0.plusSeconds(startSec);
        Instant e = s.plusSeconds(deltaSec);
        TimeWindow w = new TimeWindow(s, e);
        assertThat(w.contains(s)).isTrue();
        assertThat(w.contains(e)).isTrue();
        assertThat(w.contains(s.plusSeconds(deltaSec / 2L))).isTrue();
    }

    @Property
    void pageAndPostWordCountsPreserveIdentityAndBounds(
            @ForAll @LongRange(min = 1L, max = 50_000L) long id,
            @ForAll @IntRange(min = 0, max = 50_000) int words) {
        PageKey pk = PageKey.firstPage(SITE_A, ContentType.THREAD, id);
        CanonicalUrl url = CanonicalUrl.parse(
                "https://forum.example/threads/t." + id + "/");
        PageSnapshot page = new PageSnapshot(
                new PageSnapshot.Identity(pk, url,
                        Optional.of(new ThreadId(id)), SchemaVersion.V1),
                HASH, T1, List.of(new PostId(id)), Map.of("q", new Score(0.5)));
        PostSnapshot post = new PostSnapshot(
                SITE_A, new ThreadId(id), new PostId(id),
                new PostSnapshot.Body(
                        HASH, T1, words, Set.of("tag"), SchemaVersion.V1),
                new PostSnapshot.Visibility(true, false, "en"));
        assertThat(page.pageKey()).isEqualTo(pk);
        assertThat(post.body().wordCount()).isEqualTo(words);
    }
}
