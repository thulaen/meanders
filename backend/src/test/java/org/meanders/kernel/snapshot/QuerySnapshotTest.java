// REQ: REQ-25-003
// REQ: REQ-25-006
package org.meanders.kernel.snapshot;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.DoubleRange;
import net.jqwik.api.constraints.LongRange;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.CanonicalUrl;
import org.meanders.kernel.core.ContentType;
import org.meanders.kernel.core.PageKey;
import org.meanders.kernel.core.SchemaVersion;
import org.meanders.kernel.core.Score;
import org.meanders.kernel.core.SiteId;

/** Unit and property tests for QuerySnapshot and CO_RANKING_PACK invariants. */
class QuerySnapshotTest {

    private static final SiteId SITE_A = new SiteId(
            UUID.fromString("11111111-1111-4111-8111-111111111111"));
    private static final SiteId SITE_B = new SiteId(
            UUID.fromString("22222222-2222-4222-8222-222222222222"));
    private static final TimeWindow WIN = new TimeWindow(
            Instant.parse("2026-12-01T00:00:00Z"),
            Instant.parse("2026-12-07T00:00:00Z"));
    private static final PageKey P1 =
            PageKey.firstPage(SITE_A, ContentType.THREAD, 10L);
    private static final PageKey P2 =
            new PageKey(SITE_A, ContentType.THREAD, 10L, 2);
    private static final PageKey OTHER_SITE_P =
            PageKey.firstPage(SITE_B, ContentType.THREAD, 10L);
    private static final CanonicalUrl U1 = CanonicalUrl.parse(
            "https://forum.example/threads/topic.10/");
    private static final CanonicalUrl U2 = CanonicalUrl.parse(
            "https://forum.example/threads/topic.10/page-2");

