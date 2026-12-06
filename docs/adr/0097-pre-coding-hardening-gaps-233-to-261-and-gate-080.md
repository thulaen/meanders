# ADR-0097: Close 29 pre-coding blockers and real-world gaps (Gaps 233 to 261) and upgrade hooks to GATE_VERSION 0.8.0

Status: Accepted (amended in part by ADR-0100: GATE_VERSION 0.9.0 global heavy-run failure and fault blocking; Gap 240 amended in part by ADR-0101 for initial local Dell-only backup mode)
Date: 2026-12-04
Decided by: Owner (thulaen), who approved the pre-coding hardening plan on
2026-12-04 after a full forensic audit of Parts 1 to 34, all 70 method families,
ADRs 0001 to 0096, and Gaps 1 to 232.

## Context

After closing Gaps 97 to 232 (ADR-0096) and expanding the catalog to 700 methods
across 70 families (ADR-0091), a final pre-coding forensic audit across
infrastructure, database, Grafana LGTM, Stanford CoreNLP, XenForo 2.3, GA4/GSC,
MCP security, and the 700-method engine uncovered 29 genuine items outside
Gaps 1 to 232: 16 specification contradictions or coding blockers that would
break Stage B0.5 or Stage B1 compilation, CI, or container startup, plus 13
real-world operational, measurement, and runtime gaps.

## Decision

Close all 29 items in Release 1 as Gaps 233 to 261 in `docs/spec/19-gap-traceability.md`
(bringing the register to 261 gaps: 259 Covered, 2 Withdrawn, 0 Open) and grant
`Owner-Approval: ADR-0097` for the `tools/hooks/` updates in `GATE_VERSION`
`0.8.0`:

### A. Pipeline, hooks, CI budgets, and build toolchain (Gaps 233 to 237)

1. **Gap 233 (Tier 3 CI `R13` clean-room mode):** Add `MEANDERS_CI=1` / `--ci`
   to `tools/hooks/readiness/rules-r13.sh` (and `check-readiness.sh`) so Tier 3
   CI validates the `GanitEvolve:` trailer, bans `skipped*`, and enforces Mode B
   triggers without failing closed on an untracked local `/srv/data` evidence
   directory, while CI recomputes tests, coverage, and mutation directly.
2. **Gap 234 (Hook coverage for `compose/`, `contracts/`, `*libs.versions.toml`,
   `pipeline/*.ts`, and container `tmpfs`):** Add `compose/*`, `contracts/*`,
   and `*libs.versions.toml` (plus `*.toml` comment marker `#` in `marker_of()`)
   to `is_code()` in `common.sh` and to `container-deploy` / `api-contract` /
   `supply-chain-license` triggers in `review-receipt.sh` (amending ADR-0039);
   extend `rules-r14.sh` duplicate-default checks across `docs/methods/`; apply
   the 400-line non-class script limit to `pipeline/*.ts` in `check-staged.sh`;
   and exempt container-only `tmpfs` temp-directory mounts inside
   `compose/*.yml` and `Dockerfile*`.
3. **Gap 235 (Tier 3 changed-module mutation, weekday `heavy` test-stage, and
   Stage S3a/S3b split):** Amend Part 15, ADR-0049, ADR-0080, and ADR-0087 so
   Tier 3 runs changed/affected-module mutation (full 700-method mutation runs
   exclusively in Weekend Stage S4, Part 29), weekday pushes needing
   OpenSearch/Kafka/Temporal Testcontainers may enter an on-demand `heavy`
   test-stage (`2.40 GB` ceiling by temporarily stopping `grafana`,
   `prometheus`, and `aegis`), and Weekend Stage S3 splits into `S3a`
   (`postgres + kafka`) and `S3b` (`postgres + temporal`) so every stage stays
   inside `resources.test_stage_ceiling_gb`.
