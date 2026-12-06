// REQ: REQ-25-003
// REQ: REQ-25-006
package org.meanders.kernel.snapshot;

import java.util.*;
import org.meanders.kernel.core.*;

/** Immutable query and co-ranking pack snapshot (Part 25, Gap 238). */
public record QuerySnapshot(
        SiteId siteId, String normalizedQuery, TimeWindow window,
        Metrics aggregateMetrics, RankingPack rankingPack) {
    public static final int MAX_QUERY_LENGTH = 256;
    public QuerySnapshot {
        Objects.requireNonNull(siteId, "siteId");
        SnapshotText.requireToken(
                normalizedQuery, MAX_QUERY_LENGTH, "normalizedQuery");
        Objects.requireNonNull(window, "window");
        Objects.requireNonNull(aggregateMetrics, "aggregateMetrics");
        Objects.requireNonNull(rankingPack, "rankingPack");
        for (RankedPage page : rankingPack.rankedPages()) {
            if (!page.pageKey().siteId().equals(siteId)) {
                throw new IllegalArgumentException("cross-site ranked page");
            }
        }
    }

    /** Distinguishes single-page, unclassified, co-ranking, and flip-flop. */
    public enum PackType {
        SINGLE_PAGE, UNCLASSIFIED_MULTI_PAGE, CO_RANKING_PACK,
        FLIP_FLOP_CANNIBALIZING
    }

    /** Search performance metrics for a query or query-page pair. */
    public record Metrics(
            long impressions, long clicks, Score ctr, double averagePosition) {
        public Metrics {
            if (clicks < 0L || clicks > impressions) {
                throw new IllegalArgumentException("invalid impression counts");
            }
            Objects.requireNonNull(ctr, "ctr");
            averagePosition = SnapshotText.requireFiniteNonNeg(
                    averagePosition, "averagePosition");
            validateRates(impressions, clicks, ctr, averagePosition);
        }
        private static void validateRates(
                long impr, long clicks, Score ctr, double pos) {
            if ((clicks == 0L && ctr.value() != 0.0)
                    || (impr == 0L && pos != 0.0)) {
                throw new IllegalArgumentException("bad zero metrics");
            }
            if (impr > 0L && (pos < 1.0
                    || (clicks == impr && ctr.value() != 1.0))) {
                throw new IllegalArgumentException("bad positive metrics");
            }
        }
    }

    /** Single ranked page entry inside a query ranking pack. */
    public record RankedPage(
            PageKey pageKey, CanonicalUrl canonicalUrl,
            Metrics metrics, boolean canonicalWinner) {
        public RankedPage {
            Objects.requireNonNull(pageKey, "pageKey");
            Objects.requireNonNull(canonicalUrl, "canonicalUrl");
            Objects.requireNonNull(metrics, "metrics");
        }
    }

    /** Multi-page canonical and CO_RANKING_PACK snapshot record. */
    public record RankingPack(
            PackType packType, Optional<PageKey> canonicalPage,
            List<RankedPage> rankedPages, SchemaVersion schemaVersion) {
        public RankingPack {
            Objects.requireNonNull(packType, "packType");
            Objects.requireNonNull(canonicalPage, "canonicalPage");
            Objects.requireNonNull(schemaVersion, "schemaVersion");
            rankedPages = List.copyOf(rankedPages);
            validateCardinality(packType, rankedPages.size());
            validateCanonical(canonicalPage, rankedPages);
        }
        private static void validateCardinality(PackType type, int size) {
            if (type != PackType.SINGLE_PAGE && size < 2) {
                throw new IllegalArgumentException("multi-page needs >= 2");
            }
            if (type == PackType.SINGLE_PAGE && size > 1) {
                throw new IllegalArgumentException("single page allows <= 1");
            }
        }
        private static void validateCanonical(
                Optional<PageKey> canonical, List<RankedPage> pages) {
            Set<PageKey> keys = new HashSet<>(pages.size());
            PageKey winner = null;
            for (RankedPage p : pages) {
                if (!keys.add(p.pageKey())) {
                    throw new IllegalArgumentException("duplicate pageKey");
                }
                if (p.canonicalWinner()) {
                    if (winner != null) {
                        throw new IllegalArgumentException("multiple winners");
                    }
                    winner = p.pageKey();
                }
            }
            if (!canonical.equals(Optional.ofNullable(winner))) {
                throw new IllegalArgumentException("canonical pack mismatch");
            }
        }
    }
}
