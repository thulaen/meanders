// REQ: REQ-02-031
// REQ: REQ-09-014
// REQ: REQ-25-006
package org.meanders.kernel.core;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.Map;
import java.util.OptionalInt;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** Unit tests for CanonicalUrl core normalization & PageKey extraction. */
class CanonicalUrlTest {

    private static final SiteId SITE = new SiteId(
            UUID.fromString("33333333-3333-4333-8333-333333333333"));

    private static OptionalInt postPage(PostId postId) {
        Map<Long, Integer> map = Map.of(90940L, 4, 100L, 1, 77L, 2);
        Integer page = map.get(postId.value());
        return page == null ? OptionalInt.empty() : OptionalInt.of(page);
    }

    @Test
    void normalizesSchemeHostDefaultPortsQueryFragmentAndSlashes() {
        assertThat(CanonicalUrl.parse(
                "  HTTPS://Forum.Example:443/threads/slug.76365/?utm=1#top ")
                .value())
                .isEqualTo("https://forum.example/threads/slug.76365/");
        assertThat(CanonicalUrl.parse(
                "HTTP://Forum.Example:80//threads///slug.76365")
                .value())
                .isEqualTo("http://forum.example/threads/slug.76365/");
        assertThat(CanonicalUrl.parse(
                "https://forum.example:8443/threads/slug.76365?a=1")
                .value())
                .isEqualTo("https://forum.example:8443/threads/slug.76365/");
        assertThat(CanonicalUrl.parse(
                "http://forum.example:443/threads/slug.76365#frag")
                .value())
                .isEqualTo("http://forum.example:443/threads/slug.76365/");
        assertThat(CanonicalUrl.parse(
                "https://forum.example:80/threads/slug.76365#frag?q=1")
                .value())
                .isEqualTo("https://forum.example:80/threads/slug.76365/");
        assertThat(CanonicalUrl.parse(
                "https://forum.example:1/threads/slug.76365?a=1#b").value())
                .isEqualTo("https://forum.example:1/threads/slug.76365/");
        assertThat(CanonicalUrl.parse(
                "https://forum.example:65535/threads/slug.76365").value())
                .isEqualTo("https://forum.example:65535/threads/slug.76365/");
        assertThat(CanonicalUrl.parse("https://forum.example?x=1").value())
                .isEqualTo("https://forum.example/");
        assertThat(CanonicalUrl.parse("https://forum.example#sec").value())
                .isEqualTo("https://forum.example/");
        assertThat(CanonicalUrl.parse("https://forum.example/a!~").value())
                .isEqualTo("https://forum.example/a!~/");
        assertThat(CanonicalUrl.parse(
                "https://AZ-09.Example/threads/AZ@[.1/").value())
                .isEqualTo("https://az-09.example/threads/AZ@[.1/");
    }

