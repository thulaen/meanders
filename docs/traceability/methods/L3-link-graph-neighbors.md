# Traceability: family L3, link-graph neighbors

Status: Approved with its part (ADR-0029, ADR-0073, ADR-0082) (format: [README](../README.md))
Part: [L3](../../methods/L3-link-graph-neighbors.md)

## Requirements

| ID | Requirement | Section | Test cases | Edge cases | Code |
|---|---|---|---|---|---|
| REQ-L3-001 | L3.1 scores candidate destinations by co-citation similarity when co-linked by at least `linkgraph.cocitation_min_shared` parent pages. | L3.1 Co-citation similarity | Two pages co-linked by 5 threads score higher than two pages co-linked by 1. | Shared co-citers below `linkgraph.cocitation_min_shared`, expect score 0.0 (derived). | none yet |
| REQ-L3-002 | L3.2 scores candidate destinations by bibliographic coupling when sharing at least `linkgraph.bibcoupling_min_shared` outbound reference targets. | L3.2 Bibliographic coupling similarity | Two guides linking to the same 4 reference threads score high. | Page has zero outbound links, expect score 0.0 without divide-by-zero (derived). | none yet |
| REQ-L3-003 | L3.3 computes Adamic-Adar inverse-log-degree neighbor similarity over shared neighbors with degree at least `linkgraph.aa_min_degree`. | L3.3 Adamic-Adar neighbor similarity | Shared neighbor of degree 3 contributes more than shared neighbor of high degree. | Shared neighbor has degree 1, expect excluded by `linkgraph.aa_min_degree` so log(1) never causes divide-by-zero (derived). | none yet |
| REQ-L3-004 | L3.4 computes Resource Allocation inverse-degree similarity across common neighbors capped at `linkgraph.ra_max_neighbor_degree`. | L3.4 Resource Allocation index | Produces strictly higher relative weight for low-degree bridges than L3.3. | No common neighbors exist, expect score 0.0 (derived). | none yet |
| REQ-L3-005 | L3.5 computes bounded-iteration SimRank structural equivalence with decay `linkgraph.simrank_decay` over the local link neighborhood. | L3.5 SimRank structural equivalence | Two pages linked from structurally similar parent guides score positively even with zero direct shared neighbors. | Isolated node with zero in-links, expect SimRank 0.0 with all other nodes (derived). | none yet |
| REQ-L3-006 | L3.6 runs bounded-iteration Personalized PageRank (`linkgraph.ppr_damping`) seeded at the source page over the forum link graph. | L3.6 Personalized PageRank link-graph proximity | Ranks 2-hop strongly connected pages above distant 5-hop pages. | Source page is a sink with zero out-links, expect dangling mass handled cleanly (derived). | none yet |
| REQ-L3-007 | L3.7 computes Katz path-decay proximity over length-2 and length-3 paths weighted by `linkgraph.katz_beta`. | L3.7 Katz path-decay proximity | Pair connected by three 2-hop paths outscores pair connected by one 3-hop path. | No paths of length 2 or 3 exist, expect score 0.0 (derived). | none yet |
| REQ-L3-008 | L3.8 computes log-scaled preferential affinity between source and destination degrees capped at `linkgraph.pa_degree_cap`. | L3.8 Degree-capped preferential affinity | Caps degree contribution at `linkgraph.pa_degree_cap` so a 500-link page does not dominate a 100-link page. | Either page has degree 0, expect bounded log(1 + d) score without -Inf (derived). | none yet |
| REQ-L3-009 | L3.9 partitions the forum link graph into communities via Louvain modularity (`linkgraph.louvain_resolution`) to score intra-community link cohesion. | L3.9 Community-aware link cohesion (Louvain) | Assigns dense cluster of related threads to one community. | Disconnected graph components, expect each component partitioned independently (derived). | none yet |
| REQ-L3-010 | L3.10 surfaces unlinked triangle-closure candidates `(A, C)` where at least `linkgraph.triangle_min_intermediates` intermediate pages `B` satisfy `A -> B -> C`. | L3.10 Directed triangle closure | Given `A -> B -> C` with no `A -> C` link, surfaces `C` as a candidate. | `A -> C` link already exists, expect excluded from triangle-closure suggestions (derived). | none yet |
| REQ-L3-011 | Each L3 method is gated by an OpenFeature flag `methods.l3.<number>` (default off while unbuilt) that is removed once built, after which no agent or meta-algorithm can switch it off (ADR-0017). | Feature flags and telemetry | Unbuilt method with flag off does not execute; built method has its flag removed (derived). | Flag left past removal date fails Tier 2 flag-expiry gate (derived). | none yet |
| REQ-L3-012 | Each L3 method emits telemetry reporting call count, p50 and p95 duration, candidate counts returned, and community/degree statistics. | Feature flags and telemetry | Execute L3 graph scoring and verify call count, p50 and p95 duration, candidate counts returned, and community/degree metrics update (derived). | High-cardinality page IDs excluded from metric tags (derived). | none yet |

## Findings

None. All findings are closed.
