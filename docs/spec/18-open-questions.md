# Open questions

Status: Approved by the owner on 2026-12-02 (amended parts reviewed and approved 2026-12-02)
Part: 18 of the Meanders specification
Related: [handoff brief](../handoff-brief.md), [ADR index](../adr/README.md),
[specification index](README.md), [part 19](19-gap-traceability.md)

## Context

The brief ends with 14 open questions. The owner answered most of them in
ADRs. The parts of the specification raise more questions. This part lists
the open items of every part with a proposed answer, so the owner can approve the
specification in one pass.

## Goals and non-goals

### Goals

* One list of everything that still needs the owner, with a recommendation for
  each.
* A clear line between decisions already made and decisions still open.

### Non-goals

* Repeating the reasoning. Each item points to the part that holds it.

## Design

### Questions from the brief

| # | Question | Answer | Where |
|---|---|---|---|
| 1 | First release scope and phase order | Phase 1 is release 1 | ADR-0001, part 1 |
| 2 | The two remaining release gates | Performance and security | ADR-0002, part 16 |
| 3 | Interim ranking gate | No worse than the champion, plus a floor | ADR-0003, part 8 |
| 4 | Webhooks | Pull-based sync, no inbound port | ADR-0004, part 5 |
| 5 | DataForSEO ownership | Removed from Meanders | ADR-0005 |
| 6 | Publishing | Manual paste. Meanders never publishes | ADR-0006, part 9 |
| 7 | Names and scope of the method families | Approved list, catalog written | ADR-0017, method catalog |
| 8 | The other project on another host | Out of scope | ADR-0007 |
| 9 | Windows MCP bridge | `mcp-remote` | ADR-0008, part 11 |
| 10 | pgvector next to OpenSearch | OpenSearch only for vectors | ADR-0009, part 6 |
| 11 | Apache AGE or tables with JGraphT | Apache AGE, with the tables as fallback | ADR-0010, part 6 |
| 12 | Test databases | Testcontainers with Docker Engine | ADR-0011, part 15 |
| 13 | Open font | Source Sans 3 | ADR-0012, part 12 |
| 14 | Runtime data and backups across the SSDs | Data on the second SSD, backups on an external target | ADR-0013, part 4 |

### Decisions waiting for the owner

Each row is a proposal. The recommendation is what the agents will do if the
owner approves the part without comment.

| # | Item | Part | Recommendation |
|---|---|---|---|
| A | Measurement window default | 1 | Six weeks, a setting |
| B | Holdout share | 1, M4.10 | 5 percent of pages |
| C | Release 1 acceptance test | 1 | The plugin runs without the Sheet and browser search |
| D | Deleted forum text | 2 | Remove text, keep numbers |
| E | Number of modules | 3 | 24, with the search model |
| F | Database role per module | 3 | Yes |
| G | Drive encryption | 4 | Encrypt the second SSD if it can unlock at boot |
| H | Image build tool | 4, ADR-0026 | Buildpacks with `bootBuildImage` |
| I | Quiet hours for heavy jobs | 4 | Local night |
| J | Memory limits | 4 | The table as starting values |
| K | Google Cloud project in production status | 5 | Yes |
| L | Parallel ledger run length | 5 | Two weeks |
| M | Wikidata subset | 6 | Classes that match the topic groups |
| N | Minimum labeled set size | 8 | From the first baseline and the power check |
| O | Weekly audit sample size | 8 | 20 labels |
| P | Agent and owner agreement threshold | 8 | 80 percent |
| Q | Sheet columns for migration | 9 | The three sheets as listed. The owner exports a sample |
| R | Signing algorithm for suggestions | 10 | Ed25519 |
| S | OPA placement | 11 | Small container |
| T | Palette approval | 12 | Preview page |
| U | Email notices | 12 | Optional, off at first |
| V | Certificate authority | 13 | Private |
| W | Multi-factor method | 13 | Authenticator codes, hardware key later |
| X | Recovery objectives | 14 | 15 minutes and 4 hours |
| Y | The backup target | 14, ADR-0013, ADR-0034 | Resolved: the second machine `{BACKUP_HOST}`, no network-attached storage |
| Z | Java vendor build | 16, ADR-0035 | Resolved: Amazon Corretto 25 |
| AA | Keyless or key signing | 16, ADR-0035 | Resolved: pipeline signs with a key in the encrypted settings |
| AB | Function length limit | 15 | 40 lines |
| AC | Coverage and mutation thresholds | 15 | 100 percent line, branch and mutation on core logic. Elsewhere 80 percent line, 70 percent branch and 70 percent mutation |
| AD | Wizard step order | 12 | As listed |
| AE | Deletion tombstone retention | 13 | As long as the oldest backup |
| AF | Trace sampling rate | 14 | 10 percent |
| AG | Release cadence | 16 | Tied to phases, with patch releases as needed |
| AH | Versioning and distribution of releases | 16, ADR-0027 | Conventional commits and GitHub release assets with pinned images |
| AI | Agent-proposed labeling safeguards | 8, ADR-0003 | Approve as written in part 8 |

### Method catalog items

| Item | Where | Recommendation |
|---|---|---|
| Approve agent-proposed methods C1.10, C6.10, L14.10, L18.10, L19.10, L20.10 and M2.10 | Method catalog | Review each record, then approve or reject |
| Approve the starting weights | Method catalog | Approve as proposals. The autotuner moves them inside the bands |
| Sibling-link mesh question in L16 | L16 open question 4 | Decide with L10 |

### Items from earlier ADRs

| Item | Where | Recommendation |
|---|---|---|
| Which ideas from the retired design pack to keep, and its open questions | ADR-0024, part 22 | Approve the twelve ideas as written |
| Docker Desktop licensing | ADR-0023 | Check the terms only if you choose a Windows host |
| Java 25 install | ADR-0022 | Install after the specification is approved |
| Specification approval | AGENTS.md rule 1 | Approve part by part or all at once |

### Status after ADR-0029 to ADR-0034

All "Decisions waiting for the owner" rows above were accepted by ADR-0029. The
backup target (row Y) is resolved: the second machine, `{BACKUP_HOST}`, holds backups, the
cold tier and a git mirror (ADR-0034, no network-attached storage). The rows for
the Java vendor (Z), the signing method (AA) and the L16 sibling-link question are resolved by ADR-0035.

Under ADR-0031 no code starts until these are closed:

| Item | Where |
|---|---|
| Add requirement identifiers and traceability files for parts 1 to 23 | Part 23 |
| Specify and approve the readiness check, and the hook changes for it and for Aegis | Part 23, ADR-0031 |
| Close the findings of the traceability files (open questions inside approved parts, missing defaults, contradictions between parts) | docs/traceability/ |
| Approve the edit of the performance-review skill from 12 GB to 13 GB, and the Dagger rootless-sandbox acceptance test | Part 23, ADR-0033 |

## Alternatives considered

* **Asking questions as they arise.** It would spread decisions over many
  conversations. One list is easier to answer.

## Cross-cutting concerns

* **Testing.** A documentation check can verify that every "Open questions"
  section in the parts has a matching row here.
* **Rollout.** The table is updated when the owner answers. An answer becomes
  an ADR when it is a significant decision.

## Open questions

None of its own.
