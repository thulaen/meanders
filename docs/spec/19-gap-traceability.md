# Gap traceability

Status: Approved by the owner on 2026-12-04 (ADR-0050, ADR-0096, ADR-0097)
Part: 19 of the Meanders specification
Related: [handoff brief](../handoff-brief.md), [specification index](README.md),
[ADR-0096](../adr/0096-136-hardening-and-real-world-gaps-in-release-1.md),
[ADR-0097](../adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md)

## Context

The brief lists 96 initial gaps, ADR-0096 added 136 real-world hardening gaps
(`Gaps 97–232`, audit items `#1`–`#136`), and ADR-0097 added 29 pre-coding
blockers and real-world operational gaps (`Gaps 233–261`) approved by the owner
for Release 1. This part maps every gap to the parts that cover it, so a
reader or automated check can verify none is missing. Two initial gaps (20 and
54) are withdrawn.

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

The table has 275 rows: 273 Covered, 2 Withdrawn (gaps 20 and 54) and 0 Open
(96 initial gaps, 136 Release 1 hardening gaps `97–232` from ADR-0096, and 29
pre-coding blockers and real-world gaps `233–261` from ADR-0097, plus 4
enterprise linking SLO gaps `262–265`, plus 7 enterprise judgement gaps
`266–272`, plus 3 defect-reduction and airtight-review gaps `273–275`).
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
| 1 | First release scope | 1 | Release 1 consolidates Phases 1–3 across B0–B5 (700 methods, 275 gaps; ADR-0091, ADR-0096, ADR-0097) | Covered |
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
| 97 | Clean link-click tracking (`data-*` instead of `?meanders=` query params; #1) | 10 | Clean `<a href>` URLs + render-time `data-meanders-*` listener | Covered |
| 98 | Shared Java/PHP UTF-8 byte offsets after `\n` normalization (#2) | 10 | UTF-8 byte offsets verified by anchor match + golden vectors | Covered |
| 99 | Preserve multi-page thread segments (`/page-2+`) on `CanonicalUrl` (#3) | 9 | Drops `page-1`/nav, preserves `page-2+`, maps `post-n` | Covered |
| 100 | Moderator thread merge detection without false deletion purge (#4) | 5 | 301 transfer to destination thread preserving history/links | Covered |
| 101 | Thread splits and moved-post self-link detection (#5) | 5, 10 | Parent URL update and immediate self-link flagging | Covered |
| 102 | Surgical `[URL]` unwrap when post edited after placement (#6) | 10 | Strips `[URL]` wrapper while preserving later author edits | Covered |
| 103 | Bulk unwrap-all placed links retirement tool (#7) | 10 | Clean batch removal of all Meanders `[URL]` tags | Covered |
| 104 | Block hidden BBCode traps (`[PLAIN]`, `[SPOILER]`, `[USER]`, `[ATTACH]`, `[TABLE]`, `[HIDE]`; #8) | 10 | Extended BBCode placement safety exclusions | Covered |
| 105 | Forgiving BBCode parser for broken/unclosed member tags (#9) | 5, 10 | Mirrors XenForo tag closing and blocks spans near unclosed tags | Covered |
| 106 | XenForo 2.3 thread types (Question/Solved, Article, Poll, Suggestion; #10) | 2 | Models `thread_type` and `solution_post_id` Q&A pairing | Covered |
| 107 | XenForo Resource Manager companion discussion thread pairing (#11) | 2 | `companion_thread_id` prevents false C6 cannibalization | Covered |
| 108 | Guest-only `XF-Api-User: 0` + guest-equivalent key & visible-state checks (#12, Gap 247) | 5 | Enforces zero-privilege guest-equivalent key or canary-verified Super User key with `XF-Api-User: 0`, `message_state = visible`, `discussion_state = visible`, and non-storage of restricted posts | Covered |
| 109 | Locked/archived thread link edits with `silent = true` (#13) | 10 | Explicit owner policy and silent edit flag | Covered |
| 110 | Attached PDFs, diagrams, image alt text, and unfurl cards (#14) | 5, 6 | Attachment and caption signals ingested into quality scoring | Covered |
| 111 | Later-reply correction and debunking detection (#15) | 6 | Cross-reply claim contradiction check powered by CoreNLP | Covered |
| 112 | Strip template/sidebar/Similar-threads links from crawl (#16) | 5 | Separates `<article class="message-body">` from boilerplate links | Covered |
| 113 | Author-trust and sleeper-spam weighting (#17) | 6 | Account age, post count, and moderation history signals | Covered |
| 114 | Privacy blocklist + multi-thread filter before Wikidata lookups (#18) | 5 | ADR-0019 blocklist + `wikidata.min_distinct_threads` filter | Covered |
| 115 | Community acronym, slang, and model-number alias glossary (#19) | 6 | Owner-editable glossary bootstrapped from appositives | Covered |
| 116 | Per-paragraph language ID for mixed-language quoted snippets (#20) | 6 | Paragraph-level language identification | Covered |
| 117 | Subforum allow/deny lists and thread-prefix link eligibility (#21) | 2 | Node eligibility and prefix weights (`[Guide]`, `[Solved]`) | Covered |
| 118 | Evergreen vs fast-expiring topic decay curves (#22) | 21 | Per-cluster decay curves and year-mention freshness triggers | Covered |
| 119 | Mega-thread splitter radar for trapped subtopics (#23) | 7 | C19/C20 recurring subtopic cluster detection inside mega-threads | Covered |
| 120 | Sync XenForo post reactions/upvotes as quality signals (#24) | 5 | Per-post reaction counts ingested in sync | Covered |
| 121 | 100% backfill-completeness gate before `ledger.check_duplicate` (#25) | 5, 9, 11 | Refuses or warns loudly until initial sync completes | Covered |
| 122 | GSC URL Inspection API for exact `NOT_INDEXED` diagnosis (#26) | 5, 9 | Free 2,000 URLs/day inspection distinguishing Discovered vs Crawled | Covered |
| 123 | Check `<meta name="robots" content="noindex">`, `X-Robots-Tag`, `robots.txt` (#27) | 5 | Blocks internal links targeting non-indexable 200 OK pages | Covered |
| 124 | Verify `{FORUM_ROOT}/sitemap.xml` inclusion and `lastmod` (#28) | 5, 9 | Scheduled XML sitemap verification | Covered |
| 125 | In-place target URL slug update on 301 title changes (#29) | 10 | Owner-approved direct URL swap keeping anchor intact | Covered |
| 126 | AI Overview / zero-click CTR drop detector (#30) | 8, 21 | Flags stable `#1–#3` `>= 40%` CTR drops to prevent false rollbacks | Covered |
| 127 | Distinguish healthy multi-thread SERP packs from cannibalization (#31) | 7 | C6 separates simultaneous co-ranking from URL flip-flopping | Covered |
| 128 | Seasonal/holiday baselines + Bing control during Core Updates (#32) | 5, 21 | Year-over-year cluster baselines and Bing control comparison | Covered |
| 129 | Validate Schema.org JSON-LD markup during crawl (#33) | 5, 21 | Parses and validates `DiscussionForumPosting`, `QAPage`, `Article` | Covered |
| 130 | Separate GSC `(page, query)` vs `(page)` denominator schemas (#34) | 5 | Non-mixable partitioned tables preventing double-counts | Covered |
| 131 | Per-cluster `GA4 / GSC` capture ratio for ad-blocker/cookie drop-off (#35) | 5, 8 | Calibrates engagement lift for privacy-heavy clusters | Covered |
| 132 | Suppress GA4 placed-link click events for logged-in staff/admins (#36) | 10 | Listener excludes staff/moderator/admin spot-checks | Covered |
| 133 | Optional IP-stripped web-server access-log importer for crawler budget (#37) | 5, 21 | Verifies Googlebot/Bingbot IP/rDNS ranges without visitor IPs | Covered |
| 134 | Verify live HTML `<link rel="canonical">` against `CanonicalUrl` (#38) | 5 | Flags canonical mismatches during crawl | Covered |
| 135 | Template-grouped CrUX fallback on `NoFieldData` (#39) | 5, 21 | Origin/template CrUX percentiles + thread payload weight | Covered |
| 136 | Reconcile `llm-embed` 1k RAM cap vs 8k late chunking (#40) | 2, 6, 34 | Two-speed chunking: `1024` daytime / `8,192` `Heavy-Native-AI` (ADR-0092) | Covered |
| 137 | Exact Qwen BPE / ONNX WordPiece tokenizer parity in Java (#41) | 2, 6, 33 | Matching subword vocabularies preventing silent truncation | Covered |
| 138 | OpenSearch `mode: on_disk` binary-quantized vectors for blue/green swaps (#42) | 34 | Keeps off-heap HNSW inside the part 34 limit during double-index swaps | Covered |
| 139 | Host RAM headroom guard when local coding agents run on 16 GB Dell (#43) | 27, 34 | `resources.agent_active_pause_extra_jobs` pauses optional day jobs | Covered |
| 140 | Bind rootless CI Docker daemon into budgeted extra-job cgroup slice (#44) | 33, 34 | Prevents CI containers allocating outside `resources.cap_gb` | Covered |
| 141 | Cross-CPU SIMD floating-point tolerance epsilon (`<= 1e-4`; #45) | 31, 32 | Cosine delta epsilon and top-K rank-order stability across CPUs | Covered |
| 142 | Conformal Prediction set-width inflation monitor (#46) | 8 | Alerts when interval width exceeds usefulness threshold | Covered |
| 143 | Per-topic-cluster non-regression guard (#47) | 8 | Blocks promotions that harm smaller subforums | Covered |
| 144 | Site-wide exact-anchor repetition cap & phrase-boundary check (#48) | 7 | Caps exact anchor reuse per target in L8/L9 | Covered |
| 145 | Small-loop / clique detector (`A -> B -> C -> A`) in links (#49) | 7 | Penalizes tight 2- and 3-page cycles in L3/L16 | Covered |
| 146 | Automated SQL/ArchUnit quarantine gate for `SYNTHETIC_COLD_START` (#50) | 21 | Guarantees synthetic rows never enter holdouts, lift, or explanations | Covered |
| 147 | Bounded local `pg_wal` spool + archive circuit breaker (#51) | 4, 27, 31 | `postgres.wal.max_local_gb` + P1 alert prevents SSD exhaustion | Covered |
| 148 | Monthly `PARTITION BY RANGE` on infinite-retention metric & audit tables (#52) | 32 | Keeps B-tree indexes compact inside `shared_buffers` | Covered |
| 149 | Protect PostgreSQL connection cap from Virtual Threads & Flyway (#53; amended by Gap 250) | 34 | ArchUnit bans `@Transactional` across RPC + HikariCP bulkheads (30-connection budget in Gap 250) | Covered |
| 150 | Fast autovacuum + `fillfactor = 80` on hot lease/outbox tables (#54) | 26 | Prevents dead-tuple bloat on 20-second heartbeats | Covered |
| 151 | Explicit PostgreSQL `statement_timeout`, `lock_timeout`, `idle_in_transaction`, XID alert (#55) | 14, 27, 30 | Registered timeouts in Part 14/27 and XID alert in Part 30 | Covered |
| 152 | PostgreSQL `data_checksums = on` at `initdb` + pgBackRest verify (#56) | 4 | Detects SSD bit-rot during weekly backups | Covered |
| 153 | Apache AGE connection-pool `ROLE`/`search_path` reset & Cypher hop cap (#57) | 26, 34 | Clean pool reset on return + Cypher depth `<= 3` | Covered |
| 154 | OpenSearch single-node `number_of_replicas: 0` for clean `green` health (#58) | 4, 30 | Eliminates permanent masked `yellow` status | Covered |
| 155 | Align OpenSearch disk watermarks with `storage.free_hard_pct` (#59) | 4, 27, 31 | `opensearch.watermark.*` aligned + Runbook 6 read-only auto-clear | Covered |
| 156 | Kafka 4.x KRaft byte/time retention & power-loss fsync (#60) | 4, 27 | `kafka.log.retention_hours`/`bytes_gb` + KRaft fsync guarantees | Covered |
| 157 | Mandatory Temporal `ContinueAsNew` batch boundaries (#61) | 26, 27 | `temporal.continue_as_new_batch` keeps history below 50k events | Covered |
| 158 | Encrypted and redacted Temporal `PayloadCodec` (#62) | 26 | Protects post snippets/deletions in Temporal Postgres tables | Covered |
| 159 | Temporal SQL schema upgrade procedure in Runbook 3 (#63) | 31 | Backup-first `temporal-sql-tool` migration step | Covered |
| 160 | Automatic post-restore PostgreSQL -> OpenSearch 24-hour delta catch-up (#64) | 14, 31 | Re-indexes delta and prunes orphaned vectors before readiness | Covered |
| 161 | Block unmounted `{DATA_ROOT}` from filling OS boot SSD (#65) | 4, 33 | `RequiresMountsFor={DATA_ROOT}` + `chattr +i` empty mountpoint | Covered |
| 162 | Automated UPS low-battery shutdown (`nut`/`apcupsd`) (#66) | 14, 33 | Wired to Runbook 2 clean shutdown before battery loss | Covered |
| 163 | Disable Ubuntu host swap (`/swap.img` `swapoff`, verified in B0.5; #67) | 4, 33, 34 | Prevents boot-SSD swapping under host pressure | Covered |
| 164 | SSD write-wear budget (`fstrim.timer`, `noatime`, TBW tracking; #68) | 4, 14 | `noatime`, `fstrim.timer`, and TBW tracking alongside SMART monitoring | Covered |
| 165 | Rotate Docker container stdout log files in `daemon.json` (#69) | 4, 27, 33 | `docker.log.max_size_mb` and `docker.log.max_files` caps | Covered |
| 166 | Verify Linux kernel limits (`vm.max_map_count`, `nofile`, `pids_limit`, cgroup v2) in B0.5 (#70) | 33, 34 | Host preflight gate before Stage B1 | Covered |
| 167 | Require `time-sync.target` (`chrony`) before Docker start (#71) | 4, 33 | Protects OAuth, TLS, and Ed25519 windows after power loss | Covered |
| 168 | DST spring-forward/fall-back rules for quiet hours (#72) | 4 | Fixed UTC elapsed duration prevents truncation/double runs | Covered |
| 169 | Monitor Dell CPU temperature & thermal throttling (#73) | 14, 27, 30 | Linux `hwmon` alerts above `host.cpu.temp_warn_c` | Covered |
| 170 | Disable surprise `02:00` `unattended-upgrades` automatic reboots (#74) | 4, 33 | Gates OS reboots through maintenance notices | Covered |
| 171 | Alert on filesystem inode exhaustion (`df -i`) (#75) | 4, 27, 30 | `storage.inode_warn_pct` + `InodeExhaustionWarning` alert | Covered |
| 172 | Non-ECC desktop RAM diagnostic step in crash Runbook 7 (#76) | 31 | Hardware memory check after repeated unexplained native `SIGSEGV`s | Covered |
| 173 | Post-restore split-brain reconciliation between Dell and live `{FORUM_ROOT}` (#77) | 10, 14, 31 | Automatic `bridge <-> add-on` `/reconcile` placed-link handshake | Covered |
| 174 | Append-only Dell SSH key restriction on `{BACKUP_HOST}` (#78) | 4 | Restricts Dell to `pgbackrest` push; `{BACKUP_HOST}` prunes locally | Covered |
| 175 | Periodic `age`-encrypted off-site / offline third backup copy (3-2-1; #79) | 4 | Protects 16+ month history from single-site disasters | Covered |
| 176 | Offline break-glass decryption kit verified in quarterly drills (#80) | 13, 31 | Escrowed `age` key, cipher key, and printed Runbook 4 | Covered |
| 177 | Offline cache of pinned base images & Sigstore roots on `{BACKUP_HOST}` (#81) | 14, 31 | Guarantees zero-internet restore and PC move | Covered |
| 178 | Mandatory privacy-tombstone replay across PG/OpenSearch/Parquet after restore (#82) | 14, 31 | Prevents restoring deleted user posts on Runbook 4 | Covered |
| 179 | Staggered jittered connector reconnect after home ISP outage (#83) | 5, 28 | Prevents thundering-herd burst on reconnect | Covered |
| 180 | Startup SHA-256 verification on local GGUF and ONNX weight files (#84) | 32 | Blocks readiness on silent weight bit-rot | Covered |
| 181 | One-command local emergency CLI kill switch (`meanders-ctl freeze-forum`; #85) | 31 | Halts all outbound forum traffic even if dashboard is down | Covered |
| 182 | Indirect prompt-injection clean-session taint barrier (#86) | 11, 13, 28 | `untrusted_text_read` blocks direct mutations from tainted sessions (ADR-0094) | Covered |
| 183 | Isolated Linux-user receipt-registrar socket daemon in B0.5 (#87) | 23, 33 | Closes local agent review-receipt forgery loophole | Covered |
| 184 | Envelope KEK/DEK rotation for DB OAuth tokens & backup keys (#88) | 13, 31, 33 | Re-wraps DEKs in Runbook 10 without forcing OAuth re-login | Covered |
| 185 | Automated short-lived local TLS renewal + `NODE_EXTRA_CA_CERTS` (#89) | 4 | Prevents sudden local TLS and Windows `mcp-remote` lockouts | Covered |
| 186 | Sanctioned Cloudflare/WAF allowlisting & `BlockedByWaf` alerting (#90) | 5, 28 | mTLS/verified header WAF rule; never bypasses anti-bot challenges | Covered |
| 187 | Canonical raw `php://input` Ed25519 framing + `ext-sodium` preflight (#91) | 10, 28 | Signs exact raw bytes and verifies `ext-sodium` on install | Covered |
| 188 | Hardened Linux container profiles (`cap_drop: ALL`, `read_only`, seccomp; #92) | 4 | Minimal privileges across all Compose services | Covered |
| 189 | Zero-internet `internal: true` Docker network for backend/AI/DB (#93) | 4 | Enforces Gap 42 no-egress rule at Linux firewall level | Covered |
| 190 | Strict Dashboard CSP + optional Passkey/WebAuthn login (#94) | 12, 13 | Blocks stored XSS from forum text and adds Passkey MFA | Covered |
| 191 | SSRF & private-LAN IP blocking across every `crawl` redirect hop (#95) | 5, 13 | Pins DNS per hop and blocks RFC-1918/loopback/link-local | Covered |
| 192 | 7-day package cool-off (`supply_chain.min_package_age_days`) + pnpm `onlyBuiltDependencies` allowlist (#96; amended by Gap 237) | 13, 27 | Blocks zero-day supply chain package compromises while allowing pinned native builds | Covered |
| 193 | Encoding-aware repo privacy scanner (Base64, `%XX`, Punycode, SVG; #97) | 13, 20 | Decodes obfuscated ADR-0019 identifiers in Tier 1 hook | Covered |
| 194 | Scrub OAuth loopback `code=`/`state=` from access logs & OTel URL spans (#98) | 13, 30 | Strips sensitive OAuth callback params before emission | Covered |
| 195 | One-click Vacation / Pause Mode (#99) | 8, 9, 12 | Keeps sync alive while freezing expiry clocks & auto-promotions | Covered |
| 196 | Durable Async Approval Inbox replacing 15-min timeout (#100) | 11, 12, 27 | `mcp.approval.inbox_expiry_hours` (part 11) with hash + staleness check (ADR-0094) | Covered |
| 197 | Synchronized keyboard-accessible data tables beside `<canvas>`/WebGL (#101) | 12 | Makes ECharts and Sigma.js views 100% WCAG 2.2 AA navigable | Covered |
| 198 | Deterministic plain-English translator for Z3 unsat-core & stats (#102) | 11, 12 | Concrete numeric plain-English messages for every denial | Covered |
| 199 | Fast ACP keyboard triage (`J`/`K`/`A`/`1`–`8`) + side-by-side summary (#103) | 10 | 5x faster individual human link review | Covered |
| 200 | Privacy-safe admin local deep links from ACP to Dashboard lineage (#104) | 10, 12 | Configurable local dashboard URL visible only to admins | Covered |
| 201 | Console-only one-time first-boot owner enrollment token (#105) | 12, 13 | Prevents LAN hijacking and mid-setup TOTP lockouts | Covered |
| 202 | "Since your last visit" plain-English Overview summary card (#106) | 12 | Single-card briefing of highlights since last login | Covered |
| 203 | Interactive visual "What-If Preview" table in Settings UI (#107) | 12 | Visual dry-run impact diff before saving settings | Covered |
| 204 | One-click "Copy Writer Brief" Markdown export (#108) | 12 | Bundles intent, entities, sibling links, and C6 cautions for Claude | Covered |
| 205 | Read-only "Pre-Publish Draft Check" paste box (#109) | 12 | Scores `C1`–`C20`, `C6` overlap, and candidate links before paste | Covered |
| 206 | Non-color icon shapes, text labels, and stroke patterns (#110) | 10, 12 | WCAG 1.4.1 compliance on all status badges and charts | Covered |
| 207 | Wire & budget `StrykerJS`, `Infection`, and `mutate-hooks.sh` for R13 (#111; amended by ADR-0098) | 15, 23, 29, 33 | Complete 4-language mutation proof meeting `gates.mutation.min_score` (ADR-0095, ADR-0098) | Covered |
| 208 | PHP live-host `config.platform.php` version parity alongside PHP 8.5+ (#112) | 10, 15, 33 | Prevents PHP 8.5-only calls breaking live `{FORUM_ROOT}` | Covered |
| 209 | Shared Java/PHP golden vectors (`contracts/xenforo/vectors.json`; #113) | 10, 15, 33 | Proves exact UTF-8 offset, BBCode, SHA-256, and Ed25519 parity | Covered |
| 210 | Automated N-1 Flyway rollback compatibility CI check (#114) | 15, 32 | Runs previous release contract suite against expand migrations | Covered |
| 211 | Property-based math invariant tests (`jqwik` + `fast-check`; #115) | 15, 33 | Verifies bounds, zero `NaN`s, weight sums, URL idempotence | Covered |
| 212 | Automated SQL `EXPLAIN` full-table-scan detector at 60k-thread scale (#116) | 15 | Fails unexpected large `Seq Scan` or disk sorts in weekend suites | Covered |
| 213 | Playwright 200%–400% zoom and mobile-viewport reflow checks (#117) | 12, 15, 33 | WCAG 1.4.10 zero overflow or clipped buttons | Covered |
| 214 | Network grey-failure tests (hung/slow-drip sockets; #118) | 15 | Verifies clean timeout and `StructuredTaskScope` cancellation | Covered |
| 215 | Build-time `-XX:AOTMode=on` verification for Java 25 AOT cache (#119) | 15 | Fails loudly if AOT cache silently fails to load | Covered |
| 216 | Automated JFR gate banning `jdk.VirtualThreadPinned` `> 20 ms` (#120) | 15 | Protects virtual-thread carrier throughput | Covered |
| 217 | ArchUnit rule banning unbounded `fetch()`/`SELECT` without `LIMIT` (#121) | 15, 34 | Prevents loading 60k posts into `worker`'s day heap | Covered |
| 218 | Automated license gate on Hugging Face model cards & container OS pkgs (#122) | 13, 15, 33 | Verifies GPL-3.0-or-later compatibility by license manifest hash | Covered |
| 219 | Executable Runbooks 1–12 verification gate in Tier 4 (#123) | 15, 31, 33 | Extracts and runs runbook commands on scratch Compose stack | Covered |
| 220 | External private Dead-Man's Switch heartbeat on `{BACKUP_HOST}` & ACP (#124) | 14, 30 | Alerts if Dell goes completely silent for > 24 hours | Covered |
| 221 | Dependency-aware alert storm suppression (#125) | 28, 30 | Inhibits downstream symptom alerts when root store is down | Covered |
| 222 | Silent Zero-Row Success anomaly alert on external connectors (#126) | 28, 30 | Fires when active connector returns `< 10%` of 7-day median rows | Covered |
| 223 | Fast XenForo minor-patch smoke harness + add-on Safe Read-Only Mode (#127) | 10, 32 | Gracefully pauses post edits on uncertified minor patches | Covered |
| 224 | Decouple urgent PostgreSQL 19 CVE updates from Apache AGE lag (#128) | 4 | Custom AGE rebuild + relational/JGraphT cutover trigger | Covered |
| 225 | Daily isolated end-to-end Synthetic Canary self-test (#129) | 30 | Verifies ingest -> embed -> retrieve -> score daily | Covered |
| 226 | Per-directory SSD growth forecaster ("months until 80%"; #130) | 12, 30 | 30-day growth slopes per `{DATA_ROOT}` subdirectory | Covered |
| 227 | Bounded 30-day "Why Wasn't Page X Suggested?" veto/drop log (#131) | 8, 12 | Explains runner-up link vetoes (`L11`, `L15`, etc.) in 2 seconds | Covered |
| 228 | Placed-link context-rot & author-deletion (`REMOVED_BY_AUTHOR`) detector (#132) | 5 | Rechecks `APPLIED` links on every incremental post revision | Covered |
| 229 | Bulk URL-structure migration playbook (`{FORUM_ROOT}` URL changes; #133) | 9, 31 | Atomic old -> new URL remap avoiding 60k-page churn | Covered |
| 230 | Version-pinning & staleness review on Aegis lessons (#134) | 23 | Tags lessons with spec part/library version for upgrade review | Covered |
| 231 | One-click anonymized Minimal Numerical Repro Bundle export (#135) | 8, 12 | Privacy-scrubbed `(source, target)` feature fixture for fast tests | Covered |
| 232 | Annual Clean-OS Cold Bootstrap rehearsal (#136) | 31, 33 | Proves Stage B0.5 + Runbook 11 rebuild from blank Ubuntu | Covered |
| 233 | Clean-room Tier 3 CI `R13` mode (`MEANDERS_CI=1` / `--ci`; ADR-0097) | 15, 23, 24 | Validates trailers/bans without local `/srv/data` dir; CI recomputes gates | Covered |
| 234 | Hook coverage for `compose/`, `contracts/`, `*libs.versions.toml`, `pipeline/*.ts`, container `tmpfs`, & `docs/methods/` R14 | 23, 27 | `GATE_VERSION` `0.8.0` updates `common.sh`, `review-receipt.sh`, `rules-r14.sh`, `check-staged.sh` | Covered |
| 235 | Tier 3 changed-module mutation, weekday `heavy` test-stage, & split Stage `S3a`/`S3b` | 15, 23, 29, 34 | Keeps Tier 3 `< 45m`, unlocks `2.40 GB` weekday tests, splits Kafka/Temporal S3 | Covered |
| 236 | Linux cgroup v2 top-level CI slice budget coordination (`meanders.slice` + `user-<ci-uid>.slice`) | 4, 34 | Dynamically shrinks `meanders.slice` when CI runs so both slices stay `<= resources.cap_gb` | Covered |
| 237 | Build-time `aot-training` role caches, pnpm `onlyBuiltDependencies`, pinned Part 33 AI/ML stack, `ADR-0036` alignment, & `L13` CPU deferral | 8, 13, 15, 22, 33 | Eliminates AOT/pnpm build breaks, pins missing libs/weights, retires `StatsKit` | Covered |
| 238 | Part 25 acyclic dependency fixes (`operations`, `meta->modelhub`, `observability` push SPI, pure `kernel` snapshots) | 7, 25 | Keeps 25-module DAG strictly acyclic while unblocking self-healing and method compilation | Covered |
| 239 | Role-isolated `outbox.event_publication_app` & `outbox.event_publication_worker` + `SKIP LOCKED` | 25, 26 | Prevents cross-JVM listener failures, heap spills, and 60-second double-execution | Covered |
| 240 | `postgres` local `{DATA_ROOT}/wal-spool` -> `backup` SSH shipper, forced full backup, `0750` perms, & `expire-auto=n` | 4, 31 | Keeps `postgres` on `internal: true`, fixes `EACCES`/`chattr +a`, budgets 3x OS snapshots | Covered |
| 241 | Isolated Stanford CoreNLP subprocess in `Heavy-JVM` (`2,716 MB <= 3,788 MB`), statistical coref, & `C3.3` alignment | 6, 34 | Prevents Lucene/Protobuf classpath clash, leaks 0 RAM on exit, SHA-256 verifies models | Covered |
| 242 | `C20.6` streaming `--pooling none` late chunking & `C20.7` oversized `[CODE]`/`[QUOTE]` sub-chunking | 6, 34 | Avoids `205 MB` heap OOM and resolves `1,024`-token cap vs intact code-block clash | Covered |
| 243 | Zero-BM25 cleanup in `L1`, `L7.3`, and `C14.4` (`ADR-0052`) | 6, 7 | Replaces stale BM25/BM25F methods with ONNX Learned Sparse + exact/phrase filters | Covered |
| 244 | Two-level weight hierarchy, typed `M6`–`M20` Java SPI roles, & `M5.1` intra-cycle DAG | 7, 8 | Defines inter-family aggregation + `L13` integration and 5 typed `M` SPI roles | Covered |
| 245 | Machine-readable `contracts/methods/settings.yaml` codegen & stale/duplicate method fixes | 7, 10, 12 | Eliminates prose parsing failures, fills `C6` defaults, fixes `M2.10`/`C9`/`L8`/`C18.1`/`L10.10`/`L17.5` | Covered |
| 246 | Multi-page & multi-content `Page` unique key `(site_id, content_type, xenforo_id, page_number)` | 2, 5, 9 | Supports `/page-k/` + XRM coexistence and recomputes `post_id -> page_number` on shifts | Covered |
| 247 | Signed paginated XenForo delta & `xf_bb_code` endpoints, guest-key safety, paginated `/reconcile`, & `XF\Job` bulk ops | 5, 10 | Captures post edits safely, avoids PHP timeouts/`1 MiB` caps on bulk unwrap & 301 updates | Covered |
| 248 | Approval Inbox `STALE`/`SUPERSEDED`/`FAILED` + `approvals.get`, WCAG 2.1.4 toggle, & server-bound persistent MCP taint | 10, 11, 26 | Closes approval dead-ends, WCAG shortcut bug, `session_label` taint bypass, and non-body vectors | Covered |
| 249 | LGTM `13.00 GB` custom `ocb` `otel-collector`, OTLP async logs, Loki `structured_metadata`, & volume shedding | 4, 30, 34 | Prevents collector/Loki/Prometheus OOM and implements real disk shedding for Loki/Tempo | Covered |
| 250 | PostgreSQL 30-connection proof (`1,494 MB`), Flyway timeout exemption, Temporal autovacuum, `ALLOW_DUPLICATE_FAILED_ONLY`, & `PayloadCodec` rotation | 4, 14, 22, 26, 31, 32, 34 | Prevents Temporal pool starvation, migration aborts, retry blocks, and rollback crashes | Covered |
| 251 | OpenSearch 3.x Faiss `256mb` breaker, `bootstrap.memory_lock: false`, `dynamic: strict`, & `max_clause_count` | 4, 27, 34 | Prevents Faiss native OOM and `ADR-0052` `TooManyClauses` failures | Covered |
| 252 | Heavy-window safe `day` boot, direct `SWITCHING_HEAVY` transition, & Z3 `256 MB` headroom | 26, 31, 34 | Prevents quiet-hour reboot OOM (`13.65 GB`), avoids unnecessary restarts, bounds Z3 + `llama.cpp` | Covered |
| 253 | Host-level allowlist egress proxy (RFC-1918 block), `meanders-ctl` SOPS/CA automation, Gap 183 boundary, & full-request Ed25519 tuple signing | 4, 10, 23, 31 | Enables `aegis` GitHub sync, blocks LAN egress, fixes runbook SOPS startup, closes GET replay | Covered |
| 254 | Bounded `chrony-wait` (`60s`), weekly BuildKit/Dagger/volume GC, & host-only `1–2 GB` `zram` | 4, 31, 34 | Prevents offline boot hangs, silent 40–100 GB BuildKit SSD fill, and coding-agent OOM | Covered |
| 255 | XenForo `[HEADING]`/custom BBCode guards, `Post\Editor` automated flags, cache/index invalidation, Cloudflare/CSP listener, & 2.4 `XFCP_Html` bypass | 10 | Prevents broken placements, stale guest caches, dropped click beacons, and 2.4 fatal hooks | Covered |
| 256 | GA4 `(other)` first-party aggregate fallback, `google / organic` capture ratio, `isTrusted` guard, & GSC split/sub-partitioned `dataState` pulls | 5, 10 | Eliminates `(other)` data loss, Consent Mode bias, prerender click inflation, and 50k GSC cutoffs | Covered |
| 257 | Frontend pre-rollback Impact Preview modal, `If-Match`/`ETag` + `BroadcastChannel` conflict UX, & `aria-live` focus recovery | 12 | Prevents blind rollbacks, silent multi-tab/agent overwrites, and focus loss during triage | Covered |
| 258 | Dual-agent (`Claude + Gemini`) advisory locks, per-client keys, `mcp.response.max_bytes` + `exports.read_chunk`, & `audit_log` session columns | 11, 27, 30 | Prevents live dual-agent races, context blowups, unreachable remote exports, and missing attribution | Covered |
| 259 | CoreNLP pre-stripping, `max_sentence_tokens`/`max_mentions_per_post`, per-post timeout dead-letter, & `C16.1` English gating | 6, 27 | Prevents CoreNLP hangs/OOM on pasted stack traces and non-English graph corruption | Covered |
| 260 | `Heavy-JVM` `L24.4` matrix cap (`<= 500` nodes), Day 1–60 `NaN`/0-div cold-start guards, & committed clean-room synthetic bootstrap corpus | 7, 14, 29, 33 | Prevents `O(V^3)` compute bombs, early data `NaN` crashes, and unblocks Stages B1–B4 + Tier 3 CI | Covered |
| 261 | `M19.6` correlation-cluster share caps enforced in `M1.1` across 300 linking methods | 7, 8 | Prevents 5–8 collinear families from summing together to drown out orthogonal signals | Covered |
| 262 | Link equity budget per strong source per week | 7, 9 | L11 veto via ledger rolling-week counter, reason VETOED_L11_EQUITY_BUDGET | Covered |
| 263 | Orphan rescue SLA (new page >=3 inlinks in 7 days) | 7, 9 | L5 need boost + daily rescue queue + SLA clock in ledger | Covered |
| 264 | Freshness SLA recrawl+rescore for 60k threads | 5, 7 | Change-class priority queues + crawl lag + rescore lag histograms | Covered |
| 265 | Broken-link detect+fix SLA | 7, 10 | L17 probes + fix workflow with reversible edits | Covered |
| 266 | Offline slate judgement (doubly robust + SNIPS) | 8 | Counterfactual slate evaluation in ranking/M8 without live exposure | Covered |
| 267 | Always-valid sequential testing + CUPED | 8 | mSPRT-style peeking + variance reduction for SHADOW->ACTIVE | Covered |
| 268 | Calibration + selective abstain (Venn-Abers/isotonic) | 8 | Calibrated chances + cost-aware pass instead of weak guess | Covered |
| 269 | Uplift per page/topic (heterogeneous treatment) | 21 | Causal-forest lift prediction for rescue/pacing priority | Covered |
| 270 | Hierarchical reconciled forecasting | 21 | Topic forecasts that sum to site forecast with intervals | Covered |
| 271 | Slice finder + embedding/label health monitor | 14 | Auto weak-slice discovery + MMD drift + noise audit to IncidentKey | Covered |
| 272 | GPU-teacher to ONNX-student distillation (gain-gated) | 6 | Two-tower/cross-encoder teacher distills to CPU ONNX student | Covered |
| 273 | Changed-line mutation left + flaky quarantine | 15 | Pre-push changed-line PITest/Stryker gate + Tier-3 repeat-fail auto-P0/bisect with repro bundle | Covered |
| 274 | Deterministic simulation for jobs/outbox + per-family mutation floors | 15 | Seeded single-thread Temporal/Kafka/lease sim + per-family mutation floor so weak families cannot hide | Covered |
| 275 | Airtight review enforcement (no commit/push/release without reviews) | 17 | Isolated registrar signing + GitHub block on missing receipt + daily orphan scan with auto-revert | Covered |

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
  gap number from 1 to 275 is missing or if a part number it names does not
  exist.
* **Rollout.** The table is updated in the same commit as any part that changes
  coverage.

## Open questions

Open questions: none. Resolved by ADR-0029. This part holds no questions of its
own. The rows no longer depend on an open item: drive encryption for gap 27 is
row G of [part 18](18-open-questions.md), accepted by ADR-0029.
