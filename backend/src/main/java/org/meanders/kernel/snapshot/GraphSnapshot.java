// REQ: REQ-25-003
// REQ: REQ-25-006
package org.meanders.kernel.snapshot;

import java.time.Instant;
import java.util.*;
import org.meanders.kernel.core.*;

/** Immutable link-graph and KG summary snapshot (Part 25, Gap 238). */
public record GraphSnapshot(
        SiteId siteId, Instant capturedAt, SchemaVersion schemaVersion,
        LinkGraph linkGraph, KgSummary knowledgeGraph) {
    public static final int MAX_RELATION_LENGTH = 64;
    public static final int MAX_ENTITY_KEY_LENGTH = 128;
    public GraphSnapshot {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(capturedAt, "capturedAt");
        Objects.requireNonNull(schemaVersion, "schemaVersion");
        Objects.requireNonNull(linkGraph, "linkGraph");
        Objects.requireNonNull(knowledgeGraph, "knowledgeGraph");
        validateSite(siteId, linkGraph, knowledgeGraph);
    }
    private static void validateSite(SiteId id, LinkGraph lg, KgSummary kg) {
        if (lg.nodes().stream().anyMatch(n -> !n.siteId().equals(id))
                || kg.entityPages().values().stream().flatMap(Set::stream)
                        .anyMatch(p -> !p.siteId().equals(id))) {
            throw new IllegalArgumentException("cross-site graph page");
        }
    }

    /** Directed link-graph edge between two distinct same-site pages. */
    public record Edge(
            PageKey source, PageKey target, Score weight, String relation) {
        public Edge {
            Objects.requireNonNull(source, "source");
            Objects.requireNonNull(target, "target");
            Objects.requireNonNull(weight, "weight");
            SnapshotText.requireToken(relation, MAX_RELATION_LENGTH, "rel");
            if (!source.siteId().equals(target.siteId())
                    || source.equals(target)) {
                throw new IllegalArgumentException("invalid graph edge");
            }
        }
    }

    /** Immutable node/edge adjacency and centrality summary. */
    public record LinkGraph(
            Set<PageKey> nodes, List<Edge> edges,
            Map<PageKey, Score> centrality) {
        public LinkGraph {
            nodes = Set.copyOf(nodes);
            edges = List.copyOf(edges);
            centrality = Map.copyOf(centrality);
            Set<PageKey> ns = nodes;
            if (edges.stream().anyMatch(e -> !ns.contains(e.source())
                    || !ns.contains(e.target()))
                    || !ns.containsAll(centrality.keySet())) {
                throw new IllegalArgumentException("graph ref outside nodes");
            }
        }
        public Set<PageKey> outboundFrom(PageKey src) {
            Objects.requireNonNull(src, "source");
            return edges.stream().filter(e -> e.source().equals(src))
                    .map(Edge::target)
                    .collect(java.util.stream.Collectors.toUnmodifiableSet());
        }
        public Set<PageKey> inboundTo(PageKey dst) {
            Objects.requireNonNull(dst, "target");
            return edges.stream().filter(e -> e.target().equals(dst))
                    .map(Edge::source)
                    .collect(java.util.stream.Collectors.toUnmodifiableSet());
        }
    }

    /** Immutable knowledge-graph entity and claim coverage summary. */
    public record KgSummary(
            int entityCount, int claimCount,
            Map<String, Set<PageKey>> entityPages, Score coverage) {
        public KgSummary {
            Objects.requireNonNull(coverage, "coverage");
            entityPages = Map.copyOf(validateEntityPages(entityPages));
            if (entityCount < entityPages.size() || claimCount < 0) {
                throw new IllegalArgumentException("invalid kg counts");
            }
        }
        private static Map<String, Set<PageKey>> validateEntityPages(
                Map<String, Set<PageKey>> raw) {
            Objects.requireNonNull(raw, "entityPages");
            Map<String, Set<PageKey>> out = new HashMap<>(raw.size());
            for (var e : raw.entrySet()) {
                String k = SnapshotText.requireToken(
                        e.getKey(), MAX_ENTITY_KEY_LENGTH, "entityKey");
                out.put(k, Set.copyOf(e.getValue()));
            }
            return out;
        }
    }
}
