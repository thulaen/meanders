# Stage B1 Build Plan: Walking Skeleton

Status: Approved by the owner on 2026-12-04 (ADR-0088, ADR-0089, ADR-0097, ADR-0098, ADR-0099)
Parent: [Build Plan Index](README.md), [Part 33](../spec/33-build-order-and-maintenance.md)
Entry gate: `B0.5-EXIT` passed at 100 percent.
Exit gate: `B1-EXIT` (Slice 1 BDD green, Modulith `verify()` + ArchUnit green, 16-service Compose stack healthy, all 5 walking-skeleton measurements + CoreNLP heap proof passed, `100%` tests/coverage and `>= 90%` mutation).

## Parallelism Map

* `B1-01` (Gradle + static analysis + exemplars) and `B1-02` (synthetic bootstrap corpus) run first.
* `B1-03`..`B1-05` (`kernel`) follow `B1-01`.
* `B1-06` (`security`), then `B1-07` (`observability`), then `B1-08` (`settings`) run sequentially after `B1-04` and `B1-05` following Part 25's DAG (`security -> kernel`; `observability -> kernel, security`; `settings -> kernel, security, observability`).
* `B1-09` (`storage`) follows `B1-07` and `B1-08`, then `B1-10` (`outbox`) and `B1-11` (Parquet archival) follow `B1-09`.
* `B1-12`..`B1-13` (`jobs` Temporal/fencing/window/ladder) follow `B1-06` and `B1-10`; `B1-14` (`operations` weekend stage runner, `Backup run` lifecycle, and in-process alert evaluator) follows `B1-13`.
* `B1-15`..`B1-17` (`compose/` 16-service stack) follow `B1-09` (`B1-17` also follows `B1-13`).
* `B1-18` (Slice 1 BDD) and `B1-19` (walking-skeleton measurement harness) follow `B1-14` and `B1-17`.

---

### B1-01 Scaffold Gradle 9.x multi-module build, version catalog, static gates, and canonical exemplars

* **Stage:** `B1`
* **Depends On:** `B0.5-EXIT`
* **Owning Module / Paths:** `backend/settings.gradle.kts`, `backend/build.gradle.kts`, `backend/gradle/libs.versions.toml`, `backend/config/checkstyle/`, `backend/src/test/java/org/meanders/ArchitectureTest.java`
* **Required Reading:** `docs/spec/15-quality-gates.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/33-build-order-and-maintenance.md`, `docs/adr/0069-ultra-quality-engineering-gates.md`, `docs/adr/0088-modular-monolith-topology-outbox-and-repo-layout.md`
* **REQ IDs:** `REQ-15-010`, `REQ-15-113`, `REQ-15-116`, `REQ-15-117`, `REQ-15-118`, `REQ-25-001`, `REQ-25-004`, `REQ-33-002`
* **Deliverable:** Locked `gradle/libs.versions.toml` matching Part 33's authoritative stack table, Error Prone + NullAway (`@NullMarked`), Checkstyle (80-char, 300-line, complexity <= 10), SpotBugs, JaCoCo (`100%`) and PITest (`>= 90%`, ADR-0098) supporting comma-separated `-PtargetPackage=<pkg[,pkg2,...]>` plus optional `-PtargetTests=<pkg[,pkg2,...]>` (defaulting to `<targetPackage>`, scoping `classDirectories` and `targetClasses`/`targetTests` for single-package atomic tasks while defaulting to full-module scope when omitted for `*-EXIT` runs), Spring Modulith `verify()`, ArchUnit 25-module acyclic DAG test (Gap 238), and canonical exemplar files (ADR-0069).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.ArchitectureTest' && ./gradlew -p backend check pitest` (`100%` pass, `>= 90%` mut).
* **Est. Context Budget:** `220k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-02 Commit clean-room synthetic bootstrap corpus (`contracts/fixtures/synthetic-forum/`)

