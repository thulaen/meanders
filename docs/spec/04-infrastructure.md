# Infrastructure

Status: Approved by the owner on 2026-12-02 (amended parts reviewed and approved 2026-12-02)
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

Meanders runs as a Docker Compose stack on the Dell under a 13 GB memory cap (ADR-0034)
(ADR-0023). ADR-0023 leaves five things for this part: the image build tool,
the health checks, the network layout, where backups run, and the CI runner
profile. The brief also asks for a memory budget per service, a scheduler that
keeps heavy jobs from overlapping, placement rules for the two SSDs, and safe
updates. This part covers gaps 23 to 28, 37, 39, 40 and 82, and records the
decisions in ADR-0026.

## Goals and non-goals

### Goals

1. A stack that starts with `docker compose up` and stays under 13 GB.
2. Nothing on the OS drive except the operating system and Docker's program
   files. Data, caches, builds and temp files live on the second SSD.
3. A scheduler that never lets overnight jobs, tests and builds pass the cap.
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
| `aegis` | Built from the repository (part 23) | yes |
| `rerank-4b` | llama.cpp server, 4B reranker | profile `overnight` |
| `xenforo-test` | PHP, MariaDB and nginx for the test forum | profile `testing` |
| `ci-runner` | Self-hosted GitHub Actions runner that calls the Dagger pipeline (ADR-0033) | profile `ci` |
| `gpu-worker` | Worker with GPU access | profile `gpu` (later) |
| `crawl` | Headless browser for pages that need rendering (part 5), 1.0 GB estimate | job, admitted by the scheduler |
| `backup` | pgBackRest and archive tools (see Backups below), 0.5 GB estimate | job, admitted by the scheduler |

Fourteen services are always on, and they match the memory table below. The
`crawl` and `backup` containers are jobs that the scheduler admits against
measured use, and they are not in the always-on total.

All image references are pinned by digest. Renovate runs in report-only mode.
The project works on `main` with no pull requests (part 17), so Renovate opens
none. It lists digest updates, and an agent makes the small commit after the gates pass.

### Memory budget (13 GB cap)

The cap is a parent cgroup for the whole stack, set through the Compose
`cgroup_parent` option and a systemd slice that the host creates once. Each
service also has its own limit. The limits below add up to less than 13 GB, so
the sum of the always-on limits is safe even if every always-on service reaches its own limit. Jobs and profiles added on top (the 4B reranker, crawl and backup) are admitted by the scheduler against measured use.

| Service | Container limit | Inside the limit |
|---|---|---|
| `postgres` | 2.0 GB | `shared_buffers` 512 MB, `work_mem` 16 MB, `maintenance_work_mem` 256 MB, 20 connections, split as in the connection budget below |
| `opensearch` | 2.4 GB | heap 1.2 GB, off-heap and page cache for the rest |
| `kafka` | 1.1 GB | heap 512 MB |
| `app` | 1.6 GB | heap 1.0 GB, metaspace and native memory 0.4 GB |
| `worker` | 1.0 GB | heap 0.6 GB |
| `temporal` | 0.5 GB | |
| `llm-embed` | 1.0 GB | 0.6B model, quantized |
| `llm-rerank` | 1.0 GB | 0.6B model, quantized |
| `onnx` | 0.7 GB | GLiNER and classifiers |
| `opa` | 0.2 GB | Policy decisions (part 11) |
| `grafana` | 0.3 GB | Dashboards and alert rules |
| `prometheus` | 0.3 GB | Metrics store. Retention is the setting `metrics.retention_days`, default 15 days, with a size limit `metrics.retention_size_gb`, default 2 on disk (confirmed by the owner in ADR-0041) |
| `otel-collector` | 0.15 GB | Receives traces, metrics and logs, writes logs and traces to OpenSearch |
| `aegis` | 0.5 GB | Defect and lessons service (part 23), uses the shared Kafka and OpenSearch |
| **Always-on total** | **12.75 GB** | |
| `rerank-4b` | 3.0 GB | only in the overnight profile |

The always-on limits total 12.75 GB, which leaves 0.25 GB of the 13 GB cap as
headroom. The Dell has 16 GB, so 3 GB stay with the operating system and the
file cache. Real use sits well below the limits, because they are ceilings. The model limits add up to 2.7 GB against the brief's 1.5 to 2 GB estimate for the same models, because a limit has to cover the peak. The 10 percent headroom setting of the scheduler applies to measured use, not to these limits. The
headroom is a setting (default 10 percent). If the measured use of the
always-on services alone sits above the admission ceiling (the cap minus the
headroom, 11.7 GB by default), the scheduler admits no heavy job, the
dashboard says "always-on memory above the ceiling", and a warning incident
asks the owner to lower a limit or the headroom setting. A Tier 3 test fails if
the measured always-on use under load exceeds the ceiling, so the limits are
lowered before release. The
overnight 4B reranker has a 3.0 GB limit, so the scheduler (below) starts it
only when the measured use of the parent cgroup leaves room for its estimate,
and it pauses heavy batch work first. A builds-and-tests window needs
1 to 3 GB and follows the same rule.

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

These figures are starting values. A Tier 3 memory test measures real use
under load, and the owner can change the limits in host settings within
the floors that M1.8 enforces. The 16 GB Dell leaves the rest for the host and
the page cache.

### Scheduler

* **Admission.** Each job states a memory estimate. The resource scheduler
  (M1.8 and `FairScheduler`) admits a job only when the parent cgroup's current
  use plus the estimate stays under the cap minus headroom (default 10
  percent). It reads container memory, not process memory (ADR-0023).
* **Classes.** The five classes and shares of part 22 item 4 apply, each with a
  positive floor.
* **Exclusion groups.** The 4B reranker, a build, a full test run and a
  backup restore drill never run together. A group is a setting.
* **Windows.** Heavy classes run in quiet hours that the owner sets. The quiet
  hours are a host setting with the default 01:00 to 06:00 in the site time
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

* Free space is checked every minute. Below the warning level (default 20
  percent free) the dashboard warns. Below the stop level (default 8 percent)
  the scheduler pauses new heavy jobs. Below the hard level (default 3
  percent) services that write go read-only and jobs pause at their next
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
* `postgres` uses `pg_isready`. `opensearch` uses cluster health at yellow or
  better. `kafka` uses a broker API check. `temporal` uses its health endpoint.
  The model servers use their `/health` endpoint.
* Compose `depends_on` waits for `service_healthy`. Each check has an
  interval, a timeout and a start period that are settings.
* A failing check marks the stack degraded on the dashboard. It never restarts
  a stateful service in a loop. Restart policy is `on-failure` with a maximum attempt count.

### Network layout

* One internal Compose network holds all services. In production only `app` publishes a port,
  bound to the Dell's home-network address and to 127.0.0.1 (the Google
  connection of part 5 redirects to localhost), with TLS (part 13). The only
  other published port is the password-protected test forum in the `testing`
  profile, reachable from the home network.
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
* A pipeline run holds an exclusion group slot, so builds and the 4B reranker
  do not run together.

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
`bootBuildImage` with Jib as the fallback, quiet hours as one setting, and the
memory table as starting values that a Tier 3 test measures.
