# Infrastructure

Status: Approved by the owner on 2026-12-03 (ADR-0026, ADR-0093, ADR-0096)
Part: 4 of the Meanders specification
Related: [part 3](03-architecture.md), [part 14](14-reliability-and-operations.md),
[part 22](22-operations-and-reliability.md),
[ADR-0011](../adr/0011-testcontainers-and-seven-day-pruning.md),
[ADR-0013](../adr/0013-drive-layout-and-external-backups.md),
[ADR-0022](../adr/0022-java-se-25-lts.md),
[ADR-0023](../adr/0023-docker-compose-deployment.md),
[ADR-0026](../adr/0026-infrastructure-decisions.md),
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

1. A stack that starts with `docker compose up` and stays under the cap of part 34.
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
| `llm-rerank` | llama.cpp server, 0.6B reranker | yes |
| `onnx` | ONNX Runtime service for GLiNER and classifiers | yes |
| `opa` | Pinned official Open Policy Agent image | yes |
| `worker` | Same image as `app` with the worker role | yes |
| `grafana` | Pinned official image | yes |
| `prometheus` | Pinned official image | yes |
| `otel-collector` | Pinned official OpenTelemetry Collector image | yes |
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

The 20 Postgres connections are shared as the connection budget below states.

| Client | Connections |
|---|---|
| `app` | 8 |
| `worker` | 4 |
| `temporal` (default and visibility databases) | 4 |
| `aegis` | 2 |
| `backup` and administration | 2 |

The split is a default (confirmed by the owner in ADR-0041). Each client has a pool
maximum that equals its row, and a Tier 3 test checks that the sum does not
exceed the Postgres limit.

Prometheus keeps metrics for the setting `metrics.retention_days` (default 15
days) and at most the size `metrics.retention_size_gb` (default 2 GB on disk),
and the oldest data goes first when either limit is reached (confirmed by the
owner in ADR-0041). Dedicated `loki` logs cap disk use at `logs.retention_size_gb`
(default 4 GB, paired with `logs.retention_days` in part 14), and dedicated
`tempo` traces keep `traces.retention_days` (default 14 days) and at most
`traces.retention_size_gb` (default 2 GB on disk) (ADR-0093).

### Data engine, Linux host, and network hardening (ADR-0096)

* **PostgreSQL WAL spool cap and archive circuit breaker (Gap 147 / #51):**
  When `{BACKUP_HOST}` is unreachable or powered off, `archive_command` writes
  to a bounded local spool capped at `postgres.wal.max_local_gb` (default 8 GB);
  crossing the cap trips the archive circuit breaker, pauses non-critical batch
  writes, and fires a P1 alert so unarchived `pg_wal` segments can never exhaust
  `{DATA_ROOT}`. PostgreSQL initializes with `data_checksums = on` (Gap 152 /
  #56), and `pgBackRest` verifies page checksums during weekly backups.
* **OpenSearch single-node green health & watermark alignment (Gaps 154–155 /
  #58–#59):** All single-node index templates set `number_of_replicas: 0`
  (scaling automatically when multi-node is configured later) so healthy cluster
  status is cleanly `green`. OpenSearch disk watermarks are explicitly aligned
  with `storage.free_hard_pct`: `opensearch.watermark.low_pct` (default 80
  percent), `opensearch.watermark.high_pct` (default 92 percent), and
  `opensearch.watermark.flood_stage_pct` (default 97 percent), with automatic
  `read_only_allow_delete` recovery in Runbook 6.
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
  * `docker.service` orders after `time-sync.target` (`chrony` NTP sync verified
    before starting containers, protecting OAuth `iat/exp`, TLS, and Ed25519
    replay windows against CMOS clock drift).
  * Docker Engine `daemon.json` configures `json-file` log rotation with
    `docker.log.max_size_mb` (default 50 MB) and `docker.log.max_files` (default
    3 files).
  * `{DATA_ROOT}` mounts with `noatime`, enables weekly `fstrim.timer`, tracks
    NVMe/SATA Total Bytes Written (TBW) write-wear budget alongside SMART health
    (part 14, alerting whenever cumulative wear or heavy-run write amplification
    approaches the drive endurance budget; Gap 164 / #68), disables
    Ubuntu host swap (`/swap.img` `swapoff`), disables surprise `02:00`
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
    `internal: true` Docker network with zero outbound internet route; only the
    dedicated outbound connector network reaches external APIs (enforcing Gap 42
    at the kernel firewall layer).
  * Local short-lived TLS leaf certificates renew automatically before expiry,
    and Windows `mcp-remote` clients trust the private root CA via
    `NODE_EXTRA_CA_CERTS`.
  * `{BACKUP_HOST}` restricts the Dell's SSH key to append-only `pgbackrest`
    commands (`{BACKUP_HOST}` performs retention pruning locally so a Dell-side
    error cannot wipe remote history), and supports periodic `age`-encrypted
    off-site / rotated offline 3rd copies (3-2-1 rule) preserving 16+ month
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
| Backups, cold-tier history and the git mirror | The second machine, `{BACKUP_HOST}` (ADR-0013, ADR-0034) | Never on the data drive |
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

**Free-space alerts and backup separation (gap 28).** The storage module
refuses a backup target whose filesystem UUID equals the data drive's. The
backup-target interface has an acceptance test that writes, reads back and
verifies a sample before a target is accepted (ADR-0013).

### Backups and where they run

Backups run in a separate `backup` container that is not part of the data path.
It runs pgBackRest for Postgres with point-in-time recovery (part 14) and
archives OpenSearch snapshots, Kafka offsets that matter, the settings and the
registry. It mounts the backup target on the second machine read-write and the data volumes read-only.
The `archive-push` command of pgBackRest must run next to Postgres, so the
`postgres` image includes the pgBackRest binary for archiving, and the `backup`
container runs the scheduled backups and restores against the same repository
target. The archive command is the only backup step in the data path.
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
  and observability services, while only dedicated outbound connectors attach to
  the external connector network (Gap 189 / #93). In production only `app`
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
* **Docker access.** Testcontainers needs a Docker daemon. The runner uses a
  rootless Docker daemon inside the runner's own sandbox, not the host's
  socket, so the runner cannot control the production stack. The daemon's data
  root is on the second SSD. This follows the rootless runner idea of part 22.
* The workspace and caches are on the second SSD. A build check fails if any
  path resolves to the OS drive (brief).
* Test containers carry the labels that ADR-0011 uses, and seven-day pruning
  removes only those.
* A pipeline run holds an exclusion group slot, so two builds do not run together.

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