    @Test
    void dropsNavAndPage1AndPreservesPage2Plus() {
        String root = "https://forum.example/threads/slug.76365/";
        assertThat(CanonicalUrl.parse(root + "latest").value()).isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "UNREAD/").value())
                .isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "reply").value()).isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "page-1").value()).isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "PAGE-1/latest").value())
                .isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "page-2").value())
                .isEqualTo(root + "page-2/");
        assertThat(CanonicalUrl.parse(root + "page-2147483647").value())
                .isEqualTo(root + "page-2147483647/");
        assertThat(CanonicalUrl.parse(root + "PAGE-4/latest").value())
                .isEqualTo(root + "page-4/");
    }

    @Test
    void resolvesPostSegmentsAndLeavesNonNumericPageTokensIntact() {
        String root = "https://forum.example/threads/slug.76365/";
        assertThat(CanonicalUrl.parse(root + "post-90940").value())
                .isEqualTo(root);
        assertThat(CanonicalUrl.parse(
                root + "post-77", CanonicalUrlTest::postPage).value())
                .isEqualTo(root + "page-2/");
        assertThat(CanonicalUrl.parse(
                root + "post-0", CanonicalUrlTest::postPage).value())
                .isEqualTo(root + "post-0/");
        assertThat(CanonicalUrl.parse(
                root + "post-1", CanonicalUrlTest::postPage).value())
                .isEqualTo(root);
        assertThat(CanonicalUrl.parse(root + "page-").value())
                .isEqualTo(root + "page-/");
        assertThat(CanonicalUrl.parse(root + "page--1").value())
                .isEqualTo(root + "page--1/");
        assertThat(CanonicalUrl.parse(root + "page-1-2").value())
                .isEqualTo(root + "page-1-2/");
        assertThat(CanonicalUrl.parse(
                root + "post-90940", CanonicalUrlTest::postPage).value())
                .isEqualTo(root + "page-4/");
        assertThat(CanonicalUrl.parse(
                root + "POST-100/", CanonicalUrlTest::postPage).value())
                .isEqualTo(root);
        assertThat(CanonicalUrl.parse(
                root + "post-99999", CanonicalUrlTest::postPage).value())
                .isEqualTo(root);
        assertThat(CanonicalUrl.parse(
                root + "post-abc", CanonicalUrlTest::postPage).value())
                .isEqualTo(root + "post-abc/");
        assertThat(CanonicalUrl.parse(root + "page-0").value())
                .isEqualTo(root + "page-0/");
        assertThat(CanonicalUrl.parse(
                root + "page-99999999999999999999").value())
                .isEqualTo(root + "page-99999999999999999999/");
        assertThat(CanonicalUrl.parse(root + "page-2147483648").value())
                .isEqualTo(root + "page-2147483648/");
    }

    @Test
    void preservesPercentEncodingInValueAndDecodesOnlyForComparison() {
        CanonicalUrl upper = CanonicalUrl.parse(
                "https://forum.example/threads/caf%C3%A9.42/");
        CanonicalUrl lower = CanonicalUrl.parse(
                "https://forum.example/threads/caf%c3%a9.42");
        CanonicalUrl literal = CanonicalUrl.parse(
                "https://forum.example/threads/caf\u00e9.42/");
        assertThat(upper.value())
                .isEqualTo("https://forum.example/threads/caf%C3%A9.42/");
        assertThat(upper.comparisonKey())
                .isEqualTo("https://forum.example/threads/caf\u00e9.42/");
        assertThat(lower.comparisonKey()).isEqualTo(upper.comparisonKey());
        assertThat(literal.comparisonKey()).isEqualTo(upper.comparisonKey());

        CanonicalUrl malformed = CanonicalUrl.parse(
                "https://forum.example/threads/100%ZZ-test.1/%a/%");
        assertThat(malformed.comparisonKey()).isEqualTo(
                "https://forum.example/threads/100%ZZ-test.1/%a/%/");
        CanonicalUrl halfHex = CanonicalUrl.parse(
                "https://forum.example/threads/%4G-%00-%0F-%7a.1/");
        assertThat(halfHex.comparisonKey()).isEqualTo(
                "https://forum.example/threads/%4G-\u0000-\u000f-z.1/");
    }

    @Test
    void extractsDistinctPageKeysForThreadsResourcesAndMultiPageUrls() {
        CanonicalUrl threadP1 = CanonicalUrl.parse(
                "https://forum.example/threads/guide.500/");
        CanonicalUrl threadP4 = CanonicalUrl.parse(
                "https://forum.example/forum/threads/renamed.500/page-4/");
        CanonicalUrl numericOnly = CanonicalUrl.parse(
                "https://forum.example/threads/500/");
        CanonicalUrl resourceP1 = CanonicalUrl.parse(
                "https://forum.example/resources/guide.500/");
        CanonicalUrl resourceP2 = CanonicalUrl.parse(
                "https://forum.example/resources/guide.500/page-2/");

        assertThat(threadP1.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.THREAD, 500L, 1));
        assertThat(threadP4.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.THREAD, 500L, 4));
        assertThat(numericOnly.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.THREAD, 500L, 1));
        assertThat(resourceP1.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.RESOURCE, 500L, 1));
        assertThat(resourceP2.extractPageKey(SITE))
                .contains(new PageKey(SITE, ContentType.RESOURCE, 500L, 2));
        assertThat(threadP1.extractPageKey(SITE))
                .isNotEqualTo(resourceP1.extractPageKey(SITE));
        assertThat(threadP1.extractPageKey(SITE))
                .isNotEqualTo(threadP4.extractPageKey(SITE));
    }
}
