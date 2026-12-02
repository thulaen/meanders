# Meanders specification

This directory holds the Meanders specification, one design document per
part. The [handoff brief](../handoff-brief.md) is the input. Accepted
[ADRs](../adr/README.md) override it where they differ.

## Outline

The owner approved this outline in the build conversation on 2026-12-01, with
four changes from the first proposal, plus part 21 added later (ADR-0018):
DataForSEO is removed (ADR-0005),
publishing and the second project are dropped (ADR-0006, ADR-0007), a
bootstrap part is added (part 20) and a patent research appendix is added
(appendix A, ADR-0014). Part numbers stay fixed so other documents can link
to them.

| Part | Title | Purpose | Status |
|---|---|---|---|
| 0 | Index and reading guide | Map of the specification and the status of each part. | This file |
| 1 | Context, goals, non-goals | Design-doc framing, first release scope, success measure. | Not started |
| 2 | Domain model and glossary | Core entities, site identifier, multi-site readiness. | Not started |
| 3 | Architecture | Modules, boundaries, schemas, plug-in format, process isolation, compute backend, workers. | Not started |
| 4 | Infrastructure | Topology, RAM budget and scheduler, storage and drives, caches, updates. | Not started |
| 5 | Data and integrations | Google OAuth, quotas, XenForo sync, ledger migration, retention. | Not started |
| 6 | Language and retrieval | The 28 NLP techniques, retrieval, knowledge graph, link graph. | Not started |
| 7 | Methods framework | Plug-in interface for the methods and meta-algorithms. | Not started |
| 8 | Ranking, learning, evaluation | Pipeline, autotuner, labeled set, shadow mode, model registry. | Not started |
| 9 | Ledger and planning | Port of the plugin rules as settings and policy. | Not started |
| 10 | XenForo add-on | Flow, signing, health panel, GA4 tagging, test forum. | Not started |
| 11 | MCP toolkit and policy | Tool tiers, dry-run, versioning, audit, reservations. | Not started |
| 12 | Dashboard and design system | Frontend architecture, tokens, accessibility, pages. | Not started |
| 13 | Security and privacy | Threat models, secrets, supply chain, record of processing. | Not started |
| 14 | Reliability and operations | Backups, RPO and RTO, SLOs, observability, fault injection. | Not started |
| 15 | Quality gates | Tier table placing every item of the owner's list, adapted NASA rules, MC/DC. | Not started |
| 16 | Release | The seven gates, signing, SBOM, provenance. | Not started |
| 17 | [Process and documentation](17-process-and-documentation.md) | Trunk rules, reviews, agent coordination, documentation standard. | Draft, questions resolved |
| 18 | Open questions | Each open item with a proposed answer. | Not started |
| 19 | Gap traceability | Table mapping all 96 gaps to the part that covers them. | Not started |
| 20 | Bootstrap | The review skills and hooks built under ADR-0015. | Not started |
| 21 | [Search model](21-search-model.md) | Learns how Google ranks the forum from recorded history, and publishes signal weights (ADR-0018). | Draft for owner review |
| 22 | [Operations and reliability additions](22-operations-and-reliability.md) | Twelve selected ideas from the owner's retired design pack, specified for Java (ADR-0024). | Draft for owner review |
| A | [Patent research](appendix-a-patent-research.md) | Family list, then verified patents (ADR-0014). | Family list approved (ADR-0017) |

Each part is added in its own reviewed commit.

## How to read a part

Each part has context, goals and non-goals, design, alternatives considered
and cross-cutting concerns, and an open questions section when needed. Open
points end with a proposed answer and a question for the owner.
