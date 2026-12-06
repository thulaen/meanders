// REQ: REQ-02-031
// REQ: REQ-09-014
// REQ: REQ-25-006
package org.meanders.kernel.core;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Map;
import java.util.OptionalInt;
import java.util.UUID;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.AlphaChars;
import net.jqwik.api.constraints.IntRange;
import net.jqwik.api.constraints.LongRange;
import net.jqwik.api.constraints.StringLength;
import org.junit.jupiter.api.Test;

/** Edge-case, adversarial security, and jqwik tests for CanonicalUrl. */
class CanonicalUrlEdgeTest {

    private static final SiteId SITE = new SiteId(
            UUID.fromString("33333333-3333-4333-8333-333333333333"));

    private static OptionalInt postPage(PostId postId) {
        Map<Long, Integer> map = Map.of(90940L, 4, 100L, 1, 77L, 2);
        Integer page = map.get(postId.value());
        return page == null ? OptionalInt.empty() : OptionalInt.of(page);
    }

    @Test
    void chainedNavPageAndPostSegmentsNormalizeIdempotently() {
        String root = "https://forum.example/threads/slug.76365/";
        assertThat(CanonicalUrl.parse(root + "page-1/post-100").value())
                .isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "latest/post-100").value())
                .isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "post-50/post-100").value())
                .isEqualTo(root);
        CanonicalUrl moved = CanonicalUrl.parse(
                root + "page-2/post-90940", CanonicalUrlEdgeTest::postPage);
        assertThat(moved.value()).isEqualTo(root + "page-4/");
        assertThat(moved.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.THREAD, 76365L, 4));
        assertThat(CanonicalUrl.parse(
                root + "page-2/post-100", CanonicalUrlEdgeTest::postPage)
                .value()).isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "page-2/page-4/").value())
                .isEqualTo(root + "page-4/");
    }

    @Test
    void rejectsUnicodeDigitsFullwidthHexAndHostSmuggling() {
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "http://forum.example:8\u0660/threads/a.1/"))
                .isInstanceOf(IllegalArgumentException.class);
        CanonicalUrl uniId = CanonicalUrl.parse(
                "https://forum.example/threads/slug.1\u0660/");
        assertThat(uniId.extractPageKey(SITE)).isEmpty();
        assertThat(CanonicalUrl.parse(
                "https://forum.example/threads/a.1/page-1\u0660/").value())
                .isEqualTo("https://forum.example/threads/a.1/page-1\u0660/");
        CanonicalUrl fwHex = CanonicalUrl.parse(
                "https://forum.example/threads/x%\uFF14\uFF11.1/");
        assertThat(fwHex.comparisonKey())
                .isEqualTo("https://forum.example/threads/x%\uFF14\uFF11.1/");
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://forum.example%2Fthreads/slug.1/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://evil.example\\forum.example/threads/a.1/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://bad~host.example/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://bad!host.example/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https://.forum.example/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https://forum.example./"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https://forum..example/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "\u0000https://forum.example/\u0000"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void extractsEdgeCaseAndEmptyPageKeysSafely() {
        CanonicalUrl external = CanonicalUrl.parse(
                "https://forum.example/about/");
        CanonicalUrl badId = CanonicalUrl.parse(
                "https://forum.example/threads/not-a-number/");
        CanonicalUrl rootOnly = CanonicalUrl.parse("https://forum.example/");
        CanonicalUrl hugePage = CanonicalUrl.parse(
                "https://forum.example/threads/guide.500/page-2147483648/");
        CanonicalUrl dotLeading = CanonicalUrl.parse(
                "https://forum.example/threads/.500/");
        CanonicalUrl maxPage = CanonicalUrl.parse(
                "https://forum.example/threads/guide.500/page-2147483647/");
        CanonicalUrl otherSec = CanonicalUrl.parse(
                "https://forum.example/members/guide.500/");
        CanonicalUrl zeroId = CanonicalUrl.parse(
                "https://forum.example/threads/guide.0/");
        assertThat(dotLeading.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.THREAD, 500L, 1));
        assertThat(maxPage.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.THREAD, 500L,
                        Integer.MAX_VALUE));
        assertThat(otherSec.extractPageKey(SITE)).isEmpty();
        assertThat(zeroId.extractPageKey(SITE)).isEmpty();
        assertThat(external.extractPageKey(SITE)).isEmpty();
        assertThat(badId.extractPageKey(SITE)).isEmpty();
        assertThat(rootOnly.extractPageKey(SITE)).isEmpty();
        assertThat(hugePage.extractPageKey(SITE)).isEmpty();
    }

    @Test
    void rejectsNonCanonicalDirectConstructionAndMalformedSchemes() {
        assertThatThrownBy(() -> new CanonicalUrl(
                "https://forum.example/threads/a.1/page-1/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("no-scheme"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("://forum.example/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("a://forum.example/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https://?q=1"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https://#h"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https://@forum.example/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("ftp://forum.example/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://forum.example/a b"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://forum.example/\u007F"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https:///only-path"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https://u@forum.example/"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsMalformedPortsAndInvalidPostPageMappings() {
        assertThatThrownBy(() -> CanonicalUrl.parse("https://:8080/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse("https://forum.example:0/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://forum.example:65536/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://forum.example:abc/"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> CanonicalUrl.parse(
                "https://forum.example/threads/a.1/post-5",
                id -> OptionalInt.of(0)))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Property
    void parseIsIdempotentForChainedPagePostAndNavSegments(
            @ForAll @AlphaChars @StringLength(min = 1, max = 12) String slug,
            @ForAll @LongRange(min = 1L, max = 999_999L) long id,
            @ForAll @IntRange(min = 1, max = 50) int page) {
        String raw = "HTTPS://Forum.Example/threads/" + slug + "." + id
                + "/page-1/page-" + page + "/latest?utm=1#top";
        CanonicalUrl once = CanonicalUrl.parse(raw);
        CanonicalUrl twice = CanonicalUrl.parse(once.value());
        assertThat(twice).isEqualTo(once);
        assertThat(once.value()).endsWith("/");
        assertThat(once.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.THREAD, id, page));
    }
}