* **Stage:** `B1`
* **Depends On:** `B0.5-EXIT`
* **Owning Module / Paths:** `contracts/fixtures/synthetic-forum/`, `tools/fixtures/verify-synthetic-corpus.sh`, `tools/fixtures/tests/test-synthetic-corpus.sh`
* **Required Reading:** `docs/spec/14-reliability-and-operations.md`, `docs/spec/29-test-strategy.md`, `docs/adr/0019-license-and-site-privacy.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-13-059`, `REQ-14-047`, `REQ-29-003`, `REQ-33-005`
* **Deliverable:** Clean-room synthetic XenForo threads (including multi-page threads, BBCode traps, emojis, long posts), GSC/GA4/Bing time series, and golden ranking labels with zero real site identifiers (Gap 260), powering Stages `B1`–`B4` and Tier 3 CI.
* **Verification Commands:** `bash tools/fixtures/tests/test-synthetic-corpus.sh && bash tools/fixtures/verify-synthetic-corpus.sh` (`100%` pass), `bash tools/hooks/check-privacy-encoding.sh`.
* **Est. Context Budget:** `160k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-03 Implement `kernel` core value records, `CanonicalUrl`, and root-config `Clock`/RNG wiring

* **Stage:** `B1`
* **Depends On:** `B1-01`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/kernel/core/`, `backend/src/main/java/org/meanders/` (root app config for `Clock`/RNG outside modules), `backend/src/test/java/org/meanders/kernel/core/`, `backend/src/test/java/org/meanders/RootConfigTest.java`
* **Required Reading:** `docs/spec/02-domain-model-and-glossary.md`, `docs/spec/09-ledger-and-planning.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`
* **REQ IDs:** `REQ-02-031`, `REQ-09-014`, `REQ-25-006`, `REQ-25-013`
* **Deliverable:** Pure `@NullMarked` validated value records in `org.meanders.kernel.core` with zero Spring beans, I/O, or clocks (`SiteId`, `PageKey(site_id, content_type, xenforo_id, page_number)` per Gap 246, `CanonicalUrl` dropping query/fragment and `page-1` while preserving `page-2+` and resolving `post-n`, `DerivationKey`, `ThreadId`, `PostId`, `RunId`, `CorrelationId`, `Score`, `SchemaVersion`), plus root application configuration (`org.meanders`) providing the injected `java.time.Clock` bean and seeded random factory, verified with `jqwik` property tests and `RootConfigTest`.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.kernel.core.*' -PtargetPackage='org.meanders.kernel.core' :jacocoTestCoverageVerification :pitest && ./gradlew -p backend check pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `185k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-04 Implement `kernel` closed `DomainError` and `Result` sealed types

* **Stage:** `B1`
* **Depends On:** `B1-03`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/kernel/error/`, `backend/src/test/java/org/meanders/kernel/error/`
* **Required Reading:** `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/28-failure-analysis.md`
* **REQ IDs:** `REQ-25-006`, `REQ-28-001`
* **Deliverable:** Pure `@NullMarked` `sealed interface DomainError` hierarchy and `sealed interface Result` closed outcome types in `org.meanders.kernel.error` with exhaustive `switch` coverage and zero Spring, I/O, or cross-module dependencies (Part 25).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.kernel.error.*' -PtargetPackage='org.meanders.kernel.error' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `165k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-05 Implement `kernel` pure immutable snapshot DTOs (Gap 238)

* **Stage:** `B1`
* **Depends On:** `B1-03`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/kernel/snapshot/`, `backend/src/test/java/org/meanders/kernel/snapshot/`
* **Required Reading:** `docs/spec/25-module-topology-and-drift-control.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-25-003`, `REQ-25-006`
* **Deliverable:** Pure immutable `PageSnapshot`, `PostSnapshot`, `QuerySnapshot`, and `GraphSnapshot` records in `org.meanders.kernel.snapshot` (preventing Layer 2/3 cyclic imports per Gap 238 while keeping all 10 domain lifecycle sealed record-state machines in their Part 26 owning modules).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.kernel.snapshot.*' -PtargetPackage='org.meanders.kernel.snapshot' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `170k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-06 Implement `security` module: SOPS/age secrets, KEK/DEK envelope, Ed25519, and owner auth/MFA