4. **Gap 236 (Linux cgroup v2 top-level CI slice coordination):** Because
   systemd parents `user-<ci-uid>.slice` under `user.slice` rather than
   `meanders.slice`, dynamically reduce `meanders.slice` `MemoryMax` by the
   active CI slice budget (`1.50 GB` day / `2.40 GB` test stage) whenever CI
   runs so both top-level slices sum strictly to `<= resources.cap_gb`
   (`13.00 GB`), avoiding privileged DinD.
5. **Gap 237 (Build-time AOT, `pnpm` allowlist, pinned Part 33 AI/ML stack,
   `ADR-0036` math alignment, and `L13` CPU deferral):** Add a build-time
   `aot-training` Spring profile and emit role/heap-matched AOT caches
   (`app.aot`, `worker-day.aot`, `worker-heavy-jvm.aot`,
   `worker-heavy-native.aot`); replace global `pnpm --ignore-scripts=true` with
   lockfile-verified `onlyBuiltDependencies` (`esbuild`, `lefthook`,
   `playwright`, `@dagger.io/dagger`) plus a Tier 2 Maven/Packagist 7-day
   package-age check; pin OpenNLP, Java ML/math/graph libraries, `llama.cpp`,
   GGUF/ONNX/CoreNLP weights, and `mcp-remote` in Part 33; align `M2` and
   `M6` to `M15` to `ADR-0036` (Apache Commons Statistics/Numbers for
   distributions and tests, Hipparchus for matrices/solvers; retire `StatsKit`);
   and align `L13.5`/`L13.9` with Part 8 (GBDT/linear surrogate in Release 1,
   neural training deferred to GPU worker).

### B. Modular monolith, outbox, backup networking, CoreNLP, and chunking (Gaps 238 to 242)

1. **Gap 238 (Part 25 acyclic dependency fixes and pure `kernel` snapshots):**
   Expand `operations` allowed dependencies (`modelhub, xenforo, embedding,
   knowledge, retrieval, ranking, bridge`), add `modelhub` to `meta`, expose a
   push-reload SPI in `observability.api` for its 3 `Restart: No` settings, and
   define immutable `kernel` input snapshots passed by `ranking`/`ledger` into
   pure `contentmethods`/`linkmethods` (moving ML training/registry/ledger I/O
   to `jobs`/`modelhub`/`ledger` adapters).
2. **Gap 239 (Isolated `outbox_app` / `outbox_worker` tables with `SKIP LOCKED`):**
   Separate Spring Modulith outbox persistence per JVM role (`outbox_app` and
   `outbox_worker`) or route all `app <-> worker` events over `@Externalized`
   Kafka topics, guarding resubmission polls with `FOR UPDATE SKIP LOCKED`.
3. **Gap 240 (`postgres` local WAL spool -> `backup` SSH shipper & backup traps):**
   Keep `postgres` on `internal: true`, archive WAL to a shared local
   `{DATA_ROOT}/wal-spool` volume shipped to `{BACKUP_HOST}` by `backup` every
   1 to 2 minutes, require an automatic forced full backup if the 8 GB WAL
   breaker ever drops unarchived segments, align `0750` group read permissions
   for `backup` (`cap_drop: ALL`), use forced-command SSH + `expire-auto=n`
   instead of `chattr +a` on `{BACKUP_HOST}`, and budget 3x OpenSearch vector
   disk space for local `fs` snapshots.
4. **Gap 241 (Isolated Stanford CoreNLP subprocess & statistical coref):**
   Isolate Stanford CoreNLP in a dedicated Gradle subproject / subprocess
   launched by `Heavy-JVM` `worker` (preventing Lucene 4.x/7.x and legacy
   `protobuf-java` classpath collisions and reclaiming 100% OS memory on exit),
   store English model JARs on `{DATA_ROOT}/models/corenlp/` verified by SHA-256
   (Gap 180), pin `coref.algorithm=statistical` + `coref.md.type=dep` (with
   Pass 1 `mention` serialization), and update `C3.3` to consume Pass 2 output.
