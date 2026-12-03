# Open questions

Status: Approved by the owner on 2026-12-02 (amended parts reviewed and
approved 2026-12-02; the retry setting ownership row was added by ADR-0083
on 2026-12-03)
Part: 18 of the Meanders specification
Related: [handoff brief](../handoff-brief.md), [ADR index](../adr/README.md),
[specification index](README.md), [part 19](19-gap-traceability.md)

## Context

The brief ends with 14 open questions. The owner answered most of them in
ADRs. The parts of the specification raised more questions. This part lists
every item of every part with its recommendation and its status. The owner
approved the specification in one pass (ADR-0029), so the rows now serve as history, and the list of items to close before code is current.

## Goals and non-goals

### Goals

* One list of every owner decision and action, with a recommendation for
  each.
* A clear status for every row: accepted, resolved, owner action or to close before code.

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

### Owner decisions A to AI (accepted)

Each row was a proposal. The owner accepted every recommendation in ADR-0029, so
the recommendation is what the agents do. Rows Y, Z and AA changed later and say so. No row waits for the owner.

| # | Item | Part | Recommendation (accepted by ADR-0029) |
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
| Y | The backup target | 14, ADR-0013, ADR-0034 | Resolved by ADR-0034: the second machine `{BACKUP_HOST}`, no network-attached storage |
| Z | Java vendor build | 16, ADR-0035 | Resolved by ADR-0035: Amazon Corretto 25 |
| AA | Keyless or key signing | 16, ADR-0035 | Resolved by ADR-0035: the pipeline signs with a key in the encrypted settings |
| AB | Function length limit | 15 | 40 lines |
| AC | Coverage and mutation thresholds | 15 | 100 percent line, branch and mutation on core logic. Elsewhere 80 percent line, 70 percent branch and 70 percent mutation |
| AD | Wizard step order | 12 | As listed |
| AE | Deletion tombstone retention | 13 | As long as the oldest backup |
| AF | Trace sampling rate | 14 | 10 percent |
| AG | Release cadence | 16 | Tied to phases, with patch releases as needed |
| AH | Versioning and distribution of releases | 16, ADR-0027 | Conventional commits and GitHub release assets with pinned images |
| AI | Agent-proposed labeling safeguards | 8, ADR-0003 | Approve as written in part 8 |

### Method catalog items

| Item | Where | Recommendation | Status |
|---|---|---|---|
| Approve agent-proposed methods C1.10, C6.10, L14.10, L18.10, L19.10, L20.10 and M2.10 | Method catalog | Review each record, then approve or reject | Approved by ADR-0029 |
| Approve the starting weights | Method catalog | Approve as proposals. The autotuner moves them inside the bands | Approved by ADR-0029 |
| Sibling-link mesh question in L16 | L16 open question 4 | Decide with L10 | Resolved by ADR-0035 (the setting `cluster.sibling.required_links`) |

### Items from earlier ADRs

| Item | Where | Recommendation | Status |
|---|---|---|---|
| Which ideas from the retired design pack to keep, and its open questions | ADR-0024, part 22 | Approve the twelve ideas as written | Approved by ADR-0029 (part 22 answers accepted) |
| Docker Desktop licensing | ADR-0023 | Check the terms only if you choose a Windows host | Owner action, only if a Windows host is chosen |
| Java 25 install | ADR-0022, ADR-0035 | Install Amazon Corretto 25 now that the specification is approved | Owner action, pending. It is an action, not a decision |
| Specification approval | AGENTS.md rule 1 | Approve part by part or all at once | Done: ADR-0029 |

### Current items to close before code

| Item | Where | Recommendation | Status |
|---|---|---|---|
| Method record setting ownership (C6.9, C13.1, C13.4, C18.10, C19.2–C19.4, C19.6–C19.9, C20.5) | C6.9, C13.1, C13.4, C18.10, C19.2–C19.4, C19.6–C19.9, C20.5, part 9, part 2, part 5, part 8, part 27 | Keep the method records' names and limits for now; align the records with part 9, part 2, part 5, part 8 and part 27 before code that implements them | Owner decided 2026-12-03 (ADR-0083, ADR-0084); to close before code that implements C6.9, C13.1, C13.4, C18.10, C19.2–C19.4, C19.6–C19.9 or C20.5 |

### Status after ADR-0029 to ADR-0042

All rows A to AI above were accepted by ADR-0029. The backup target (row Y) is
resolved: the second machine, `{BACKUP_HOST}`, holds backups, the cold tier and a git
mirror (ADR-0034, no network-attached storage). The rows for the Java vendor
(Z), the signing method (AA) and the L16 sibling-link question are resolved by
ADR-0035. ADR-0036 amends ADR-0025 (13 GB, the math library split and Java 25
preview). ADR-0037 to ADR-0040 add the 28 review skills, `ganitevolve`, the
`Domain-Reviews:` hook check and the `GanitEvolve:` hook check. The
performance-review skill already says 13 GB, so that edit is done.

Under ADR-0031 the earlier items that blocked code are closed: the traceability files and the closing of their findings (ADR-0041), and the readiness check with its hook changes (ADR-0042). The readiness script is the first code to write, test first, and the rest of phase 1 follows once its hooks are installed. The method setting ownership item in Current items above is the one open exception; ADR-0084 narrows it to code that implements C6.9, C13.1, C13.4, C18.10, C19.2–C19.4, C19.6–C19.9 or C20.5.

One more item must close before the Dagger pipeline is built, not before code:
the acceptance test that Dagger runs inside a rootless sandbox (part 23,
ADR-0033).

## Alternatives considered

* **Asking questions as they arise.** It would spread decisions over many
  conversations. One list is easier to answer.

## Cross-cutting concerns

* **Testing.** A documentation check can verify that every "Open questions"
  section in the parts has a matching row here.
* **Rollout.** The table is updated when the owner answers. An answer becomes
  an ADR when it is a significant decision.

## Open questions

Open questions: none. Resolved by ADR-0029. This part holds no questions of its
own. It keeps rows A to AI and the other tables as history.