* **Stage:** `B1`
* **Depends On:** `B1-04`, `B1-05`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/security/`, `backend/src/test/java/org/meanders/security/`
* **Required Reading:** `docs/spec/13-security-and-privacy.md`, `docs/spec/28-failure-analysis.md`, `docs/spec/31-runbooks.md`
* **REQ IDs:** `REQ-13-006`, `REQ-13-008`, `REQ-13-020`, `REQ-13-067`, `REQ-13-069`, `REQ-28-001`
* **Deliverable:** Fail-closed SOPS/age secret loader, KEK/DEK envelope encryption & rotation support (Gap 184), Ed25519 key loading/signing/verification (zero HMAC), password + TOTP + WebAuthn/Passkey + single-use offline recovery codes + console-only first-boot enrollment token.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.security.*' -PtargetPackage='org.meanders.security' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `250k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-07 Implement `observability` module: `IncidentKey`, allowlist `Redactor`, OTLP async logs, metrics, `ProblemDetail`, push SPI, and `audit_log`

* **Stage:** `B1`
* **Depends On:** `B1-04`, `B1-05`, `B1-06`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/observability/`, `backend/src/fuzz/java/org/meanders/observability/RedactorFuzzTest.java`, `backend/src/test/java/org/meanders/observability/`
* **Required Reading:** `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/28-failure-analysis.md`, `docs/spec/30-observability-contract.md`, `docs/adr/0019-license-and-site-privacy.md`, `docs/adr/0088-modular-monolith-topology-outbox-and-repo-layout.md`, `docs/adr/0093-grafana-lgtm-observability-and-agent-diagnostic-mcp.md`
* **REQ IDs:** `REQ-12-046`, `REQ-14-024`, `REQ-14-028`, `REQ-28-009`, `REQ-30-001`, `REQ-30-002`, `REQ-30-003`, `REQ-30-005`, `REQ-30-006`, `REQ-30-009`
* **Deliverable:** Sole owner of deterministic `IncidentKey` grouping and allowlist `Redactor` (scrubbing secrets, OAuth params, usernames, titles, and `security`-loaded ADR-0019 blocklisted patterns + Jazzer fuzz target stub per ADR-0088), structured JSON logging with MDC keys, OTLP async log exporter (Gap 249), `DomainError -> ProblemDetail` mapper, `observability` push SPI for module health metrics (zero reverse dependencies per Gap 238), JFR ring-buffer recorder, and append-only `audit_log` writer with Gap 258 session columns.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.observability.*' -PtargetPackage='org.meanders.observability' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `260k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-08 Implement `settings` module: versioned store, optimistic `If-Match`/`ETag`, and 21 OpenFeature flags

* **Stage:** `B1`
* **Depends On:** `B1-05`, `B1-06`, `B1-07`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/settings/`, `backend/src/test/java/org/meanders/settings/`
* **Required Reading:** `docs/spec/27-configuration-registry.md`, `docs/spec/32-evolution-strategy.md`
* **REQ IDs:** `REQ-26-007`, `REQ-27-001`, `REQ-27-002`, `REQ-27-003`, `REQ-32-006`
* **Deliverable:** Versioned per-site settings repository, fail-fast startup validation against Part 27 bounds, optimistic concurrency (`VersionConflict` diff + `If-Match`/`ETag`, Gap 257), profile presets, and all 21 OpenFeature flags (default `off` while unbuilt).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.settings.*' -PtargetPackage='org.meanders.settings' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `220k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-09 Implement `storage` core: PostgreSQL 19 Flyway expand migrations, RLS roles, HikariCP 30-conn bulkhead, and jOOQ codegen