5. **Gap 242 (`C20.6` streaming `--pooling none` & `C20.7` oversized block rule):**
    Configure `Heavy-Native-AI` `llama-server` late-chunking with `--pooling none`
    and a streaming `JsonParser` accumulator (never materializing an `8,000 x
    1,024` matrix in `Heavy-Native-AI`'s `205 MB` orchestration heap), and add a
    line-aligned sub-chunking fallback in `C20.7` when a `[CODE]` or `[QUOTE]`
    block exceeds `chunking.day_max_tokens` or `chunking.max_tokens`.

### C. 700-method engine, XenForo 2.3, MCP security, and UX blockers (Gaps 243 to 248)

1. **Gap 243 (Zero-BM25 cleanup in `L1`, `L7.3`, and `C14.4`):** Replace all
    remaining Okapi BM25 / BM25F methods and settings in `L1`, `L7.3`, and
    `C14.4` with ONNX Learned Sparse + exact/phrase filters per ADR-0052.
2. **Gap 244 (Two-level weight hierarchy & typed `M6`–`M20` SPI + `M5.1` DAG):**
    Specify inter-family aggregation and `L13` feature integration in Parts 7
    and 8 (separating `L13.7`/`L13.8` training losses from runtime ensemble
    weights), split `M`'s Java SPI into typed roles (`EvidenceEvaluator`,
    `DiagnosticGuard`, `SolverSubroutine`, `ProposalGenerator`,
    `AllocationPolicy`), and define the intra-cycle `M6`–`M20` DAG in `M5.1`.
3. **Gap 245 (Machine-readable method settings schema & stale/duplicate fixes):**
    Define `contracts/methods/settings.yaml` (validated in Tier 2 against
    `docs/methods/*.md`) for typed codegen and grouped Part 12 UI; fill numeric
    provisional defaults/bounds on `C6.3`, `C6.5`, `C6.6`; assign
    `article.min_anchor_words` ownership to `C9` (cited by `L8`); align `M2.10`
    to `ranking.audit.*`; and align `C18.1`, `L10.10`, and `L17.5` with Gap 97
    (clean BBCode `[URL]`, render-time `data-meanders-*`, reject `[`/`]` in
    anchors rather than fake escaping).
4. **Gap 246 (Multi-page & multi-content `Page` identity):** Key `Page`
    uniquely by `(site_id, content_type, xenforo_id, page_number)` (`thread |
    resource | external`) and recompute `(post_id -> page_number)` across the
    thread on post deletion, split, merge, or `messagesPerPage` change.
5. **Gap 247 (XenForo delta endpoint, guest-key safety, & paginated bulk ops):**
    Add a signed, keyset-paginated read-only delta endpoint and `xf_bb_code`
    registry endpoint on the add-on strictly scoped to guest permissions
    (`XF\Visitor::with(0)`), require a dedicated zero-privilege user API key (or
    startup private-node canary test), paginate `/reconcile` and `/feedback`
    (`after_id`, `limit <= 500`), and execute bulk unwrap / bulk 301 slug
    updates via resumable `XF\Job\AbstractJob` batches (`<= 50` posts/step).
6. **Gap 248 (Approval Inbox terminal states, WCAG 2.1.4 toggle, & server-bound
    MCP taint barrier):** Add `STALE`, `SUPERSEDED`, and `FAILED` states to
    Part 26 Approval Inbox + `approvals.get` MCP tool; add a WCAG 2.1.4
    disable/remap toggle and input-focus guard for ACP shortcuts; bind
    `untrusted_text_read` server-side to an opaque `Mcp-Session-Id` persisted in
    PostgreSQL (removing `"none"` fallback and splitting Read vs clean-only Tune
    keys), scrub/quarantine usernames, titles, BBCode attributes, and GSC
    queries, and block `settings.rollback`, `profile.apply`, and `reservation.*`
    when tainted.

### D. Real-world operational, measurement, and runtime gaps (Gaps 249 to 261)

