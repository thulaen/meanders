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
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.IntRange;
import net.jqwik.api.constraints.LongRange;
import org.junit.jupiter.api.Test;
import org.meanders.kernel.core.ContentType;
import org.meanders.kernel.core.PageKey;
import org.meanders.kernel.core.SchemaVersion;
import org.meanders.kernel.core.Score;
import org.meanders.kernel.core.SiteId;

/** Unit and property tests for GraphSnapshot, LinkGraph, and KgSummary. */
class GraphSnapshotTest {

    private static final SiteId SITE_A = new SiteId(
            UUID.fromString("11111111-1111-4111-8111-111111111111"));
    private static final SiteId SITE_B = new SiteId(
            UUID.fromString("22222222-2222-4222-8222-222222222222"));
    private static final Instant NOW = Instant.parse("2026-12-05T12:00:00Z");
    private static final PageKey P1 =
            PageKey.firstPage(SITE_A, ContentType.THREAD, 1L);
    private static final PageKey P2 =
            PageKey.firstPage(SITE_A, ContentType.THREAD, 2L);
    private static final PageKey P3 =
            PageKey.firstPage(SITE_A, ContentType.RESOURCE, 3L);
    private static final PageKey OTHER_P =
            PageKey.firstPage(SITE_B, ContentType.THREAD, 1L);

    @Test
    void linkGraphDefensivelyCopiesAndComputesAdjacency() {
        Set<PageKey> nodes = new HashSet<>(Set.of(P1, P2, P3));
        GraphSnapshot.Edge e12 = new GraphSnapshot.Edge(
                P1, P2, new Score(0.9), "internal_body");
        GraphSnapshot.Edge e13 = new GraphSnapshot.Edge(
                P1, P3, new Score(0.4), "sidebar");
        List<GraphSnapshot.Edge> edges = new ArrayList<>(List.of(e12, e13));
        Map<PageKey, Score> centrality = new HashMap<>();
        centrality.put(P1, new Score(0.75));

        GraphSnapshot.LinkGraph lg = new GraphSnapshot.LinkGraph(
                nodes, edges, centrality);
        nodes.add(OTHER_P);
        edges.clear();
        centrality.clear();

        assertThat(lg.nodes()).containsExactlyInAnyOrder(P1, P2, P3);
        assertThat(lg.outboundFrom(P1)).containsExactlyInAnyOrder(P2, P3);
        assertThat(lg.outboundFrom(P2)).isEmpty();
        assertThat(lg.inboundTo(P2)).containsExactly(P1);
        assertThat(lg.inboundTo(P1)).isEmpty();
        assertThatThrownBy(() -> lg.nodes().add(OTHER_P))
                .isInstanceOf(UnsupportedOperationException.class);
        assertThatThrownBy(() -> lg.edges().add(e12))
                .isInstanceOf(UnsupportedOperationException.class);
        assertThatThrownBy(() -> lg.centrality().put(P2, new Score(0.1)))
                .isInstanceOf(UnsupportedOperationException.class);
    }

    @Test
    void kgSummaryAndGraphSnapshotDeeplyCopyEntityPages() {
        GraphSnapshot.LinkGraph lg = new GraphSnapshot.LinkGraph(
                Set.of(P1, P2), List.of(), Map.of());
        Set<PageKey> entitySet = new HashSet<>(Set.of(P1, P2));
        Map<String, Set<PageKey>> entityMap = new HashMap<>();
        entityMap.put("entity:alpha", entitySet);
        GraphSnapshot.KgSummary kg = new GraphSnapshot.KgSummary(
                1, 0, entityMap, new Score(0.6));
        entitySet.add(P3);
        entityMap.put("entity:beta", Set.of(P3));

        GraphSnapshot snap = new GraphSnapshot(
                SITE_A, NOW, SchemaVersion.V1, lg, kg);
        Set<PageKey> alphaPages = Objects.requireNonNull(
                snap.knowledgeGraph().entityPages().get("entity:alpha"));
        assertThat(alphaPages).containsExactlyInAnyOrder(P1, P2);
        assertThat(snap.knowledgeGraph().entityPages())
                .doesNotContainKey("entity:beta");
        assertThatThrownBy(() -> alphaPages.add(P3))
                .isInstanceOf(UnsupportedOperationException.class);
        assertThatThrownBy(() -> snap.knowledgeGraph().entityPages()
                .put("x", Set.of()))
                .isInstanceOf(UnsupportedOperationException.class);
    }

    @Test
    void edgeAndLinkGraphRejectSelfLoopsAndUnknownNodes() {
        assertThatThrownBy(() -> new GraphSnapshot.Edge(
                P1, P1, new Score(0.5), "rel"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new GraphSnapshot.Edge(
                P1, OTHER_P, new Score(0.5), "rel"))
                .isInstanceOf(IllegalArgumentException.class);

        GraphSnapshot.Edge e12 = new GraphSnapshot.Edge(
                P1, P2, new Score(0.5), "rel");
        assertThatThrownBy(() -> new GraphSnapshot.LinkGraph(
                Set.of(P1), List.of(e12), Map.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new GraphSnapshot.LinkGraph(
                Set.of(P2), List.of(e12), Map.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new GraphSnapshot.LinkGraph(
                Set.of(P1), List.of(), Map.of(P2, new Score(0.5))))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void kgSummaryAndGraphSnapshotRejectInvalidCountsAndCrossSiteData() {
        assertThatThrownBy(() -> new GraphSnapshot.KgSummary(
                0, 0, Map.of("e1", Set.of(P1)), new Score(0.5)))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new GraphSnapshot.KgSummary(
                1, -1, Map.of("e1", Set.of(P1)), new Score(0.5)))
                .isInstanceOf(IllegalArgumentException.class);

        GraphSnapshot.LinkGraph foreignLg = new GraphSnapshot.LinkGraph(
                Set.of(OTHER_P), List.of(), Map.of());
        GraphSnapshot.KgSummary emptyKg = new GraphSnapshot.KgSummary(
                0, 0, Map.of(), new Score(0.0));
        assertThatThrownBy(() -> new GraphSnapshot(
                SITE_A, NOW, SchemaVersion.V1, foreignLg, emptyKg))
                .isInstanceOf(IllegalArgumentException.class);

        GraphSnapshot.LinkGraph okLg = new GraphSnapshot.LinkGraph(
                Set.of(P1), List.of(), Map.of());
        GraphSnapshot.KgSummary foreignKg = new GraphSnapshot.KgSummary(
                1, 1, Map.of("e1", Set.of(OTHER_P)), new Score(0.5));
        assertThatThrownBy(() -> new GraphSnapshot(
                SITE_A, NOW, SchemaVersion.V1, okLg, foreignKg))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Property
    void linkGraphAdjacencyIsSymmetricBetweenOutboundAndInbound(
            @ForAll @LongRange(min = 1L, max = 10_000L) long srcId,
            @ForAll @IntRange(min = 1, max = 500) int offset) {
        PageKey src = PageKey.firstPage(SITE_A, ContentType.THREAD, srcId);
        PageKey dst = PageKey.firstPage(
                SITE_A, ContentType.THREAD, srcId + offset);
        GraphSnapshot.Edge e = new GraphSnapshot.Edge(
                src, dst, new Score(0.5), "body");
        GraphSnapshot.LinkGraph lg = new GraphSnapshot.LinkGraph(
                Set.of(src, dst), List.of(e), Map.of(src, new Score(0.5)));
        assertThat(lg.outboundFrom(src)).containsExactly(dst);
        assertThat(lg.inboundTo(dst)).containsExactly(src);
    }
}