    @Test
    void metricsValidatesZeroAndPositiveImpressionBoundaries() {
        QuerySnapshot.Metrics zero = new QuerySnapshot.Metrics(
                0L, 0L, new Score(0.0), -0.0);
        assertThat(Double.doubleToRawLongBits(zero.averagePosition())).isZero();

        QuerySnapshot.Metrics exact = new QuerySnapshot.Metrics(
                10L, 10L, new Score(1.0), 1.0);
        assertThat(exact.clicks()).isEqualTo(10L);

        assertThatThrownBy(() -> new QuerySnapshot.Metrics(
                -1L, 0L, new Score(0.0), 0.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.Metrics(
                5L, -1L, new Score(0.0), 1.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.Metrics(
                5L, 6L, new Score(1.0), 1.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.Metrics(
                0L, 0L, new Score(0.1), 0.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.Metrics(
                0L, 0L, new Score(0.0), 1.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.Metrics(
                1L, 0L, new Score(0.0), 0.99))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.Metrics(
                10L, 0L, new Score(0.5), 1.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.Metrics(
                10L, 10L, new Score(0.9), 1.0))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void coRankingPackCopiesListAndEnforcesMultiPageCanonicalInvariant() {
        QuerySnapshot.Metrics m = new QuerySnapshot.Metrics(
                100L, 12L, new Score(0.12), 3.4);
        QuerySnapshot.RankedPage rp1 =
                new QuerySnapshot.RankedPage(P1, U1, m, true);
        QuerySnapshot.RankedPage rp2 =
                new QuerySnapshot.RankedPage(P2, U2, m, false);
        List<QuerySnapshot.RankedPage> input = new ArrayList<>(
                List.of(rp1, rp2));

        QuerySnapshot.RankingPack pack = new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.CO_RANKING_PACK,
                Optional.of(P1), input, SchemaVersion.V1);
        input.clear();

        QuerySnapshot snap = new QuerySnapshot(
                SITE_A, "forum optimization", WIN, m, pack);
        assertThat(snap.rankingPack().packType())
                .isEqualTo(QuerySnapshot.PackType.CO_RANKING_PACK);
        assertThat(snap.rankingPack().rankedPages())
                .containsExactly(rp1, rp2);
        assertThatThrownBy(() -> snap.rankingPack().rankedPages().add(rp1))
                .isInstanceOf(UnsupportedOperationException.class);
    }

    @Test
    void rankingPackSupportsSingleUnclassifiedAndFlipFlopPackTypes() {
        QuerySnapshot.Metrics m = new QuerySnapshot.Metrics(
                100L, 12L, new Score(0.12), 3.4);
        QuerySnapshot.RankedPage rp1 =
                new QuerySnapshot.RankedPage(P1, U1, m, true);
        QuerySnapshot.RankedPage rp1NoWin =
                new QuerySnapshot.RankedPage(P1, U1, m, false);
        QuerySnapshot.RankedPage rp2 =
                new QuerySnapshot.RankedPage(P2, U2, m, false);

        QuerySnapshot.RankingPack singleEmpty = new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.SINGLE_PAGE,
                Optional.empty(), List.of(), SchemaVersion.V1);
        QuerySnapshot.RankingPack singleOne = new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.SINGLE_PAGE,
                Optional.of(P1), List.of(rp1), SchemaVersion.V1);
        QuerySnapshot.RankingPack unclassified = new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.UNCLASSIFIED_MULTI_PAGE,
                Optional.empty(), List.of(rp1NoWin, rp2), SchemaVersion.V1);
        QuerySnapshot.RankingPack flipFlop = new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.FLIP_FLOP_CANNIBALIZING,
                Optional.of(P1), List.of(rp1, rp2), SchemaVersion.V1);
        assertThat(singleEmpty.rankedPages()).isEmpty();
        assertThat(singleOne.canonicalPage()).contains(P1);
        assertThat(unclassified.packType())
                .isEqualTo(QuerySnapshot.PackType.UNCLASSIFIED_MULTI_PAGE);
        assertThat(flipFlop.packType())
                .isEqualTo(QuerySnapshot.PackType.FLIP_FLOP_CANNIBALIZING);
    }

    @Test
    void rankingPackRejectsInvalidCardinalityDuplicatesAndWinners() {
        QuerySnapshot.Metrics m = new QuerySnapshot.Metrics(
                50L, 5L, new Score(0.1), 2.0);
        QuerySnapshot.RankedPage rp1 =
                new QuerySnapshot.RankedPage(P1, U1, m, true);
        QuerySnapshot.RankedPage rp1NoWin =
                new QuerySnapshot.RankedPage(P1, U1, m, false);
        QuerySnapshot.RankedPage rp2Win =
                new QuerySnapshot.RankedPage(P2, U2, m, true);
        QuerySnapshot.RankedPage rp2NoWin =
                new QuerySnapshot.RankedPage(P2, U2, m, false);

        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.CO_RANKING_PACK,
                Optional.of(P1), List.of(rp1), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.FLIP_FLOP_CANNIBALIZING,
                Optional.of(P1), List.of(rp1), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.UNCLASSIFIED_MULTI_PAGE,
                Optional.empty(), List.of(), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.SINGLE_PAGE,
                Optional.of(P1), List.of(rp1, rp2NoWin), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.CO_RANKING_PACK,
                Optional.of(P1), List.of(rp1, rp1NoWin), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.CO_RANKING_PACK,
                Optional.of(P2), List.of(rp1, rp2Win), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rankingPackRejectsCanonicalMismatchAndCrossSitePages() {
        QuerySnapshot.Metrics m = new QuerySnapshot.Metrics(
                50L, 5L, new Score(0.1), 2.0);
        QuerySnapshot.RankedPage rp1 =
                new QuerySnapshot.RankedPage(P1, U1, m, true);
        QuerySnapshot.RankedPage rp1NoWin =
                new QuerySnapshot.RankedPage(P1, U1, m, false);
        QuerySnapshot.RankedPage rp2NoWin =
                new QuerySnapshot.RankedPage(P2, U2, m, false);
        QuerySnapshot.RankedPage foreign =
                new QuerySnapshot.RankedPage(OTHER_SITE_P, U1, m, true);

        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.CO_RANKING_PACK,
                Optional.of(P2), List.of(rp1, rp2NoWin), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.CO_RANKING_PACK,
                Optional.of(P1), List.of(rp1NoWin, rp2NoWin), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.CO_RANKING_PACK,
                Optional.empty(), List.of(rp1, rp2NoWin), SchemaVersion.V1))
                .isInstanceOf(IllegalArgumentException.class);

        QuerySnapshot.RankingPack foreignPack = new QuerySnapshot.RankingPack(
                QuerySnapshot.PackType.SINGLE_PAGE,
                Optional.of(OTHER_SITE_P), List.of(foreign), SchemaVersion.V1);
        assertThatThrownBy(() -> new QuerySnapshot(
                SITE_A, "query", WIN, m, foreignPack))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Property
    void validMetricsAlwaysSatisfyClickAndPositionBounds(
            @ForAll @LongRange(min = 1L, max = 100_000L) long impressions,
            @ForAll @DoubleRange(min = 1.0, max = 100.0) double pos) {
        long clicks = impressions / 2L;
        Score ctr = new Score((double) clicks / (double) impressions);
        QuerySnapshot.Metrics m = new QuerySnapshot.Metrics(
                impressions, clicks, ctr, pos);
        assertThat(m.clicks()).isLessThanOrEqualTo(m.impressions());
        assertThat(m.averagePosition()).isGreaterThanOrEqualTo(1.0);
    }
}