1. **Gap 249 (LGTM `13.00 GB` log collection, cardinality, & rate shedding):**
    Use async non-blocking OTLP log export from JVM services + minimal custom
    `ocb` collector with `GOMEMLIMIT`, restrict Loki indexed labels to
    `{service, module, level, site_id}` with IDs in `structured_metadata` and
    `16 MB` cache cap, use Prometheus native histograms for the 700 methods, and
    enforce `logs.retention_size_gb`/`traces.retention_size_gb` via
    `operations` rate shedding and compactor APIs.
2. **Gap 250 (PostgreSQL pools, Flyway timeout exemption, & Temporal upgrade
    safety):** Increase `max_connections` to 28 to 32 (giving Temporal 6+6
    connections), exempt Flyway DDL and `pgBackRest` from
    `postgres.statement_timeout_ms`, add autovacuum tuning on Temporal tables,
    switch Temporal retries to `ALLOW_DUPLICATE_FAILED_ONLY` + episode suffix,
    add versioned `PayloadCodec` key rotation (`key_id`, 60-day retention) to
    Runbook 10, and apply Expand/Contract versioned workflow types for N-1
    rollback safety.
3. **Gap 251 (OpenSearch 3.x Faiss breaker & `ADR-0052` clause cap):** Pin
    `knn.memory.circuit_breaker.limit: 256mb`, set `bootstrap.memory_lock:
    false`, enforce `dynamic: strict` mappings, and configure
    `indices.query.bool.max_clause_count` + top-K sparse query-term pruning.
4. **Gap 252 (Heavy-window safe boot, direct mode swap, & Z3 headroom):**
    Always boot Compose `worker` in `day` mode before scheduler reconciliation,
    add `SWITCHING_HEAVY` transition in Parts 26 and 34 for direct `Heavy-JVM
    <-> Heavy-Native-AI` swaps, and reserve `256 MB` out of `Heavy-Native-AI`'s
    native cap whenever Z3 SMT runs on `worker`.
5. **Gap 253 (Egress proxy, `meanders-ctl` SOPS/CA automation, Gap 183
    clarification, & full-request Ed25519 signing):** Route outbound connectors
    and `aegis` GitHub sync via a narrow allowlist egress proxy blocking
    RFC-1918 LAN targets; standardize `meanders-ctl compose up` (SOPS -> tmpfs)
    and `operations`-managed local private CA cert renewal with Spring Boot
    `SslBundle` hot reload; clarify Gap 183 receipt registrar as an honest-skip
    local daemon backed by Tier 3 CI; and sign the canonical `METHOD\nPATH_AND_
    SORTED_QUERY\nPROTOCOL_VERSION\nTIMESTAMP\nNONCE\nSHA256(BODY)` tuple with
    a global nonce table on all add-on endpoints.
6. **Gap 254 (Linux host `chrony-wait` timeout, BuildKit/Dagger GC, & host
    `zram`):** Cap `chrony-wait` at `60s` with RTC sanity check and degraded
    flag; add weekly `docker builder prune`, Dagger BuildKit GC, and scoped
    `docker volume prune`; permit host-only `1 to 2 GB` `zram` for Ubuntu and
    coding agents while keeping `meanders.slice` at `MemorySwapMax=0`.
7. **Gap 255 (XenForo BBCode, cache invalidation, Cloudflare/CSP, & 2.4 hook
    bypass):** Add `[HEADING]`, `[IMG]`, `[MEDIA]`, `[EMAIL]`, and synced
    `xf_bb_code` custom-tag guards; enforce `message_state`/`discussion_state`/
    `canView()` at apply time; require `setIsAutomated()`, `setSendAlert(false)`,
    `logEdit(false)`, `messageMaxLength` pre-check, and `RenderCache` /
    `XF\Search` / `PageCache` invalidation; ship click tracking via `<xf:js>`
    with `data-cfasync="false"`, `gtag` beacon / `dataLayer` / `zaraz.track`,
    and `click` + `auxclick`; and bypass `XFCP_Html` automatically when
    `XF::$versionId` exceeds the certified version line.
