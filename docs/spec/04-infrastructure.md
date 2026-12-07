# Infrastructure

Status: Approved by the owner on 2026-12-06 (ADR-0026, ADR-0093, ADR-0096; amended by ADR-0101 on 2026-12-05 and ADR-0104/ADR-0105/ADR-0107 on 2026-12-06)
Part: 4 of the Meanders specification
Related: [part 3](03-architecture.md), [part 14](14-reliability-and-operations.md),
[part 22](22-operations-and-reliability.md),
[ADR-0011](../adr/0011-testcontainers-and-seven-day-pruning.md),
[ADR-0013](../adr/0013-drive-layout-and-external-backups.md),
[ADR-0022](../adr/0022-java-se-25-lts.md),
[ADR-0023](../adr/0023-docker-compose-deployment.md),
[ADR-0026](../adr/0026-infrastructure-decisions.md),
[ADR-0101](../adr/0101-local-dell-only-backup-mode.md),
[ADR-0104](../adr/0104-spot-auto-issues-jit-tests-infer-guava-assertj-chaos-sync.md),
[ADR-0105](../adr/0105-three-min-target-fifty-eur-cap-five-subagents-and-link-adaptation.md),
[ADR-0107](../adr/0107-aws-codebuild-ireland-and-full-gcp-removal.md),
[handoff brief](../handoff-brief.md)

## Context

Meanders runs as a Docker Compose stack on the Dell under the memory cap of part 34 (ADR-0034)
(ADR-0023). ADR-0023 leaves five things for this part: the image build tool,
the health checks, the network layout, where backups run, and the CI runner
profile. The brief also asks for a memory budget per service, a scheduler that
keeps heavy jobs from overlapping, placement rules for the two SSDs, and safe
updates. This part covers gaps 23 to 28, 37, 39, 40 and 82, and records the
decisions in ADR-0026.

## Goals and non-goals

### Goals

1. A stack that starts with `meanders-ctl compose up` (decrypting SOPS/age
   secrets into tmpfs and booting `worker` in `day` mode, ADR-0097 / Gaps
   252–253) and stays under the cap of part 34.
2. Nothing on the OS drive except the operating system and Docker's program
   files. Data, caches, builds and temp files live on the second SSD.
3. A scheduler that never lets heavy-window jobs, tests and builds pass the cap.
4. Updates that roll back on their own when a health check fails.
5. A move to another PC with the repository, encrypted settings, a backup and
   one command.

### Non-goals

* Kubernetes or another orchestrator. Compose is the decision (ADR-0023).
* Running the stack on the Windows PC in release 1. The Dell is the host.

## Design

### Services

| Service | Image source | Always on |
|---|---|---|
| `app` | Built from the repository (application and dashboard) | yes |
| `postgres` | Project-built image on the pinned official PostgreSQL 19 base, with Apache AGE added. It is adopted only when AGE supports that version (ADR-0010) | yes |
| `opensearch` | Pinned official image | yes |
| `kafka` | Pinned official image, KRaft, one node | yes |
| `temporal` | Pinned official image | yes |
| `llm-embed` | llama.cpp server, embedding model | yes |
| `llm-rerank` | llama.cpp server, `0.6B` reranker | yes |
| `onnx` | ONNX Runtime service for GLiNER and classifiers | yes |
| `opa` | Pinned official Open Policy Agent image | yes |
| `worker` | Same image as `app` with the worker role | yes |
| `grafana` | Pinned official image | yes |
| `prometheus` | Pinned official image | yes |
| `otel-collector` | Project-built minimal custom `ocb` OpenTelemetry Collector image with `GOMEMLIMIT` (Gap 249 / ADR-0097) | yes |
| `loki` | Pinned official Grafana Loki image (single-binary monolithic TSDB, ADR-0093) | yes (24/7) |
| `tempo` | Pinned official Grafana Tempo image (single-binary monolithic local blocks, ADR-0093) | yes (24/7) |
| `aegis` | Built from the repository (part 23) | yes |
| `pyroscope` | Pinned official Grafana Pyroscope image (expanded host `resources.cap_gb >= 20.0` only, ADR-0093) | optional override |
| `xenforo-test` | PHP, MariaDB and nginx for the test forum | profile `testing` |
| `ci-runner` | Self-hosted GitHub Actions runner that calls the Dagger pipeline (ADR-0033) | profile `ci` |
| `gpu-worker` | Worker with GPU access | profile `gpu` (later) |
| `crawl` | Headless browser for pages that need rendering (part 5), 1.0 GB estimate | job, admitted by the scheduler |
| `backup` | pgBackRest and archive tools (see Backups below), 0.5 GB estimate | job, admitted by the scheduler |

Sixteen services are always on in the day state (fourteen core services plus
24/7 `loki` and `tempo`, ADR-0093), and their limits live in
[part 34](34-operating-profile-and-resource-budget.md). The
`crawl` and `backup` containers are jobs that the scheduler admits against
measured use (part 34), and they are not in the always-on total.

All image references are pinned by digest. Renovate runs in report-only mode.
The project works on `main` with no pull requests (part 17), so Renovate opens
none. It lists digest updates, and an agent makes the small commit after the gates pass.

### Memory budget

The cap (`resources.cap_gb`) is a parent cgroup for the whole stack, set through the Compose
`cgroup_parent` option and a systemd slice that the host creates once. Every
service limit, every internal memory setting and the proof that the stack fits
the cap are owned by [part 34](34-operating-profile-and-resource-budget.md)
(ADR-0074, ADR-0076, ADR-0078, ADR-0087). Queue scope rules live in [part 26](26-idempotency-locking-and-state-machines.md)
(ADR-0075). This part does not restate them.