* **Stage:** `B1`
* **Depends On:** `B1-07`, `B1-08`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/storage/`, `backend/src/main/resources/db/migration/`, `backend/src/test/java/org/meanders/storage/`
* **Required Reading:** `docs/spec/04-infrastructure.md`, `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`, `docs/spec/32-evolution-strategy.md`, `docs/spec/34-operating-profile-and-resource-budget.md`
* **REQ IDs:** `REQ-04-069`, `REQ-13-026`, `REQ-13-027`, `REQ-13-068`, `REQ-25-007`, `REQ-32-001`, `REQ-32-013`
* **Deliverable:** Flyway baseline migrations (`settings`, `observability`, `audit_log` monthly `PARTITION BY RANGE`, `outbox`, `jobs`, `operations`), per-module DB roles with `site_id` RLS, HikariCP bulkhead matching Part 34's 30-connection proof (`statement_timeout`/`lock_timeout`/`idle_in_transaction`, Flyway timeout exemption, Gap 250), `aot-training` role cache support (Gap 237), and jOOQ Testcontainers codegen.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.storage.*' -PtargetPackage='org.meanders.storage' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `260k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-10 Implement role-isolated `outbox` (`outbox_app` / `outbox_worker`) + `SKIP LOCKED` Kafka relay

* **Stage:** `B1`
* **Depends On:** `B1-09`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/storage/outbox/`, `backend/src/test/java/org/meanders/storage/outbox/`
* **Required Reading:** `docs/spec/25-module-topology-and-drift-control.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-25-008`, `REQ-25-009`, `REQ-25-010`, `REQ-25-011`, `REQ-26-016`
* **Deliverable:** Separate `outbox.event_publication_app` and `outbox.event_publication_worker` tables with `fillfactor = 80`, fast autovacuum, `FOR UPDATE SKIP LOCKED` relay polling, Kafka `event_id` deduplication, resubmission after `events.resubmit_after_seconds`, and Testcontainers crash-recovery tests (Gap 239).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.storage.outbox.*' -PtargetPackage='org.meanders.storage.outbox' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `215k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-11 Implement Parquet cold-tier archival and privacy-tombstone replay helper

* **Stage:** `B1`
* **Depends On:** `B1-09`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/storage/archive/`, `backend/src/test/java/org/meanders/storage/archive/`
* **Required Reading:** `docs/spec/05-data-and-integrations.md`, `docs/spec/13-security-and-privacy.md`, `docs/spec/14-reliability-and-operations.md`, `docs/spec/31-runbooks.md`
* **REQ IDs:** `REQ-05-058`, `REQ-13-053`, `REQ-14-063`
* **Deliverable:** Bounded-memory Parquet exporter for aged partitions and mandatory privacy-tombstone replay verifier ensuring deleted posts never resurface after restore (Gap 178).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.storage.archive.*' -PtargetPackage='org.meanders.storage.archive' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `175k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-12 Implement `jobs` module: Temporal client, encrypted `PayloadCodec`, 8-state `Lease job` lifecycle, fencing leases, and `ContinueAsNew`

* **Stage:** `B1`
* **Depends On:** `B1-06`, `B1-10`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/jobs/`, `backend/src/test/java/org/meanders/jobs/`
* **Required Reading:** `docs/spec/26-idempotency-locking-and-state-machines.md`, `docs/spec/32-evolution-strategy.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-26-005`, `REQ-26-006`, `REQ-26-009`, `REQ-26-010`, `REQ-26-017`, `REQ-32-004`
* **Deliverable:** Temporal SDK integration with `ALLOW_DUPLICATE_FAILED_ONLY` workflow ID reuse policy (Gap 250), encrypted/redacted `PayloadCodec` with key-ID versioning for safe rotation/rollback, `ContinueAsNew` batch boundary helper, canonical Part 26 8-state sealed record-state `Lease job` lifecycle (`QUEUED`, `LEASED`, `PAUSING`, `PAUSED`, `SUCCEEDED`, `FAILED`, `BLOCKED`, `DEAD`), and PostgreSQL lease heartbeats with monotonic fencing tokens (100-concurrency Testcontainers test).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.jobs.*' -PtargetPackage='org.meanders.jobs' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `245k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-13 Implement `jobs` PSI/headroom degradation ladder (`L0`–`L4`) and canonical 7-state `Window transition` lifecycle

