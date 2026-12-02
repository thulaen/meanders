# Gap traceability

Status: Approved by the owner on 2026-12-02
Part: 19 of the Meanders specification
Related: [handoff brief](../handoff-brief.md), [specification index](README.md)

## Context

The brief lists 96 gaps that the specification must cover and says the owner
decided to cover all of them. This part maps each gap to the part that covers
it, so a reader can check that none is missing. Two gaps are withdrawn.

## Goals and non-goals

### Goals

* Every gap has at least one home part and a one-line statement of how it is
  covered.
* A check can read this table and fail if a gap has no row.

### Non-goals

* Restating the design. Each part holds the design.

## Design

Status values: **Covered** means a part specifies the gap. **Withdrawn** means
an accepted ADR removed it. **Open** means a decision waits for the owner.

The table has 96 rows: 94 Covered, 2 Withdrawn (gaps 20 and 54) and 0 Open.
No row carries a note, so a check can match each status exactly.

Four pairs of gaps look alike because the brief lists a need and then the tool
that meets it. They are not duplicates. The first gap of each pair states the
need and the second names the tool, and each row points to the other: 68 and 90
(policy engine and OPA), 69 and 89 (feature flags and OpenFeature), 53 and 91
(secrets and traffic protection, and encrypted settings), and 79 and 92 (signed
provenance and the release tool chain). A change to one row updates its partner
in the same commit.