The 30 Postgres connections (`max_connections` default 30, range 28 to 32,
inclusive of `superuser_reserved_connections = 2` accounted for inside the 4
`backup` and administration slots: 2 `backup` + 2 superuser administration,
leaving 28 non-superuser slots = `8 + 4 + 12 + 2 + 2`, total 30 matching Part
34's 30-session proof; Gap 250 / ADR-0097) are shared as the connection budget
below states.

| Client | Connections |
|---|---|
| `app` | 8 |
| `worker` | 4 |
| `temporal` (default 6 + visibility 6 databases) | 12 |
| `aegis` | 2 |
| `backup` and administration | 4 |

The split is a default (confirmed by the owner in ADR-0041 and amended by
ADR-0097). Each client has a pool maximum that equals its row, and a Tier 3
test checks that the sum does not exceed the Postgres limit.

Prometheus keeps metrics for the setting `metrics.retention_days` (default 15
days) and at most the size `metrics.retention_size_gb` (default 2 GB on disk),
and the oldest data goes first when either limit is reached (confirmed by the
owner in ADR-0041). Dedicated `loki` logs enforce time-based compactor retention
via `logs.retention_days` (part 14) plus `operations`-driven rate shedding and
compactor API cleanup at soft disk cap `logs.retention_size_gb` (default 4 GB,
Gap 249 / ADR-0097); dedicated `tempo` traces keep `traces.retention_days`
(default 14 days) with `operations` volume shedding at `traces.retention_size_gb`
(default 2 GB on disk) (ADR-0093, ADR-0097).

### Data engine, Linux host, and network hardening (ADR-0096, ADR-0097)

* **PostgreSQL local WAL spool, `backup` archiver/shipper, and archive circuit
  breaker (Gap 147 / #51, Gap 240 / ADR-0097, ADR-0101):** Because `postgres`
  stays strictly on `internal: true` with zero outbound route, `archive_command`
  writes WAL segments strictly to a shared local `{DATA_ROOT}/wal-spool` volume
  capped at `postgres.wal.max_local_gb` (default 8 GB), and the `backup`
  container archives spooled segments every 1 to 2 minutes to the configured
  repository (`{DATA_ROOT}/backups/pgbackrest` in initial Dell-only `local`
  mode per `ADR-0101`, or `{BACKUP_HOST}` over SSH in `remote` mode). Crossing
  the cap trips the archive circuit breaker, pauses non-critical batch writes,
  and fires a P1 alert; if unarchived WAL segments are ever discarded to
  preserve `{DATA_ROOT}` headroom above `storage.free_hard_pct`, `operations`
  marks the PITR chain broken and triggers an automatic forced full backup as
  soon as the configured backup repository and `{DATA_ROOT}` headroom recover.
  PostgreSQL initializes with `data_checksums = on` (Gap 152 / #56), `PGDATA`
  uses `0750` group read permissions so `backup` (`cap_drop: [ALL]`) reads
  cleanly without `EACCES`, and `pgBackRest` verifies page checksums during
  weekly backups.
* **OpenSearch single-node green health, Faiss circuit breaker, & watermark
  alignment (Gaps 154–155, Gap 251 / ADR-0097):** All single-node index
  templates set `number_of_replicas: 0`, `dynamic: strict`, and
  `bootstrap.memory_lock: false` (safe with container swap disabled under
  `cap_drop: [ALL]`). Faiss native memory is bounded by
  `opensearch.knn.circuit_breaker_mb` (default 256 MB, `knn.memory.circuit_breaker.limit`),
  and `ADR-0052` learned-sparse queries configure
  `opensearch.bool.max_clause_count` (default 4096) with top-K sparse term
  pruning so multi-sentence queries never fail with `400 TooManyClauses`.
  OpenSearch disk watermarks align with `storage.free_hard_pct`:
  `opensearch.watermark.low_pct` (default 80 percent),
  `opensearch.watermark.high_pct` (default 92 percent), and
  `opensearch.watermark.flood_stage_pct` (default 97 percent), with automatic
  `read_only_allow_delete` recovery in Runbook 6. Disk capacity budgets 3x
  OpenSearch vector index size (live + blue/green + local `fs` snapshot staging
  before `backup` archives to `{DATA_ROOT}/backups/pgbackrest` in `local` mode
  per `ADR-0101` or `{BACKUP_HOST}` in `remote` mode, Gap 240).
* **Kafka 4.x KRaft retention and power-loss fsync (Gap 156 / #60):** Kafka
  enforces `kafka.log.retention_hours` (default 168 hours, covering a long
  weekend while `aegis` is stopped) and `kafka.log.retention_bytes_gb` (default
  4 GB) with explicit single-node KRaft fsync flush guarantees so acknowledged
  outbox events cannot vanish on sudden power loss.
* **Unmounted `{DATA_ROOT}` boot-drive guard & host hardening (Gaps 161, 163–168,
  170–171 / #65, #67–#72, #74–#75):**
  * `docker.service` requires `RequiresMountsFor={DATA_ROOT}` and the underlying
    empty mount directory is marked immutable (`chattr +i`) so Docker can never
    write to the OS boot SSD if `{DATA_ROOT}` fails to unlock/mount at boot.
  * `docker.service` orders after `time-sync.target` with `chrony-wait` bounded
    to a `60`-second timeout plus an RTC sanity check and degraded-clock
    incident flag (preventing offline boot hangs after a power outage while
    protecting OAuth `iat/exp`, TLS, and Ed25519 replay windows; Gap 254 /
    ADR-0097).
  * Docker Engine `daemon.json` configures `json-file` log rotation with
    `docker.log.max_size_mb` (default 50 MB) and `docker.log.max_files` (default
    3 files). Weekly maintenance also runs `docker builder prune`, Dagger
    BuildKit GC (`buildkitd.toml`), and label-scoped `docker volume prune` so
    BuildKit and Testcontainers caches never fill `{DATA_ROOT}` (Gap 254).
  * `{DATA_ROOT}` mounts with `noatime`, enables weekly `fstrim.timer`, tracks
    NVMe/SATA Total Bytes Written (TBW) write-wear budget alongside SMART health
    (part 14, alerting whenever cumulative wear or heavy-run write amplification
    approaches the drive endurance budget; Gap 164 / #68), disables disk swap
    (`/swap.img` `swapoff`) while permitting a host-only `1 to 2 GB` `zram`
    safety buffer for Ubuntu and coding agents (`meanders.slice` stays strictly
    `MemorySwapMax=0`, Gap 254 / ADR-0097), disables surprise `02:00`
    `unattended-upgrades` reboots (gating OS reboots through maintenance
    notices), and monitors filesystem inode utilization against
    `storage.inode_warn_pct` (default 80 percent) alongside gigabyte free space.
  * Quiet-hours windows (`scheduler.quiet_hours_start`, `scheduler.quiet_hours_end`)
    handle Daylight Saving Time (DST) transitions explicitly via fixed UTC
    elapsed duration matching the configured start-to-end span rather than
    local wall-clock jumps so spring-forward never truncates a heavy window and
    fall-back never triggers a double transition.
* **Container hardening, zero-internet `internal: true` network, and backup
  safety (Gaps 174–175, 185, 188–189 / #78–#79, #89, #92–#93):**
  * All services run with `cap_drop: [ALL]`, `read_only: true` root filesystem
    (with explicit tmpfs/bind mounts), `no-new-privileges: true`, default
    seccomp profile, and `pids_limit`.
  * Backend, AI, database, and observability services (`postgres`, `opensearch`,
    `kafka`, `temporal`, `llm-embed`, `llm-rerank`, `onnx`, `opa`, `prometheus`,
    `grafana`, `otel-collector`, `loki`, `tempo`, `aegis`) attach strictly to an
    `internal: true` Docker network with zero direct internet route; outbound
    connectors and `aegis` GitHub/advisory sync route through a host-level
    allowlist egress proxy (outside the 16-service container budget, enforced
    with `nftables`) that blocks all RFC-1918 home-LAN targets (Gap 253 /
    ADR-0097).
  * Stack startup uses `meanders-ctl compose up` (decrypting SOPS/age secrets
    into memory-backed tmpfs mounts before starting containers), `operations`
    manages the local private CA and auto-renews short-lived TLS leaf
    certificates with Spring Boot `SslBundle` hot reload, and Windows
    `mcp-remote` clients trust the private root CA via `NODE_EXTRA_CA_CERTS`
    (Gap 185, Gap 253).
  * Under `ADR-0101`, initial Release 1 deployments default to local Dell-only
    backup mode writing encrypted `pgBackRest` archives to
    `{DATA_ROOT}/backups/pgbackrest` (`0750` restricted backup group ownership)
    via `{DATA_ROOT}/config/pgbackrest/pgbackrest.conf` with `expire-auto=n`,
    `repo1-retention-full-type=count`, and `repo1-retention-full=4` (never
    literal `chattr +a`, which would block atomic `backup.info` updates; old
    local backups are pruned only via owner-authorized privileged host
    execution of `pgbackrest expire` per Runbook 6) and provisioning
    `{DATA_ROOT}/offline-cache/{images,sigstore-tuf,manifests}` (`0750`, Gaps
    174, 177, 240). When `{BACKUP_HOST}` is attached (`remote` mode),
    `{BACKUP_HOST}` restricts the Dell's isolated Ed25519 SSH key
    (`{DATA_ROOT}/backups/ssh/`, `0700`/`0600`) via a forced-command wrapper
    inspecting `$SSH_ORIGINAL_COMMAND` (allowing `pgbackrest` remote protocol
    commands while rejecting `expire` and `stanza-delete`) with `expire-auto=n`
    (`{BACKUP_HOST}` performs retention pruning locally so a Dell-side error
    cannot wipe remote history, Gap 240), and supports periodic `age`-encrypted
    off-site / rotated offline third copies (3-2-1 rule) preserving 16+ month
    historical Search Console data.
* **Apache AGE vs PostgreSQL CVE decoupling (Gap 224 / #128):** A custom image
  rebuild pipeline builds Apache AGE against each pinned PostgreSQL 19 minor
  security release; if AGE lags an urgent PostgreSQL CVE fix, the verified
  cutover trigger switches `knowledge` cleanly to Part 6/32's relational +
  JGraphT fallback so security patching is never delayed.

A Tier 3 memory test measures real use under load (part 34). The owner can
change limits in host settings within the floors that M1.8 enforces, and part 34
states the proof that any change must keep. The 16 GB Dell leaves the rest for
the host and the page cache.

### Scheduler

* **Admission.** Each job states a memory estimate. In the day state, the
  resource scheduler (M1.8 and `FairScheduler`) admits an extra-container job
  only when the parent cgroup's current use plus the estimate stays under the
  cap minus `scheduler.admission_headroom_pct` (part 34). In the heavy window
  and weekend test-stage states, the fixed limits of part 34 govern directly.
  It reads container memory, not process memory (ADR-0023).
* **Classes.** The five classes and shares of part 22 item 4 apply, each with a
  positive floor.
* **Exclusion groups.** A build, a weekend test stage (ADR-0079), and a backup
  restore drill never run together. A group is a setting.
* **Windows.** Heavy classes run in quiet hours that the owner sets. The quiet
  hours are the host settings `scheduler.quiet_hours_start` (default 01:00) and
  `scheduler.quiet_hours_end` (default 06:00) in the site time
  zone, local night (confirmed by the owner in ADR-0041). A window may cross midnight. A job
  that does not fit waits and the dashboard says why.
* **OOM safety.** Containers have `oom_kill_disable` off, so the kernel ends the
  one container that exceeds its limit and not the host. The scheduler marks
  the job as failed with a retry class (part 22 item 3).

### Storage and drives (gaps 23 to 28)

**Placement rules.**

| Data type | Where | Reason |
|---|---|---|
| Operating system, Docker program files | OS drive | Required |
| Docker data root, volumes, images | Second SSD (`{DATA_ROOT}/docker`) | ADR-0013 |
| PostgreSQL data and write-ahead log | Second SSD | Large, heavy writes |
| OpenSearch indexes | Second SSD | Large |
| Kafka logs | Second SSD | Large |
| Models | Second SSD | Large |
| Build caches, package stores, runner workspace, temp | Second SSD | ADR-0013 |
| Backups, cold-tier history and the git mirror | The second machine, `{BACKUP_HOST}` (ADR-0013, ADR-0034), or local `{DATA_ROOT}/backups/pgbackrest` on the Dell for initial deployment (ADR-0101) | Off-host when `{BACKUP_HOST}` is online; isolated `0750` repo with `expire-auto=n` in local mode |
| Offline image and Sigstore root cache | Second SSD (`{DATA_ROOT}/offline-cache/{images,sigstore-tuf,manifests}`) | Offline recovery (Gaps 174, 177, 240) |
| Encrypted settings and keys | Second SSD, plus an offline copy kept by the owner | Recovery |

Docker's data root is set to a folder on the second SSD in the daemon
configuration. No host path appears in the Compose file. It reads
`{DATA_ROOT}` from the environment, so a move needs one value to change.

**Drive identity (gap 24).** A drive is identified by its filesystem UUID, not
by `/dev/sdX`. The storage module records the UUID of each configured drive.
At start-up, and every five minutes, it checks that the mount at each
`{DATA_ROOT}` path has the recorded UUID. A mismatch stops writes to that
path and raises a critical incident.

**Failure and full disk (gap 25).**

* Free space is checked every minute. Below the warning level
  (`storage.free_warn_pct`, default 20 percent free) the dashboard warns. Below
  the stop level (`storage.free_stop_pct`, default 8 percent)
  the scheduler pauses new heavy jobs. Below the hard level
  (`storage.free_hard_pct`, default 3 percent) services that write go read-only and jobs pause at their next
  checkpoint.
* Postgres has its write-ahead log on the same drive, so the hard level is set
  to leave room for the log to flush.
* A job writes through temporary files and renames on success, so a full disk
  never leaves a half-written file as the final result. Resuming reads the
  checkpoint.

**Move wizard (gap 26).** The dashboard moves a data type from one drive to
another in resumable steps: copy, verify checksums, switch the mount setting
during a short stop, and verify again. The old copy stays until the owner
confirms. Each step is recorded, and a failed step can restart.

**Encryption (gap 27).** Backups are encrypted before they leave the Dell
(pgBackRest encryption, and encrypted archives for other data). The settings
file is encrypted with SOPS and age. The second SSD is encrypted at rest if the Dell
can unlock it at boot without the owner (ADR-0029). If it cannot, the drive
stays unencrypted and the encrypted backups and settings file remain the
protection. The question whether to encrypt the second SSD is closed (part 18, row G).
The dashboard records which case applies.

**Free-space alerts and backup separation (gap 28).** In `remote` mode, the
storage module refuses a backup target whose filesystem UUID equals the data
drive's. In owner-approved Dell-only `local` mode (`ADR-0101`), the storage
module accepts `{DATA_ROOT}/backups/pgbackrest` on the data drive while
displaying a dashboard reminder that off-host redundancy is not yet active. In
both modes, the backup-target interface has an acceptance test that writes,
reads back and verifies a sample before a target is accepted (ADR-0013).

### Backups and where they run

Backups run in a separate `backup` container that is not part of the data path.
It runs pgBackRest for Postgres with point-in-time recovery (part 14) and
archives OpenSearch snapshots, Kafka offsets that matter, the settings and the
registry. It targets either `{DATA_ROOT}/backups/pgbackrest` in initial Dell-only `local`
mode (`ADR-0101`) or `{BACKUP_HOST}` over SSH in `remote` mode, mounts
`{DATA_ROOT}/wal-spool` read-write (to prune archived WAL segments), and mounts
`PGDATA` (with `0750` group read permissions) and OpenSearch data volumes
read-only.
The `archive_command` writes WAL segments to the shared local
`{DATA_ROOT}/wal-spool` volume inside `postgres`'s `internal: true` network, and
the `backup` container archives spooled segments and scheduled backups to the
configured repository (`local` `{DATA_ROOT}/backups/pgbackrest` or `remote`
`{BACKUP_HOST}` over SSH) using `expire-auto=n` in
`{DATA_ROOT}/config/pgbackrest/pgbackrest.conf` (Gap 240 / ADR-0097 /
ADR-0101). The local archive spool step is the only backup step in the data
path.
It is a job-like container: the scheduler admits it with a memory estimate of
0.5 GB, and it is not part of the always-on total.
OpenSearch can be rebuilt from Postgres except for vectors, so vector
snapshots are included (ADR-0009).

### Image build tool

The application image is built with the Gradle build and the Spring Boot
`bootBuildImage` task using Cloud Native Buildpacks, which needs no
Dockerfile and no Docker-in-Docker on the runner beyond the Docker socket
that the runner profile already needs. Reproducibility comes from three
rules: dependencies are locked, base images are pinned by digest, and the build
writes the image digest into the release record. The decision is in ADR-0026.
The vendor build of Java 25 is part of the buildpack configuration, and part 16
chooses it.

### Image distribution and start-up

A move to another PC builds the application image from the repository there
with the same command and the pinned base images, or loads an image archive
exported from the old host. There is no public registry (ADR-0027). The
ahead-of-time cache and class-data archive are created in the same build step as
the image, and a Tier 3 start-up benchmark checks that they are used. If the
buildpack cannot create them, the build falls back to Jib, the fallback that
ADR-0026 names.

### Capacity forecasts

The dashboard shows capacity and drain estimates as part 22 item 8 specifies,
based on weighted work units and measured service times.

### Health checks

* `app` and `worker` expose Actuator liveness and readiness probes.
  Readiness fails while migrations run or a dependency is down.
* `postgres` uses `pg_isready`. `opensearch` uses cluster health at `green`
  (single-node templates set `number_of_replicas: 0`, Gap 154 / #58). `kafka`
  uses a broker API check. `temporal` uses its health endpoint. `loki` and
  `tempo` use `/ready` (ADR-0093). The model servers use their `/health` endpoint.
* Compose `depends_on` waits for `service_healthy`. Each check has an
  interval, a timeout and a start period that are settings.
* A failing check marks the stack degraded on the dashboard. It never restarts
  a stateful service in a loop. Restart policy is `on-failure` with a maximum attempt count.

### Network layout

* An `internal: true` zero-egress Compose network holds backend, database, AI,
  and observability services, while outbound connectors and `aegis` GitHub sync
  reach external APIs only through a host-level allowlist egress proxy
  (enforced with `nftables` blocking RFC-1918 home-LAN targets, Gap 189 / #93,
  Gap 253 / ADR-0097). In production only `app`
  publishes a port, bound to the Dell's home-network address and to 127.0.0.1
  (the Google connection of part 5 redirects to localhost), with TLS (part 13).
  The only other published port is the password-protected test forum in the
  `testing` profile, reachable from the home network.
* The MCP endpoint and the dashboard share the application port and use
  different paths, both behind Spring Security.
* The XenForo bridge needs no inbound path from the internet (ADR-0004). The
  add-on is reached only by outbound calls from the Dell. Meanders pushes
  signed suggestion batches to the add-on and pulls decisions and health from
  it over HTTPS, as part 10 specifies.
* A worker on another machine reaches `app` only through the same TLS port
  with a client certificate.

### CI runner profile

* The runner runs as a container in the `ci` profile, off by default and
  started for the length of a pipeline.
* **Docker access (Gap 236 / ADR-0097).** Testcontainers needs a Docker daemon
  without privileged DinD (`cap_drop: [ALL]`) or mounting the production host
  socket. A dedicated rootless CI Docker daemon runs on the host under
  `user-<ci-uid>.slice` with its data root on `{DATA_ROOT}`; whenever CI runs,
  systemd dynamically reduces `meanders.slice` `MemoryMax` by the active CI
  slice ceiling (`resources.day_job_ceiling_gb` or
  `resources.test_stage_ceiling_gb`, part 34) so both top-level slices always
  sum to at most `resources.cap_gb` (part 34).
* The workspace and caches are on the second SSD. A build check fails if any
  path resolves to the OS drive (brief).
* Test containers carry the labels that ADR-0011 uses, and seven-day pruning
  removes only those.
* A pipeline run holds an exclusion group slot, so two builds do not run together.

### AWS CodeBuild in Ireland (eu-west-1) and Dell overflow (ADR-0107)

All GCP Compute Engine and Spot VM cloud resources, `gcloud` CLI binaries, and
host reaper timers are permanently removed (`ADR-0107`, fully superseding
`ADR-0102` and the GCP/Spot sections of `ADR-0104` and `ADR-0105`). For Tier 3
enterprise CI/CD, multi-worker sprints, promoted heavy test suites (`> 3m` on
Dell), release builds, Dell-busy overflow, and ongoing post-v1 (`v2`–`v4`)
development while live Meanders occupies `resources.cap_gb`
([part 34](34-operating-profile-and-resource-budget.md)), Meanders runs
serverless **AWS CodeBuild** in Ireland (`eu-west-1`).

An operator or automated gate (`tools/ci/run-codebuild-gate.sh`) uses the
official standalone **AWS CLI v2** binary strictly as a host-side tool under
`/srv/data/meanders/tools/aws-cli` (narrow Rule 4 exception in `ADR-0107`, with
AWS configuration and caches on `/srv/data` outside the repository per
`ADR-0013` and `ADR-0019`), paired with the standalone Go binary `s5cmd` inside
CodeBuild containers. Repository code, scripts, Dockerfiles, containers, and
pipelines remain **100% Python-free**.

Native enterprise CI/CD lives inside the canonical 8-directory layout
(`ADR-0088`, part 25): `tools/ci/buildspec.yml` defines the CodeBuild phases,
`tools/ci/aws-codebuild-stack.yml` defines the CloudFormation IaC stack in
`eu-west-1` (CodeBuild projects, IAM least-privilege roles, `{CODEBUILD_BUCKET}`
S3 cache and artifact bucket, `{ECR_REGISTRY}` pull-through cache and pre-baked
toolchain repo, JUnit/JaCoCo Report Groups, CloudWatch Logs retention, and AWS
Budgets 95% IAM deny action), and `tools/ci/Dockerfile.codebuild` builds the
pre-baked toolchain image. Because the repository uses Git SHA-256 (`64`-char
hexadecimal object IDs), which AWS CodeBuild's `Source.Type: GITHUB` and
CodeBuild GitHub webhooks do not support (`HTTP 400 Invalid after state ID
specified` on webhook delivery and SHA-1 repo initialization in
`DOWNLOAD_SOURCE`), both `MainProject` and `DocsProject` use
`Source.Type: NO_SOURCE` with a minimal fail-closed inline `Source.BuildSpec`
(omitting `Location`, `ReportBuildStatus`, `GitCloneDepth`, `Auth`, and
`Triggers`) and expose `MEANDERS_REPO_URL` derived from `GitHubRepoSlug`.
Inside each container, `git` (`2.47+`, SHA-256 capable) validates
`MEANDERS_REPO_URL` against
`^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(\.git)?$` (allowing
`file://` strictly in local test harnesses), validates `MEANDERS_COMMIT_SHA`
and any non-empty `MEANDERS_PREV_SHA` strictly against `^[0-9a-f]{64}$`
fail-closed, and bootstraps in place inside `$CODEBUILD_SRC_DIR`
(`git init --object-format=sha256`, `git remote add origin --`, `git fetch`,
`git checkout --force --detach`) so pre-restored Layer 2 `.meanders-cache/`
and `.meanders-reports/` directories are preserved on warm-cache runs.
CloudFormation supports an optional `GitHubOidcProviderArn` parameter
(creating `AWS::IAM::OIDCProvider` only when unset and reusing an existing
account provider ARN when provided to avoid `EntityAlreadyExists`) and an
optional `GitHubOidcSubPrefix` parameter (`Default: ''`, `AllowedPattern`
accepting empty or `repo:<owner>[@<id>]/<repo>[@<id>]`, condition
`HasCustomOidcSubPrefix`) so repositories with GitHub's
`use_immutable_subject: true` (emitting `repo:<owner>@<owner-id>/<repo>@<repo-id>`)
configure immutable OIDC subjects at deploy time without hardcoding numeric
GitHub IDs in the repository. `CodeBuildTriggerRole` retains account-root
`sts:AssumeRole` for Dell alongside GitHub OIDC
`sts:AssumeRoleWithWebIdentity` (`token.actions.githubusercontent.com`,
`StringEquals` on `aud = sts.amazonaws.com` and `StringLike` on `sub` matching
`${GitHubOidcSubPrefix}:ref:refs/heads/main` and
`${GitHubOidcSubPrefix}:ref:refs/tags/v*` when `HasCustomOidcSubPrefix` is
true, or `repo:${GitHubRepoSlug}:ref:refs/heads/main` and
`repo:${GitHubRepoSlug}:ref:refs/tags/v*` by default, zero static AWS keys in
GitHub Secrets) and remains bound to `BudgetDenyAction`. Push-triggered runs are
dispatched by GitHub Actions (`.github/workflows/codebuild-ci.yml`), which
routes docs-only pushes to `BUILD_LAMBDA_10GB` (`start-build`) and defaults
non-docs code/tag pushes to a single `BUILD_GENERAL1_2XLARGE` container
(`start-build`) via `--buildspec-override` and `MEANDERS_COMMIT_SHA`,
`MEANDERS_PREV_SHA`, and `MEANDERS_HEAD_REF` environment overrides. This
respects AWS's new-account single-concurrent-build quota and avoids redundant
dual-container runs on normal pushes. The workflow switches to
`start-build-batch` only when repository variable `AWS_CODEBUILD_BATCH_ENABLED`
is explicitly `'true'` and either the diff touches more than
`codebuild.shard.max_modules_per_build` distinct modules (`backend/<mod>`,
`frontend`, `xenforo`, `pipeline`, `tools`, overridable via
`AWS_CODEBUILD_MAX_MODS`) or `HEAD_REF` is a release tag (`refs/tags/v*`).
Every non-docs dispatch cross-cancels superseded `IN_PROGRESS` builds and build
batches on `MainProject` (while docs-only Lambda runs cancel builds only),
polls CodeBuild to terminal state (failing unless `SUCCEEDED`), and stops its
active build or batch on cancellation or poll failure
(`(cancelled() || failure()) && steps.poll.outputs.done != '1'`). On
`BUILD_LAMBDA_10GB`, where `/dev/fd` is absent,
`tools/hooks/readiness/*.sh` avoids bash process substitutions (`< <(...)`) and
reads NUL-delimited `git` output via a temp-file helper (`read_nul_cmd`) under
`${TMPDIR:-/srv/data/meanders/tmp}` (never `/tmp`, removing temp files
immediately after `mapfile`). On `BUILD_GENERAL1_2XLARGE`, `Dockerfile.codebuild`
and `buildspec.yml` (`pre_build`) symlink `/opt/meanders/bin/lefthook` to
`/srv/data/meanders/tools/node_modules/.bin/lefthook`, symlink
`/opt/meanders/bin` to `/srv/data/meanders/tools/bin` and
`/opt/meanders/tier1` to `/srv/data/meanders/tools/tier1` (when present and
the target path does not already exist, so `lefthook.yml` Tier-1 tool defaults
resolve even after `clean-env.sh` clears `MEANDERS_TIER1_BIN` and
`MEANDERS_TOOLS_ROOT` inside `test-readiness-e2e.sh`), and provision a
non-root `meanders` user so the `shell` stack (`run-all.sh`, `mutate-hooks.sh`,
`mutate-codebuild-gate.sh`) runs non-root (preserving `chmod 000` `EACCES`
permission tests), while `test-codebuild-sha256-oidc.sh` runs its local
`file://` bootstrap fixtures with `env -u CODEBUILD_BUILD_ID` (retaining the
explicit cloud-env negative test). Both `buildspec.yml` (Accelerator 2
`refs/tags/v*` zero-cache sweep) and `run-codebuild-gate.sh` (Accelerator 5
`cancel_superseded` matching `MEANDERS_HEAD_REF` in build environment
variables, falling back to `.sourceVersion`) use `MEANDERS_HEAD_REF`. When
evaluating build failures, `run-codebuild-gate.sh` (`download_and_prune`) marks
`STALL_TIMEOUT` only when a stall artifact (`stall-killed`, `stall-dump.txt`,
`stall.log`) exists, or else authoritatively from `build-summary.json`
(`.error_code == "STALL_TIMEOUT"`, never grepping raw `POST_BUILD` phase error
echoes when `build-summary.json` is present), or else from `FAIL_DETAIL`
(filtering empty phase context messages via `select(length > 0)`) only when
`FAIL_DETAIL` does not contain `Error while executing command:`. The Dell
host invokes `tools/ci/run-codebuild-gate.sh` directly using
`--buildspec-override` (local `tools/ci/buildspec.yml` or
`tools/ci/buildspec-docs.yml`) plus `--environment-variables-override` for
`MEANDERS_COMMIT_SHA`, `MEANDERS_PREV_SHA`, and `MEANDERS_HEAD_REF` (never
`--source-version`, which AWS rejects on `NO_SOURCE`). The Dell self-hosted
runner serves strictly as the offline fallback when
`codebuild.cost.hard_cutoff_eur` triggers.

| Host / Compute Tier | Permanent workload placement (`v1` build and `v2`–`v4` development) |
|---|---|
| **Dell host (always local)** | Tier 1 pre-commit/docs/readiness (`~3`–`10s`), cached `clean check` (`~0.6s`), tiny `< 30s` checks (bypassing `dell-heavy-test.lock`), Meta Infer `Pulse` + `RacerD` (`~25s`), review receipts, `vitest`, scoped `mutate-hooks.sh` (`<= 3m`), and `<= 3m` single changed-module `check + chaosTest + scoped PITest` (`~40`–`120s`, `pitestThreads`/`testForks` capped at `16` on `< 32 GiB` hosts); medium `30s–180s` local suites check `MEANDERS_DELL_HEAVY_LOCK_HELD=1` / inherited FD before `flock -n` on `/srv/data/meanders/locks/dell-heavy-test.lock` and overflow immediately to AWS CodeBuild if busy below `codebuild.cost.hard_cutoff_eur` (Gradle daemons stopped after Dell runs) |
| **Dell host (offline fallback only when `codebuild.cost.hard_cutoff_eur` triggers)** | Offline fallback for promoted heavy suites (`stryker --concurrency 2`, `Testcontainers`, full `mutate-hooks.sh`, multi-module `PITest`, `Infection`, `Playwright`, `Jazzer`, `Gatling`) sharded into per-target/per-module blocks within `gates.block.hard_cap_seconds` (part 15) and serialized under `flock /srv/data/meanders/locks/dell-heavy-test.lock` inside Tier 3's 45-minute fallback window so parallel coding, doc, and review subagents never OOM the Dell |
| **Dell-only (never cloud)** | Hardware and cgroup memory-budget proofs (`B1-19`, `B4-27`), Runbooks 1–12 backup and UPS drills, and any task touching encrypted real-site secrets (`ADR-0019`) |
| **AWS CodeBuild Linux Lambda (`eu-west-1`, `BUILD_LAMBDA_10GB`, per-second billing)** | Docs-only GitHub pushes (`docs/**`, `AGENTS.md`, `CLAUDE.md`, `CODEX.md`, `README.md`) running `markdownlint`, `vale`, `lychee`, `check-readiness.sh`, and `gitleaks` at minimal per-second cost |
| **AWS CodeBuild `BUILD_GENERAL1_2XLARGE` (`eu-west-1`, `72 vCPUs`, `144 GiB RAM`, `824 GB NVMe SSD`, `€0/hr` idle)** | Every code, hook, `pipeline/`, `compose/`, and release push; Dell-busy `flock -n` overflow; permanent home for every test type exceeding `<= 3m` on Dell (`StrykerJS`, multi-module or full-backend `PITest`, full `mutate-hooks.sh`, `Infection` PHP mutation, `Testcontainers`, `Playwright`, `Jazzer`, `Gatling`); concurrent `S1`–`S6` shard groups with zero sequential waves; and post-v1 runs while live Meanders occupies `resources.cap_gb` |

1. **All eight speed and enterprise accelerators (`ADR-0107`):**
   * **Accelerator 1 (True multi-suite parallelism + dynamic `100%` CPU /
     `85–90%` RAM sizing):** Inside `BUILD_GENERAL1_2XLARGE`, a runtime sizing
     script reads `nproc` (`72`) and `/proc/meminfo` (`144 GiB`) and allocates
     `100%` CPU and `85–90%` RAM (keeping `10–15%` OS/Docker headroom): Java
     JUnit 5 `9 × 8 = 72` concurrent threads (`chaosTest` and stateful suites
     protected with `@Execution(SAME_THREAD)`), `pitestThreads = 72`, StrykerJS
     `--concurrency 48..64`, Vitest / Infection / `mutate-hooks.sh` at `72`
     workers, and Playwright at `32..48` workers. Backend, Frontend/Pipeline,
     Shell, and Meta Infer suites execute concurrently inside the container
     while diff detection skips untouched stacks.
   * **Accelerator 2 (Incremental mutation testing cached in S3):**
     `.pitest-history` and StrykerJS `--incremental` state persist in
     `{CODEBUILD_BUCKET}` in `eu-west-1` for routine commits, while release
     tags and weekend sweeps run full zero-cache mutation verification.
   * **Accelerator 3 (Shared `eu-west-1` S3 Gradle remote build cache):**
     CodeBuild and the Dell host share a remote Gradle build cache in
     `{CODEBUILD_BUCKET}`.
   * **Accelerator 4 (Amazon ECR pull-through cache for Testcontainers):**
     Testcontainers base images (`PostgreSQL 19`, `OpenSearch`, `Kafka`,
     `Valkey`) pull through `{ECR_REGISTRY}` in `eu-west-1`.
   * **Accelerator 5 (Auto-cancel superseded builds):** Rapid commits stop
     outdated in-flight builds automatically via `aws codebuild stop-build`.
   * **Accelerator 6 (CodeBuild native Report Groups):** JUnit XML and JaCoCo
     XML reports publish to native CodeBuild Report Groups for trend history,
     slowest-test visibility, and flake tracking.
   * **Accelerator 7 (Dynamic test splitting via `codebuild-tests-run` +
     `batch.build-fanout` / `build-list`):** Whenever a build crosses
     `gates.block.target_seconds` (part 15) or exceeds
     `codebuild.shard.max_modules_per_build` (default `3`, range `1 to 6`
     modules), CodeBuild automatically shards across parallel `2XLARGE`
     containers with zero sequential waves and `batch.fast-fail: false`.
   * **Accelerator 8 (Per-second Lambda compute for docs-only pushes):**
     Docs-only commits route to `BUILD_LAMBDA_10GB` billed per second.
2. **Three-layer always-warm caching (`eu-west-1`):**
   * **Layer 1 (Pre-baked Amazon ECR toolchain image):**
     `tools/ci/Dockerfile.codebuild` pre-bakes Amazon Corretto 25, Node 24,
     `pnpm`, PHP / Composer / Infection, Meta Infer `v1.3.0`, Playwright
     Chromium, `lefthook`, `vale`, `markdownlint`, `lychee`, `gitleaks`, `jq`,
     and `s5cmd` in `{ECR_REGISTRY}`.
   * **Layer 2 (CodeBuild native `S3` cache + `824 GB` local NVMe scratch):**
     AWS CodeBuild does not support `Cache.Type: LOCAL` on `LINUX_CONTAINER`
     with `BUILD_GENERAL1_2XLARGE`, so `MainProject` sets `Cache.Type: S3` at
     `{CODEBUILD_BUCKET}/caches/cb-native` (inheriting the `caches/` lifecycle
     expiry at `codebuild.artifact_retention_days`) paired with the `824 GB`
     local NVMe SSD for fast ephemeral workspace scratch.
   * **Layer 3 (Parallel `s5cmd` + Gradle S3 fallback cache):** Syncs warm
     caches with `{CODEBUILD_BUCKET}` via `s5cmd` with S3 lifecycle expiry set
     to `codebuild.artifact_retention_days` (default `7`, range `1 to 30`
     days).
3. **Two-layer timeout, 5-minute stall killer, immediate stop, full defect capture, and zero idle cost:**
   * **Layer 1 (Global test-execution SLA, part 15):**
     `gates.block.target_seconds` (part 15) emits a warning and auto-split
     recommendation; `gates.block.hard_cap_seconds` (part 15) marks a
     `BLOCK_BUDGET_EXCEEDED` SLA gate failure. CodeBuild lets the build finish
     cleanly so warm S3 caches and Report Group artifacts save, then marks the
     SLA gate failed and fires all four reporting sinks. This SLA governs
     **test execution only**, never mandatory core reviews, domain reviews,
     coding, thinking, or documentation (which use liveness-only watchdogs
     `process.reviews_watchdog_seconds` and
     `process.subagent_watchdog_seconds`, part 17). Dell's `<= 3m` (`180s`)
     local-vs-cloud placement rule still promotes `> 3m` test types permanently
     off Dell to CodeBuild.
   * **Layer 2 (AWS CodeBuild hard safety kill-switch):**
     `codebuild.kill_timeout_minutes` (default `45`, range `15 to 60` minutes,
     mapped to CodeBuild `timeoutInMinutes`) acts as a hard cloud safety cap
     distinct from the global test-execution SLA (`gates.block.*`, part 15).
   * **Hung-build stall killer (`codebuild.stall_kill_minutes`, default `5`,
     range `2 to 15` minutes):** Per-test timeouts plus a build-container
     no-output/no-progress stall watchdog kill genuinely hung or deadlocked
     test processes after `codebuild.stall_kill_minutes`, dump thread/stack
     diagnostics, report to all four sinks, and stop the CodeBuild container
     immediately so a hung build never burns `45` minutes of `2XLARGE` compute.
   * **Immediate stop when results are in:** Succeeded and finished builds stop
     all background daemons (including `./gradlew --stop`) and exit the instant
     results and caches upload, so AWS CodeBuild stops billing immediately (for
     example, a 2-minute warm run bills 2 minutes, never 15, 30, or 45
     minutes).
   * **Full defect-capture mode (never abort on first error, test failure, or
     surviving mutant):** Builds run with `batch.fast-fail: false`, Gradle
     `--continue`, full-run mutation testing (PITest, StrykerJS, Infection,
     `mutate-hooks.sh`, and `mutate-codebuild-gate.sh` run all mutants to
     completion and list every surviving mutant instead of exiting on the first
     survivor), and all parallel stacks (Java, Angular/TS, Shell, Meta Infer,
     PHP) running to completion so every build surfaces every bug, defect, and
     surviving mutant in one pass before exiting non-zero and reporting to all
     four sinks.
   * **Zero idle cost & CLI abort stop:** Serverless billing charges `€0/hour`
     idle with zero stopped VM disks, and `tools/ci/run-codebuild-gate.sh`
     traps `INT`/`TERM`/`EXIT` to call `aws codebuild stop-build` on any active
     build it started.
4. **Dual spend stop (`<= €50/month`):**
   * **Local flock-guarded ledger:**
     `/srv/data/meanders/logs/aws-spend-YYYY-MM.json` tracks estimated monthly
     EUR spend under `flock`. Reaching `codebuild.cost.soft_warn_eur` (default
     `35`, range `10 to 45` EUR/month) emits a warning; reaching
     `codebuild.cost.hard_cutoff_eur` (default `45`, range `15 to 49`
     EUR/month, strictly less than `codebuild.cost.monthly_cap_eur`) stops
     local CodeBuild triggers and switches automatically to Dell offline
     fallback.
   * **AWS Budgets 95% IAM hard deny:** CloudFormation provisions an AWS Budget
     at `codebuild.cost.monthly_cap_eur` (default `50`, range `20 to 100`
     EUR/month) with an automatic **95% threshold IAM action** that attaches a
     policy denying `codebuild:StartBuild*` until the next billing month or
     owner override.
5. **Compact downloads, dual 7-day / 2 GB pruning, and four-sink reporting (`ADR-0019`, `ADR-0100`, `ADR-0107`):**
   * The Dell host downloads only compact JUnit/JaCoCo summaries, failure logs,
     and redacted `status.json` verdicts into
     `/srv/data/meanders/ci-artifacts/<build-id>/` (never full caches or raw
     container blobs).
   * `tools/ci/codebuild-prune.sh` runs on every `run-codebuild-gate.sh`
     invocation **and** via a daily Dell `systemd` timer
     (`meanders-ci-prune.timer`, replacing the removed reaper timer), deleting
     artifacts older than `codebuild.artifact_retention_days` (default `7` days)
     and enforcing an oldest-first size cap of `codebuild.dell_artifact_cap_gb`
     (default `2`, range `1 to 10` GB). S3 bucket lifecycle rules and
     CloudWatch Logs retention in CloudFormation also expire at
     `codebuild.artifact_retention_days`.
   * Zero real AWS account IDs, S3 bucket names, CodeBuild ARNs, real site
     domains, or SOPS secrets may appear in the repository or CodeBuild logs
     (`ADR-0019`, using `{AWS_ACCOUNT_ID}`, `{CODEBUILD_BUCKET}`,
     `{ECR_REGISTRY}`).
   * Any failure, defect, or `BLOCK_BUDGET_EXCEEDED` breach reports atomically
     to (1) live `aegis` (from `B4` onward), (2) the redacted pre-`B4` spool
     (`${MEANDERS_AEGIS_SPOOL_DIR:-/srv/data/meanders/aegis-spool}/defects.jsonl`),
     (3) a redacted deduplicated `[P0]` GitHub issue (`priority:p0`,
     `codebuild` or `dell-ci`, `mandatory-fix`), and (4) `ADR-0100`
     `status.json`.
6. **Automatic `> 3m` Dell-to-CodeBuild test-type promotion and Dell single-heavy-test lock (`/srv/data/meanders/locks/dell-heavy-test.lock`):**
   * Any test type failing to finish in `<= 3m` on Dell (`StrykerJS`,
     multi-module or full-backend `PITest`, full `mutate-hooks.sh`,
     `Infection`, `Testcontainers`, `Playwright`, `Jazzer`, `Gatling`)
     permanently runs on AWS CodeBuild `BUILD_GENERAL1_2XLARGE` without
     touching Dell's lock queue, falling back to Dell only when
     `codebuild.cost.hard_cutoff_eur` trips (sharded into per-target blocks
     within `gates.block.hard_cap_seconds` under blocking `flock` inside Tier
     3's 45-minute Dell fallback window).
   * Tiny `< 30s` checks (`bash -n`, `markdownlint`, small script tests) stay
     on Dell and bypass `dell-heavy-test.lock`. Medium `30s–180s` suites
     (`./gradlew`, `vitest`, scoped `mutate-hooks.sh`, `run-all.sh`, `infer`,
     `dagger`) check the inherited lock FD / `MEANDERS_DELL_HEAVY_LOCK_HELD=1`
     re-entrancy guard **before** `flock -n`: Dell-only tasks (`B1-19`,
     `B4-27`, Runbooks, `ADR-0019` secrets) and cutoff fallback wait on
     blocking `flock`, while non-exempt medium suites run on Dell (`€0`) if
     free or overflow immediately to AWS CodeBuild when busy below
     `codebuild.cost.hard_cutoff_eur`, stopping Gradle daemons after Dell runs.
   * Parallel subagents run code/doc edits and reviews simultaneously with zero
     completion timeout, monitored by liveness-only watchdogs
     (`process.reviews_watchdog_seconds` and
     `process.subagent_watchdog_seconds`, part 17).

#### CodeBuild test cases (Given/When/Then)

1. **Given** a code push to `main` touching `backend/` and `frontend/`, **when**
   GitHub Actions OIDC (or Dell `tools/ci/run-codebuild-gate.sh`) triggers
   `tools/ci/buildspec.yml` via `NO_SOURCE` `--buildspec-override` and
   `MEANDERS_COMMIT_SHA` / `MEANDERS_PREV_SHA` / `MEANDERS_HEAD_REF` on
   `BUILD_GENERAL1_2XLARGE` in `eu-west-1`, **then** container `git 2.47+`
   bootstraps the Git SHA-256 repository in place preserving warm
   `.meanders-cache/`, the runtime sizing script reads `72` CPUs and `144 GiB`
   RAM, allocates `100%` CPU / `85–90%` RAM (Java JUnit `9×8=72`,
   `pitestThreads=72`, Stryker `--concurrency 48..64`, Vitest/Infection/shell
   `72`, Playwright `32..48`), runs changed stacks in parallel while skipping
   untouched stacks, pulls Testcontainers via `{ECR_REGISTRY}`, uses warm Layer
   1–3 caches and S3 incremental mutation + Gradle remote cache, publishes
   JUnit/JaCoCo Report Groups, and polls to terminal status to report workflow
   check status back to GitHub (`REQ-04-080`, `REQ-04-081`).
2. **Given** a docs-only push touching `docs/spec/*.md`, **when** GitHub
   Actions OIDC (or Dell `run-codebuild-gate.sh --docs-only`) triggers
   CodeBuild via `NO_SOURCE` `--buildspec-override`, **then** Accelerator 8
   routes the build to `BUILD_LAMBDA_10GB` (per-second billing) instead of
   `BUILD_GENERAL1_2XLARGE` (`REQ-04-081`).
3. **Given** a CodeBuild run that crosses `gates.block.target_seconds` (part
   15) or exceeds `codebuild.shard.max_modules_per_build` vs. a run that
   exceeds `gates.block.hard_cap_seconds` (part 15) while remaining within
   `codebuild.kill_timeout_minutes` vs. a slow non-hung container exceeding
   `codebuild.kill_timeout_minutes`, **when** each threshold triggers, **then**
   (a) crossing `gates.block.target_seconds` or
   `codebuild.shard.max_modules_per_build` emits a warning and triggers
   Accelerator 7 (`codebuild-tests-run` + `batch.build-fanout` / `build-list`
   with `batch.fast-fail: false` and zero sequential waves); (b) exceeding
   `gates.block.hard_cap_seconds` lets CodeBuild save warm S3 caches and Report
   Group artifacts, stop all background daemons (`./gradlew --stop`), exit
   immediately, fail the SLA gate with `BLOCK_BUDGET_EXCEEDED`, and write all
   four reporting sinks (`aegis`, pre-`B4` spool `defects.jsonl`, redacted
   deduplicated `[P0]` issue labeled `codebuild`, and `ADR-0100`
   `status.json`); and (c) exceeding `codebuild.kill_timeout_minutes` causes
   AWS hard termination (`TIMED_OUT`), writes all four sinks, and leaves zero
   idle billing (`REQ-04-079`, `REQ-04-081`).
4. **Given** a genuinely hung or deadlocked test process inside CodeBuild that
   produces zero output or progress for `codebuild.stall_kill_minutes`, **when**
   the container stall watchdog triggers, **then** it kills the hung process
   early without burning `codebuild.kill_timeout_minutes`, dumps thread/stack
   diagnostics, reports to all four sinks, and stops the CodeBuild container
   immediately (`REQ-04-079`, `REQ-04-081`).
5. **Given** a fast warm CodeBuild run completing all stacks in `2` minutes,
   **when** caches and Report Group XML finish uploading, **then** the build
   stops all background daemons (`./gradlew --stop`) and exits immediately so
   AWS CodeBuild stops billing at `2` minutes (`REQ-04-081`).
6. **Given** a commit containing multiple independent defects (a Java unit test
   failure, two surviving mutants in PITest/StrykerJS/shell mutation, and a
   Meta Infer or Angular failure), **when** CodeBuild executes in full
   defect-capture mode (`batch.fast-fail: false`, Gradle `--continue`,
   full-run mutation across all mutants, all parallel stacks running to
   completion), **then** every stack and every mutant finishes and reports all
   failures and surviving mutants in one pass before exiting non-zero and
   emitting all four reporting sinks (`REQ-04-081`).
7. **Given** a second commit pushed while an earlier build on the same branch
   is still in flight, **when** Accelerator 5 runs, **then** the superseded
   build is cancelled via `aws codebuild stop-build`; and if the local CLI
   wrapper receives `INT`/`TERM`, its `EXIT` trap stops its active build
   (`REQ-04-078`, `REQ-04-081`).
8. **Given** monthly spend reaching `codebuild.cost.soft_warn_eur` vs.
   `codebuild.cost.hard_cutoff_eur` vs. `95%` of
   `codebuild.cost.monthly_cap_eur`, **when** a build is requested, **then**
   soft warn emits an owner alert, local hard cutoff routes automatically to
   sharded Dell offline fallback under blocking `flock`, and AWS Budgets at
   `95%` attaches the IAM deny policy blocking `codebuild:StartBuild*`
   (`REQ-04-079`, `REQ-04-080`).
9. **Given** compact CodeBuild downloads in
   `/srv/data/meanders/ci-artifacts/<build-id>/` containing directories older
   than `codebuild.artifact_retention_days` or exceeding
   `codebuild.dell_artifact_cap_gb`, **when** `tools/ci/codebuild-prune.sh`
   runs (on `run-codebuild-gate.sh` invocation or daily via
   `meanders-ci-prune.timer`), **then** expired directories are deleted first
   and oldest remaining directories are pruned until total size is strictly
   within `codebuild.dell_artifact_cap_gb` (`REQ-04-081`).
10. **Given** a repository and host audit after `ADR-0107`, **when** scanning
    active specs, root rules, build plans, and `tools/ci/*`, **then** zero
    active GCP Compute/Spot VM resources, `gcloud` binaries, or
    `meanders-spot-reaper` units remain and zero real AWS account IDs, bucket
    names, or ARNs appear (`REQ-04-078`, `REQ-04-080`).
11. **Given** Dell's `<= 3m` local-vs-cloud placement cutoff and
    `/srv/data/meanders/locks/dell-heavy-test.lock`, **when** running (a) a
    promoted `> 3m` test type (`StrykerJS`, multi-module `PITest`,
    `Testcontainers`, `Playwright`, `Jazzer`, `Gatling`), (b) a `< 30s` tiny
    check, (c) two concurrent `30s–180s` medium suites below
    `codebuild.cost.hard_cutoff_eur`, (d) a nested wrapper holding
    `MEANDERS_DELL_HEAVY_LOCK_HELD=1`, and (e) a Dell-only task (`B1-19`,
    `B4-27`, Runbooks, `ADR-0019` secrets) or cutoff fallback, **then**
    promoted suites route straight to AWS CodeBuild without touching Dell's
    queue, `< 30s` checks bypass the lock on Dell, busy `30s–180s` suites
    overflow immediately via `flock -n` to AWS CodeBuild, inner tools holding
    `MEANDERS_DELL_HEAVY_LOCK_HELD=1` stay on Dell without spurious overflow,
    Dell-only tasks and cutoff fallback wait on blocking `flock`, and Gradle
    daemons stop after Dell runs (`REQ-04-079`).
12. **Given** a Git SHA-256 repository (`64`-char hexadecimal commit hashes)
    where AWS CodeBuild `Source.Type: GITHUB` is unsupported, **when**
    validating `tools/ci/aws-codebuild-stack.yml`, `tools/ci/buildspec.yml`,
    `tools/ci/buildspec-docs.yml`, `tools/ci/run-codebuild-gate.sh`, and
    `.github/workflows/codebuild-ci.yml`, **then** `MainProject` and
    `DocsProject` declare `Source.Type: NO_SOURCE` with a fail-closed inline
    `Source.BuildSpec` (omitting `Location`, `ReportBuildStatus`,
    `GitCloneDepth`, `Auth`, and `Triggers`) and expose `MEANDERS_REPO_URL`;
    `aws-codebuild-stack.yml` supports optional `GitHubOidcProviderArn`
    (creating `AWS::IAM::OIDCProvider` only when empty) and optional
    `GitHubOidcSubPrefix` (condition `HasCustomOidcSubPrefix`, `AllowedPattern`
    accepting empty or `repo:<owner>[@<id>]/<repo>[@<id>]` for GitHub
    `use_immutable_subject: true`), and `CodeBuildTriggerRole` keeps
    account-root `sts:AssumeRole` for Dell alongside
    `sts:AssumeRoleWithWebIdentity` from `token.actions.githubusercontent.com`
    conditioned strictly on `aud = sts.amazonaws.com` and `sub` matching
    `${GitHubOidcSubPrefix}:ref:refs/heads/main` and `refs/tags/v*` (or
    `repo:${GitHubRepoSlug}:ref:refs/heads/main` and `refs/tags/v*` when
    unset; zero static AWS keys, bound to `BudgetDenyAction`); both buildspecs
    reject invalid `MEANDERS_REPO_URL` or invalid/non-64-hex
    `MEANDERS_COMMIT_SHA`/`MEANDERS_PREV_SHA` fail-closed and bootstrap in
    place via container `git 2.47+` (`--` before positional args) preserving
    warm `.meanders-cache/`; `buildspec.yml` derives `refs/tags/v*` full sweeps
    from `MEANDERS_HEAD_REF`, symlinks `/opt/meanders/bin/lefthook` to
    `/srv/data/meanders/tools/node_modules/.bin/lefthook` plus
    `/opt/meanders/bin` and `/opt/meanders/tier1` to
    `/srv/data/meanders/tools/bin` and `/srv/data/meanders/tools/tier1`, and runs
    the `shell` stack (`run-all.sh`, `mutate-hooks.sh`, `mutate-codebuild-gate.sh`) as
    non-root `meanders` when `uid=0`; `tools/hooks/readiness/*.sh` contains
    zero `< <(...)` process substitutions for `/dev/fd`-less `BUILD_LAMBDA_10GB`
    parity; `.github/workflows/codebuild-ci.yml` defaults non-docs pushes to
    single-build `start-build` and gates `start-build-batch` behind
    `AWS_CODEBUILD_BATCH_ENABLED=true` plus either
    `> codebuild.shard.max_modules_per_build` touched modules or
    `refs/tags/v*`, polls CodeBuild to terminal status, and stops its active
    build or batch on cancellation or poll failure; and
    `run-codebuild-gate.sh` starts builds with `--buildspec-override` plus
    `MEANDERS_COMMIT_SHA`, `MEANDERS_PREV_SHA`, and `MEANDERS_HEAD_REF`
    overrides, matches `MEANDERS_HEAD_REF` in `cancel_superseded`, and uses
    stall files or `build-summary.json` authoritatively so `POST_BUILD` phase
    script echoes never cause false `STALL_TIMEOUT` verdicts (`REQ-04-079`,
    `REQ-04-080`, `REQ-04-081`).

#### CodeBuild edge cases

* **Hung/deadlocked test trips `codebuild.stall_kill_minutes` before
  `codebuild.kill_timeout_minutes`:** Stall watchdog kills the deadlocked
  process at `5` minutes of no progress, captures `jstack`/thread dumps, emits
  all four sinks, and terminates the container immediately without burning
  `45` minutes of `2XLARGE` billing.
* **Slow non-hung container exceeds `codebuild.kill_timeout_minutes`:** AWS
  terminates the container hard at `timeoutInMinutes` (`45` min),
  `run-codebuild-gate.sh` detects `TIMED_OUT`, writes all four reporting sinks,
  and leaves zero idle cloud billing.
* **Lingering Gradle or browser daemon after tests finish:** `post_build` runs
  `./gradlew --stop` and cleans background processes before exiting so
  CodeBuild never hangs waiting on open child file descriptors after results
  are uploaded.
* **Multiple failures across stacks and mutation engines in one build:**
  `batch.fast-fail: false`, Gradle `--continue`, and full-run mutation prevent
  early exit on the first error or surviving mutant, aggregating every failure
  and survivor into the compact failure summary before exiting non-zero.
* **Dynamic test split triggered mid-sprint:** When module count exceeds
  `codebuild.shard.max_modules_per_build` or runtime crosses
  `gates.block.target_seconds` (part 15), `codebuild-tests-run` plus
  `batch.build-fanout` / `build-list` fan out across parallel `2XLARGE`
  containers without serial waves.
* **Cold S3 cache, unsupported `Cache.Type: LOCAL`, or release/weekend full
  mutation sweep:** AWS CodeBuild rejects `Cache.Type: LOCAL` on
  `BUILD_GENERAL1_2XLARGE`, so IaC enforces `Cache.Type: S3`
  (`caches/cb-native`) and rejects `Cache.Type: LOCAL`; if S3 cache keys are
  absent (or a release/weekend run disables incremental mutation), Layer 1
  pre-baked ECR tools still run cleanly and rebuild Layer 2/3 caches on
  completion.
* **Nested Dell wrapper with `MEANDERS_DELL_HEAVY_LOCK_HELD=1`:** Inner tools
  check the re-entrancy guard before `flock -n` and stay on Dell without
  spurious CodeBuild overflow; Dell-only tasks (`B1-19`, `B4-27`, Runbooks,
  `ADR-0019` secrets) wait on blocking `flock` and never offload to AWS.
* **Compact artifact download fails or partial directory remains:** Incomplete
  staging directories are cleaned atomically on trap so `codebuild-prune.sh`
  never leaves orphaned partial downloads consuming Dell disk space.
* **Invalid/non-64-hex `MEANDERS_COMMIT_SHA`/`MEANDERS_PREV_SHA` or untrusted
  `MEANDERS_REPO_URL`:** Both `buildspec.yml` and `buildspec-docs.yml` validate
  `MEANDERS_REPO_URL` strictly against
  `^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(\.git)?$` (allowing
  `file://` only in local test harnesses), validate `MEANDERS_COMMIT_SHA` and
  any non-empty `MEANDERS_PREV_SHA` strictly against `^[0-9a-f]{64}$`, and pass
  `--` before positional arguments to `git`, failing closed immediately rather
  than running on an empty workspace, untrusted remote, or injected option.
* **Warm S3 cache pre-populates `$CODEBUILD_SRC_DIR` before `pre_build`:**
  Layer 2 `Cache.Type: S3` restores `.meanders-cache/` before `pre_build`
  starts, so both buildspecs bootstrap in place (`git init
  --object-format=sha256` + `git remote add` + `git fetch` + `git checkout
  --force --detach`) instead of `git clone` into a non-empty directory.
* **Account already has GitHub IAM OIDC provider, immutable OIDC subjects, or
  untrusted OIDC token:** Passing `GitHubOidcProviderArn` reuses an existing
  account OIDC provider without `EntityAlreadyExists`, passing
  `GitHubOidcSubPrefix` (validated by `AllowedPattern` with zero hardcoded
  numeric IDs in the repo) supports GitHub `use_immutable_subject: true`
  (`repo:<owner>@<owner-id>/<repo>@<repo-id>`), and `CodeBuildTriggerRole`
  rejects any OIDC token whose `aud` is not `sts.amazonaws.com` or whose `sub`
  does not match the configured `:ref:refs/heads/main` or `:ref:refs/tags/v*`
  subjects.
* **Lambda missing `/dev/fd`, `2XLARGE` root UID, Tier-1 tool paths, and
  `POST_BUILD` script-echo false stalls:** `tools/hooks/readiness/*.sh` reads
  NUL-delimited `git` output via temp files under
  `${TMPDIR:-/srv/data/meanders/tmp}` (`read_nul_cmd`, zero `< <(...)`, zero
  `/tmp`) so `check-readiness.sh` passes on `BUILD_LAMBDA_10GB`;
  `Dockerfile.codebuild` and `buildspec.yml` symlink `/opt/meanders/bin/lefthook`
  into `/srv/data/meanders/tools/node_modules/.bin/lefthook`, symlink
  `/opt/meanders/bin` and `/opt/meanders/tier1` into
  `/srv/data/meanders/tools/bin` and `/srv/data/meanders/tools/tier1` (guarded
  by source-dir presence and non-existence of target paths so real host
  directories are never clobbered while `test-readiness-e2e.sh` still resolves
  Tier-1 tools after `clean-env.sh` clears `MEANDERS_TIER1_BIN` and
  `MEANDERS_TOOLS_ROOT`), and execute the `shell` stack as non-root `meanders`
  when `uid=0` so `chmod 000` `EACCES` tests fail closed instead of being
  bypassed by `root`;
  `test-codebuild-sha256-oidc.sh` clears `CODEBUILD_BUILD_ID` strictly for its
  local `file://` bootstrap test cases while keeping its `CODEBUILD_BUILD_ID`
  rejection test; and `run-codebuild-gate.sh` checks stall marker files first,
  then `build-summary.json` `.error_code == "STALL_TIMEOUT"` authoritatively,
  falling back to `FAIL_DETAIL` (with empty phase context messages filtered via
  `select(length > 0)`) only when `build-summary.json` is absent and
  `FAIL_DETAIL` does not contain `Error while executing command:`.
* **New-account single-build quota, cancelled GitHub Actions run, unset
  `AWS_CODEBUILD_TRIGGER_ROLE_ARN`, or missing/all-zero `MEANDERS_PREV_SHA`:**
  `.github/workflows/codebuild-ci.yml` defaults non-docs pushes to single
  `start-build` (`AWS_CODEBUILD_BATCH_ENABLED` defaults to `'false'`) so
  accounts with a `1`-concurrent-build quota avoid
  `AccountLimitExceededException`, enables `start-build-batch` only when
  `AWS_CODEBUILD_BATCH_ENABLED=true` and either touched modules exceed
  `codebuild.shard.max_modules_per_build` (grouping `backend/` root files as
  one module) or `refs/tags/v*` runs, stops its active CodeBuild build or batch
  on cancellation or poll failure
  (`(cancelled() || failure()) && steps.poll.outputs.done != '1'`), skips
  cleanly when `vars.AWS_CODEBUILD_TRIGGER_ROLE_ARN` is unset (`tier3-ci.yml`
  remains the Dell backstop), and both buildspecs fall back cleanly from
  missing/all-zero/unreachable `MEANDERS_PREV_SHA` to `HEAD~1` (or
  `git ls-files` on a root commit). To prevent duplicate heavy mutation and
  coverage suites from exhausting the Dell host's memory alongside AWS
  CodeBuild, `.github/workflows/tier3-ci.yml` runs only lightweight
  `tier-3-readiness` on normal pushes when `vars.AWS_CODEBUILD_TRIGGER_ROLE_ARN`
  is set, and gates heavy `tier-3-quality` on the Dell self-hosted runner to
  when `vars.AWS_CODEBUILD_TRIGGER_ROLE_ARN == ''` or a manual
  `workflow_dispatch` with `inputs.run_quality == true`.

### Updates and rollback (gaps 37 and 39)

1. The update job takes a backup of the data, and records the current image
   digests and settings version.
2. It pulls the new pinned images and checks their signatures and digests.
3. It runs Flyway migrations. Each migration has a rollback plan or is
   additive, so the previous version can still start (expand and contract).
4. It stops the application gracefully, so MCP calls, Kafka consumers and
   Temporal workers drain, starts the new containers and waits for health.
5. If any check fails inside the time limit, it starts the previous digests,
   restores the data only if a migration cannot be reversed, and raises an
   incident.

This update job runs on the Dell after a release is published. The release
order is in part 16: owner approval, pipeline start, pre-sign gates, build, sign
and provenance, verification (including the update drill on a scratch copy),
then tag and publication. No step here runs before the tag exists.
Read path. The dashboard reads the active model version and vector version from
the model registry (part 8) and the vector version record of this section, and
the settings version from part 11. It never reads them from the search index.

### Vector versioning and re-embedding (gap 40)

Each embedding carries a vector version, the model and the settings digest.
A model change creates a new vector version. A pausable background job
re-embeds pages in priority order and writes to a new index generation
(part 22 item 9). Search uses the old generation until the new one is complete
and validated, then switches an alias. The job reports progress and a capacity
estimate, and it needs disk for two generations. The storage check refuses to
start it if the free space is insufficient.

### Windows host

A Windows host is supported only when the owner chooses it (ADR-0023). The
specification requires: the WSL 2 distribution and Docker data on a non-OS
drive, a `.wslconfig` memory limit set below the cap, and the same pinned
images. If the owner cannot meet the non-OS-drive rule, the owner must approve
an exception that names it in a new ADR. The stack is not moved to the 16 GB
Windows PC without a smaller memory budget.

## Alternatives considered

* **Dockerfile built in CI.** More control, but a second build definition to
  maintain. Buildpacks come with the Gradle task.
* **Jib.** Fast and daemon-free, but it may not build the AOT cache and class-data
  archive in the same way. Kept as a fallback if buildpacks fail the AOT check.
* **Mounting the host Docker socket in the runner.** Rejected: too much power.
* **Backups in the stack's own container network.** Rejected: a failure of the
  stack would also hit its backup.

## Cross-cutting concerns

* **Security.** One published port in production (a second only for the test
  forum, in the `testing` profile), TLS, no host socket in services,
  digests pinned, images scanned in Tier 4 (part 13).
* **Privacy.** Backups are encrypted before leaving the host (part 13).
* **Testing.** A scratch-machine restore drill and an update-rollback drill run
  in Tier 4 (part 15). Memory tests run in Tier 3.
* **Observability.** Container memory, disk space and health feed the
  dashboard and alerts (part 14).
* **Rollout.** The Compose file ships before application code, so the
  infrastructure can be tested first.

## Open questions

Open questions: none. Resolved by ADR-0029: buildpacks through
`bootBuildImage` with Jib as the fallback, quiet hours as one setting, and
[part 34](34-operating-profile-and-resource-budget.md) holding the memory
limits as starting values that a Tier 3 test measures.