* **Stage:** `B1`
* **Depends On:** `B1-12`
* **Owning Module / Paths:** `backend/src/main/java/org/meanders/jobs/window/`, `backend/src/test/java/org/meanders/jobs/window/`
* **Required Reading:** `docs/spec/14-reliability-and-operations.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/adr/0087-heavy-worker-modes-and-budget-alignment.md`
* **REQ IDs:** `REQ-14-078`, `REQ-14-079`, `REQ-26-009`, `REQ-26-011`, `REQ-34-005`, `REQ-34-017`
* **Deliverable:** Linux cgroup v2 PSI/non-reclaimable memory monitor, hysteresis-guarded 5-step scheduler degradation ladder (`L0_FULL`, `L1_DEFER_HEAVY`, `L2_REDUCE_CANDIDATES`, `L3_READ_ONLY_CORE`, `L4_EMERGENCY_SHED`), safe `day` boot default, and the canonical Part 26 7-state sealed `Window transition` lifecycle owned by `jobs` (`IDLE`, `DRAINING`, `ENTERING`, `ACTIVE`, `SWITCHING_HEAVY`, `LEAVING`, `FAILED` with `target` in `{heavy_jvm, heavy_native, weekday_heavy_test, weekend_state, weekend_stage}`, blocking new leases during `DRAINING`, and `FAILED -> LEAVING -> IDLE` recovery; Gap 252).
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.jobs.window.*' -PtargetPackage='org.meanders.jobs.window' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `230k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-14 Implement `operations` weekend stage runner (`S1`–`S6`), `Backup run` lifecycle, in-process alert evaluator, and operational health monitors