| Gap | Topic | Part | How it is covered | Status |
|---|---|---|---|---|
| 1 | First release scope | 1 | Phase 1 is release 1 (ADR-0001) | Covered |
| 2 | Real success measure | 1 | Lift of treated against control pages | Covered |
| 3 | Labeled test set | 8 | Labels, schema, audit, interim gate (ADR-0003) | Covered |
| 4 | Shadow mode | 8 | Shadow runs, M4.6 | Covered |
| 5 | Publishing path | 9 | Manual paste, never publish (ADR-0006) | Covered |
| 6 | Licences and clean-room records | 1, 13, 17 | GPL-3.0-or-later (ADR-0019), catalog clean-room notes | Covered |
| 7 | Hard limits on every setting | 3, 11 | Settings declarations and M1.1 | Covered |
| 8 | Dry-run preview | 11 | `settings.preview` and dry-run flags | Covered |
| 9 | Versioned settings with rollback | 3, 11 | Setting versions, rollback tool | Covered |
| 10 | Audit log of every change | 11 | Append-only audit events | Covered |
| 11 | Permission tiers | 11 | Read, tune, dangerous, owner | Covered |
| 12 | Concurrent agent edits | 11 | Version checks, reservations | Covered |
| 13 | Meta-algorithm conflicts | 7, 11 | M5 order and cooldowns | Covered |
| 14 | Tuning on noisy data | 8, 11 | Sample sizes, equivalence tests, insufficient-data rule | Covered |
| 15 | Google OAuth on a home network | 5 | Loopback authorization code flow, refresh, revoked access | Covered |
| 16 | API quotas and rate limits | 5 | Rate limiters, quota settings | Covered |
| 17 | Search Console limits | 5 | Backfill, row caps, anonymized queries | Covered |
| 18 | XenForo edge cases | 5 | Import, edits, moves, deletions, permissions | Covered |
| 19 | Webhooks to the home network | 5 | Pull-based sync (ADR-0004) | Covered |
| 20 | DataForSEO ownership | none | Removed (ADR-0005) | Withdrawn |
| 21 | Ledger migration and plugin switch-over | 5, 9 | Export, import, parallel run, switch-over | Covered |
| 22 | Data retention and pruning | 5 | Retention table (ADR-0020) | Covered |
| 23 | Placement rules per data type | 4 | Placement table | Covered |
| 24 | Drive identity | 4 | Filesystem UUID checks | Covered |
| 25 | Drive failure or full disk | 4 | Levels, checkpoints, temp-and-rename | Covered |
| 26 | Resumable move wizard | 4 | Copy, verify, switch, verify | Covered |
| 27 | Encryption at rest | 4, 13 | Encrypted backups and settings, and drive encryption as accepted in row G of part 18 (ADR-0029) | Covered |
| 28 | Free-space alerts, backups off the data drive | 4 | Alerts, UUID refusal | Covered |
| 29 | Module boundaries enforced | 3 | Modulith verification, ArchUnit | Covered |
| 30 | Method plug-in format | 3, 7 | Interface, build-time discovery, flags | Covered |
| 31 | One schema per module | 3 | Module table, roles, migration order | Covered |
| 32 | Process isolation | 3 | Native code in containers | Covered |
| 33 | Compute-backend interface | 3 | `ComputeBackend`, capability checks | Covered |
| 34 | Temporal rules | 3 | Determinism, payloads, retention | Covered |
| 35 | Multi-machine rules | 3 | Identity, discovery, skew, clock | Covered |
| 36 | One settings source | 3 | Declarations generate everything | Covered |
| 37 | Service updates with rollback | 4, 14, 16 | Update procedure, drill | Covered |
| 38 | Signing of artifacts and the bridge | 16 | Key signing by the pipeline (ADR-0035) | Covered |
| 39 | Migrations with backup first | 4 | Update step 1 and 3 | Covered |
| 40 | Vector versioning and re-embedding | 4, 12 | Generations, pausable job | Covered |
| 41 | Evaluation runs on the Dell runner | 8, 16 | Tier 4 gates, GPU later | Covered |
| 42 | Telemetry stays home | 13, 14 | Local collector only | Covered |
| 43 | Design system | 12 | Tokens, palette, open font (ADR-0012) | Covered |
| 44 | Tooltips | 3, 12 | Generated from declarations | Covered |
| 45 | Progress bars with ETAs | 12 | Progress, estimates, cancel rules | Covered |
| 46 | Notifications | 12 | Browser and optional email | Covered |
| 47 | First-run wizard | 12 | Step list | Covered |
| 48 | Error center and diagnostics | 12 | Incidents, redacted bundle | Covered |
| 49 | Reduced motion | 12 | Setting and OS preference | Covered |
| 50 | Backup schedule with test restores | 14 | Weekly and monthly | Covered |
| 51 | Observability within the budget | 14 | Retention, sampling, targets | Covered |
| 52 | Realistic anonymized test data | 10, 14 | Anonymized copy, generators, staleness check | Covered |
| 53 | Secrets, tokens, encrypted traffic (the need) | 13 | Hashed keys, TLS and mutual TLS, and the secret store of gap 91 | Covered |
| 54 | DataForSEO spending caps | none | Removed (ADR-0005) | Withdrawn |
| 55 | One content policy | 9, 11 | Declarative policy in OPA | Covered |
| 56 | Coordination between build agents | 17 | Trunk rules, ownership, board | Covered |
| 57 | "Why this?" explanations | 8 | L20 | Covered |
| 58 | Reproducibility | 7, 8 | Versions, seeds, snapshots (M5.7) | Covered |
| 59 | Data lineage | 8, 12 | Lineage control on every number | Covered |
| 60 | Model registry | 8 | Registry rows | Covered |
| 61 | Feature store with parity | 3, 8 | One definition, parity test | Covered |
| 62 | Experiment tracking | 8 | Experiment rows | Covered |
| 63 | Drift detection | 8 | Input and output drift | Covered |
| 64 | Interleaving | 8 | M4.5 | Covered |
| 65 | Owner feedback as labels | 8, 10 | Highest-rank labels | Covered |
| 66 | Domain model and glossary | 2 | Entities, relations, glossary | Covered |
| 67 | Multi-site readiness | 2 | `site_id`, RLS, per-site indexes | Covered |
| 68 | Declarative policy engine (the need) | 11 | One content policy as data, with the engine of gap 90 | Covered |
| 69 | Feature flags (the need) | 3, 7 | Flag rules and method flags, with the API of gap 89 | Covered |
| 70 | Open import and export | 5 | Parquet, CSV, JSON | Covered |
| 71 | Privacy and deletions | 5, 13 | Mirror deletions, requests, tombstones | Covered |
| 72 | RPO and RTO | 14 | Objectives table | Covered |
| 73 | SLOs and error budgets | 14 | Objectives and budgets | Covered |
| 74 | Load and capacity tests | 14 | Gatling, honest drain estimate | Covered |
| 75 | Fault injection | 14 | Resilience4j and harnesses | Covered |
| 76 | Threat model per module | 13 | Shared table, per-module tables | Covered |
| 77 | SBOM per release | 13, 16 | CycloneDX | Covered |
| 78 | Locked dependencies | 13, 16 | Lock files, checks | Covered |
| 79 | Signed provenance (the need) | 16 | Provenance attestation with Sigstore, built by the pipeline of gap 92 | Covered |
| 80 | CodeQL and secret scanning | 13, 15 | Tiers 1 and 3 | Covered |
| 81 | Fuzz testing | 13, 15 | Jazzer targets | Covered |
| 82 | AOT cache and class-data sharing | 3, 4, 16 | In the image, benchmark | Covered |
| 83 | Virtual threads | 3 | For waits | Covered |
| 84 | API versioning, OpenAPI first | 3 | Contracts, compatibility checks | Covered |
| 85 | Kafka schemas in the repository | 3 | `contracts/events/` | Covered |
| 86 | Outbox through the registry | 3 | Modulith publication registry | Covered |
| 87 | Point-in-time recovery | 14 | pgBackRest | Covered |
| 88 | Slow-query detection | 14 | `pg_stat_statements`, `auto_explain` | Covered |
| 89 | OpenFeature (the tool for gap 69) | 3 | OpenFeature API with a provider that reads `settings` (ADR-0028) | Covered |
| 90 | Open Policy Agent (the tool for gap 68) | 11 | OPA in a small container, policies in Rego | Covered |
| 91 | Encrypted settings (the tool for gap 53) | 13 | SOPS with age | Covered |
| 92 | JReleaser, conventional commits, SLSA (the tool chain for gap 79) | 16 | Release pipeline | Covered |
| 93 | Frontend performance budgets | 12 | Core Web Vitals, size-limit | Covered |
| 94 | WCAG 2.2 AA audit and statement | 12 | Audit, statement | Covered |
| 95 | GOV.UK Service Standard checklist | 12 | Checklist per release | Covered |
| 96 | Record of processing and DPIA | 13 | Documents, staleness check | Covered |