8. **Gap 256 (GA4 `(other)` fallback, organic calibration, & GSC split pulls):**
    Check GA4 `dataLossFromOtherRowGrouping` and pair GA4 with an optional
    zero-PII first-party `sendBeacon` aggregate click counter polled via
    `/feedback`; compute Gap 131 strictly on `google / organic` GA4 sessions;
    require `event.isTrusted && !navigator.webdriver && !document.prerendering`;
    split GSC pulls (`[date, page]`, `[date, page, query]`, `[date, country,
    device]`) with automatic URL-prefix sub-partitioning on row caps and
    explicit `dataState: "all"` vs `"final"`.
9. **Gap 257 (Frontend pre-rollback preview, `ETag`/`BroadcastChannel`, &
    `aria-live`):** Add mandatory pre-rollback Impact Preview modal,
    `If-Match`/`ETag` + `BroadcastChannel` conflict-diff UX, and `aria-live` +
    focus restoration on batch triage queues in Part 12.
10. **Gap 258 (Dual-agent concurrency locks, MCP `max_bytes` / `exports.read_chunk`,
    & `audit_log` attribution):** Provision per-client keys (`claude-code`,
    `claude-desktop`, `gemini`, `antigravity`), add short-lived advisory locks
    per `incident_key` / `model_role` / `settings_profile`, enforce
    `mcp.response.max_bytes` + summary filters + `exports.read_chunk` cursor,
    and add indexed `client_program`, `server_session_id`, `session_label`,
    `taint_state`, and `approval_request_id` columns to `audit_log`.
11. **Gap 259 (CoreNLP messy-post stripping, timeouts, & `C16.1` English gate):**
    Add `nlp.corenlp.*` settings stripping `[CODE]`/log/URL spans before
    CoreNLP, capping sentence tokens and mentions, enforcing per-post wall-clock
    timeouts and poison-pill dead-letter states, and gating English CoreNLP on
    `C16.1` English confidence.
12. **Gap 260 (`Heavy-JVM` matrix caps, Day 1 to 60 cold-start guards, &
    clean-room synthetic corpus):** Cap `L24.4` dense pseudoinverse at `<= 500`
    nodes (iterative CG / Hutchinson above), add nightly CPU budgets in `M5.4`,
    add explicit `min_observations` / zero-denominator `"not run"` guards across
    `L21`–`L30` and `M6`–`M20`, and commit a clean-room synthetic forum +
    analytics bootstrap corpus generator for Stages B1 to B4 and Tier 3 CI.
13. **Gap 261 (Correlation-cluster share caps across 300 linking methods):**
    Add `M19.6` correlation-cluster share caps in `M1.1` and `M19.6` so 5 to 8
    collinear families with `floor > 0` cannot sum together to drown out
    orthogonal signals.

## Alternatives considered

* **Deferring these 29 items until discovered during coding:** Rejected; the 16
  blockers would fail compilation, CI, or startup immediately in Stages B0.5
  and B1, causing repeated mid-build spec amendments and wasted tokens.
* **Weakening security or dropping CoreNLP/LGTM:** Rejected; every fix preserves
  the exact `13.00 GB` cap, 700-method Release 1 scope, GPLv3 CoreNLP, 24/7
  Grafana LGTM, and zero-PII rules.

## Consequences

* `docs/spec/19-gap-traceability.md` expands to 261 gaps (259 Covered, 2
  Withdrawn, 0 Open).
* `tools/hooks/GATE_VERSION` advances to `0.8.0` under `Owner-Approval:
  ADR-0097` (together with `ADR-0098`).
* Amends in part ADR-0039, ADR-0049, ADR-0052, ADR-0070, ADR-0080, ADR-0086,
  ADR-0087, ADR-0088, ADR-0091, ADR-0092, ADR-0093, ADR-0094, ADR-0095, and
  ADR-0096.