* **Stage:** `B1`
* **Depends On:** `B1-13`
* **Owning Module / Paths:** `tools/weekend/run-stage.sh`, `tools/weekend/tests/test-run-stage.sh`, `backend/src/main/java/org/meanders/operations/weekend/`, `backend/src/main/java/org/meanders/operations/backup/`, `backend/src/main/java/org/meanders/operations/monitors/`, `backend/src/test/java/org/meanders/operations/`
* **Required Reading:** `docs/spec/23-aegis-and-quality-loop.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`, `docs/spec/29-test-strategy.md`, `docs/spec/30-observability-contract.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/adr/0080-weekend-run-window-on-demand-stages-and-priority.md`, `docs/adr/0100-global-heavy-run-failure-and-fault-blocking.md`
* **REQ IDs:** `REQ-23-078`, `REQ-23-079`, `REQ-23-080`, `REQ-23-094`, `REQ-26-009`, `REQ-29-006`, `REQ-30-004`, `REQ-30-007`, `REQ-30-008`, `REQ-30-010`
* **Deliverable:** Script-level and `operations` stage orchestrator running `S1`, `S2`, split `S3a`/`S3b`, `S4`, `S5`, `S6` inside `resources.test_stage_ceiling_gb` with checkpointing, agent-priority teardown/yield/resume, weekday on-demand `heavy` test-stage support for `S2`/`S3a`/`S3b` (Gap 235), atomic heavy-run status persistence to `${MEANDERS_HEAVY_STATE_FILE:-/srv/data/meanders/heavy-runs/status.json}` (ADR-0100: recording `status`, `open_faults`, `unreviewed_findings`, and `fault_ids`), canonical 5-state `Backup run` sealed lifecycle (`IDLE`, `RUNNING`, `VERIFYING`, `DONE`, `FAILED`), in-process alert evaluator active while `prometheus` is stopped (`REQ-30-008`), operational monitors covering `REQ-30-010` (daily isolated synthetic canary Gap 225, dependency-aware alert inhibition Gap 221, silent zero-row connector alert Gap 222, PostgreSQL XID wraparound monitor Gap 151, dead-man's-switch heartbeat Gap 220, and per-directory SSD growth forecaster "months until 80%" Gap 226), and overdue reporting at `weekend.window_end`.
* **Verification Commands:** `bash tools/weekend/tests/test-run-stage.sh && ./gradlew -p backend :test --tests 'org.meanders.operations.*' -PtargetPackage='org.meanders.operations' :jacocoTestCoverageVerification :pitest` (`100%` cov, `>= 90%` mut).
* **Est. Context Budget:** `235k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-15 Author core data & broker Compose definitions (`postgres`, `opensearch`, `kafka`, `temporal`, `opa`, `backup`)

* **Stage:** `B1`
* **Depends On:** `B0.5-04`, `B0.5-15`, `B1-09`
* **Owning Module / Paths:** `compose/base.yml`, `compose/data.yml`, `compose/postgres/postgresql.conf`, `compose/opensearch/opensearch.yml`, `compose/tests/test-data-compose.sh`
* **Required Reading:** `docs/spec/04-infrastructure.md`, `docs/spec/27-configuration-registry.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/adr/0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md`
* **REQ IDs:** `REQ-04-075`, `REQ-04-077`, `REQ-34-003`, `REQ-34-021`
* **Deliverable:** Hardened (`cap_drop: ALL`, `read_only`, `tmpfs` `/tmp`, `internal: true` network) pinned-digest Compose definitions for PostgreSQL 19 + AGE (30-conn budget, `shared_buffers 448MB`, `work_mem 6MB`, `superuser_reserved_connections=2`, `wal-spool` rw), `backup` SSH shipper, OpenSearch 3.x (`replicas: 0`, Faiss `256mb` breaker, `bootstrap.memory_lock: false`, `dynamic: strict`, `max_clause_count`, Gap 251), Kafka 4.x KRaft, Temporal, and OPA.
* **Verification Commands:** `bash compose/tests/test-data-compose.sh` (`100%` pass), `docker compose -f compose/base.yml -f compose/data.yml config -q`, `bash tools/hooks/check-staged.sh`.
* **Est. Context Budget:** `210k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-16 Author 24/7 Grafana LGTM Compose definitions (`otel-collector` custom `ocb`, `prometheus`, `loki`, `tempo`, `grafana`)

* **Stage:** `B1`
* **Depends On:** `B1-15`
* **Owning Module / Paths:** `compose/lgtm.yml`, `compose/otel/builder-config.yaml`, `compose/otel/otel-collector.yaml`, `compose/loki/loki.yaml`, `compose/tempo/tempo.yaml`, `compose/prometheus/prometheus.yml`, `compose/tests/test-lgtm-compose.sh`
* **Required Reading:** `docs/spec/04-infrastructure.md`, `docs/spec/30-observability-contract.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/adr/0093-grafana-lgtm-observability-and-agent-diagnostic-mcp.md`
* **REQ IDs:** `REQ-04-070`, `REQ-04-074`, `REQ-34-019`
* **Deliverable:** Custom `ocb` minimal OpenTelemetry Collector (`GOMEMLIMIT` + `memory_limiter`), 24/7 Loki (`structured_metadata`, volume shedding), 24/7 Tempo, Prometheus (`metrics.retention_days` / `metrics.retention_size_gb`), and Grafana provisioned dashboards strictly inside Part 34's `13.00 GB` day budget (Gap 249).
* **Verification Commands:** `bash compose/tests/test-lgtm-compose.sh` (`100%` pass), `bash tools/hooks/check-staged.sh`.
* **Est. Context Budget:** `205k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-17 Author application, worker, and AI runtime Compose definitions (`app`, `worker`, `llm-embed`, `llm-rerank`, `onnx`, `aegis` stub)

* **Stage:** `B1`
* **Depends On:** `B1-15`, `B1-16`, `B1-13`
* **Owning Module / Paths:** `compose/app.yml`, `compose/heavy-jvm.yml`, `compose/heavy-native-ai.yml`, `compose/tests/test-app-compose.sh`
* **Required Reading:** `docs/spec/04-infrastructure.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/adr/0087-heavy-worker-modes-and-budget-alignment.md`
* **REQ IDs:** `REQ-04-007`, `REQ-04-009`, `REQ-34-004`, `REQ-34-017`, `REQ-34-020`
* **Deliverable:** All 16 day-state services plus `Heavy-JVM` (`816 MB` thin parent + `<= 1,900 MB` isolated CoreNLP subprocess = `<= 2,716 MB` inside `3.7 GB` with `1,072 MB` margin) and `Heavy-Native-AI` overrides (`<= 2,716 MB` `llama.cpp` native cap when reserving `256 MB` Z3 headroom, plus `339 MB` day native allowance per Gap 252), healthchecks, startup layer order `0..6`, and `meanders-ctl compose up -d` integration tests.
* **Verification Commands:** `bash compose/tests/test-app-compose.sh` (`100%` pass), `bash tools/hooks/check-staged.sh`.
* **Est. Context Budget:** `195k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-18 Implement Slice 1 BDD scenarios (Journey 1 + Journey 14 skeleton)

* **Stage:** `B1`
* **Depends On:** `B1-14`, `B1-17`
* **Owning Module / Paths:** `backend/src/test/java/org/meanders/bdd/Slice1WalkingSkeletonBddTest.java`
* **Required Reading:** `docs/spec/29-test-strategy.md`, `docs/spec/26-idempotency-locking-and-state-machines.md`
* **REQ IDs:** `REQ-29-002`, `REQ-29-007`, `REQ-29-020`
* **Deliverable:** Executable Given/When/Then Testcontainers BDD scenarios proving layer-order `0..6` startup, fail-fast invalid config rejection, fail-closed corrupted SOPS/age secret startup with zero leaked bytes, and `L0`–`L4` + heavy-window skeleton transitions.
* **Verification Commands:** `./gradlew -p backend :test --tests 'org.meanders.bdd.Slice1*'` (`100%` pass).
* **Est. Context Budget:** `180k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-19 Build and run the Stage B1 walking-skeleton measurement harness (Part 33 targets + CoreNLP JFR proof)

* **Stage:** `B1`
* **Depends On:** `B1-02`, `B1-17`, `B1-18`
* **Owning Module / Paths:** `tools/measure/run-b1-measurements.sh`, `tools/measure/tests/test-b1-measurements.sh`, `docs/spikes/B1-measurement-report.md`
* **Required Reading:** `docs/spec/33-build-order-and-maintenance.md`, `docs/spec/34-operating-profile-and-resource-budget.md`, `docs/spec/30-observability-contract.md`
* **REQ IDs:** `REQ-33-003`, `REQ-33-005`, `REQ-34-020`
* **Deliverable:** Automated measurement harness executing all 5 Part 33 targets under the clean-room synthetic corpus (`meanders.cgroup.memory.non_reclaimable_bytes` soak, heavy-window enter/leave ceiling, 100-concurrency lease fencing, `app` kill outbox recovery, Stage `S1` cgroup footprint, plus staged CoreNLP Pass 1/Pass 2 JFR subprocess RSS proof `<= 2,716 MB`).
* **Verification Commands:** `bash tools/measure/tests/test-b1-measurements.sh && bash tools/measure/run-b1-measurements.sh` (`100%` pass within Part 34 ceilings).
* **Est. Context Budget:** `190k` tokens (`<= 400k` cap; Mode A `OpenEvolve`).

### B1-EXIT Stage B1 Exit Gate Verification

* **Stage:** `B1`
* **Depends On:** `B1-01` through `B1-19`
* **Owning Module / Paths:** `docs/spikes/B1-exit-gate-report.md`
* **Required Reading:** `docs/spec/33-build-order-and-maintenance.md`, `docs/spec/29-test-strategy.md`
* **REQ IDs:** `REQ-33-001`, `REQ-33-003`
* **Deliverable:** Verify Slice 1 BDD green, Modulith `verify()` + ArchUnit green, all 16 Compose services healthy, measurement report within Part 34 arithmetic proof, 100 percent coverage/tests, `>= 90` percent mutation score, and zero open P0/P1 issues before opening Stage `B2`.
* **Verification Commands:** `./gradlew -p backend check pitest`, `bash tools/hooks/check-readiness.sh --all`.
* **Est. Context Budget:** `95k` tokens (`<= 400k` cap).