### Scope added after the 96 gaps

The owner added Aegis, the readiness rule, the 100 percent pass bar, the Dagger
pipeline and the maintenance program after the brief. They are specified in
[part 23](23-aegis-and-quality-loop.md) and ADR-0030 to ADR-0040, with no gap
numbers. Part 4 (memory and the second machine), part 14 (host care and the
observability stack), part 15 (pass bar and gates), part 17 (process) and part
12 (maintenance page) carry the matching amendments.

### Spec-level traceability gate to code (ADR-0050)

* Extending ADR-0042 downward from gaps and `REQ-XX-NNN` rows to compiled code,
  every individual `@Test` / `@ParameterizedTest` method and every registered
  MCP tool declares `@SpecTrace` (Java 25) or per-test `@spec-trace` metadata
  (TypeScript/PHP) with no class-level inheritance fallback. Unit tests target
  exactly 1 requirement ID; multi-ID arrays are allowed only on explicitly
  tagged integration/E2E tests; internal utility tests use
  `@SpecTrace(internal = true, reason = "...")`.
* A Tier 2 build gate (ArchUnit + AST linter) enforces 100 percent coverage
  (ADR-0032), performs a bidirectional check against `docs/spec/`,
  `docs/traceability/`, and `docs/adr/` (blocking stale IDs and flagging active
  requirements with zero passing tests), and pairs with mutation testing
  (ADR-0049) to prevent hollow tests.

## Alternatives considered

* **Leaving the mapping to each part.** A reader could not tell what is missing.
* **A generated table.** Possible later, from tags in each part. A hand-written
  table is enough while the specification is young.

## Cross-cutting concerns

* **Testing.** A Tier 1 documentation check can parse this table and fail if a
  gap number from 1 to 96 is missing or if a part number it names does not
  exist.
* **Rollout.** The table is updated in the same commit as any part that changes
  coverage.

## Open questions

Open questions: none. Resolved by ADR-0029. This part holds no questions of its
own. The rows no longer depend on an open item: drive encryption for gap 27 is
row G of [part 18](18-open-questions.md), accepted by ADR-0029.
