# ADR-0023: Deploy with Docker Compose so the stack can move between PCs

Status: Accepted (optional profiles superseded in part by ADR-0076; the 12 GB cap by ADR-0034)
Date: 2026-12-02
Decided by: Owner (thulaen). The design details below were drafted by an agent.

## Context

The brief runs Meanders as an application plus PostgreSQL, OpenSearch, Kafka,
Temporal and model servers, with a 12 GB cap enforced through systemd and
cgroups. It forbids Docker Desktop and WSL. The owner wants to move the whole
system between PCs later and recreate everything with `docker compose up`,
including on a Windows PC.

## Decision

1. **Compose is the deployment.** One Compose file in the repository starts the
   whole stack: the Meanders application (which also serves the dashboard),
   PostgreSQL, OpenSearch, Kafka (single node), Temporal and the model
   servers. Native-code model servers run in their own containers, so a crash
   can't take down the application (gap 32).
2. **Optional profiles.** The XenForo test forum, the CI runner, the
   overnight 4B reranker and a future GPU worker are optional Compose profiles
   that are switched on only when needed. This keeps the 12 GB budget safe.
3. **Hosts.** The Dell stays the default and primary host. It is a plain
   Docker Engine host on Linux. Other Linux PCs with Docker Engine are
   supported. Windows PCs are supported with Docker Desktop and its WSL 2
   backend, but only when the owner chooses a Windows host. The owner installs
   and enables these on any PC they choose. Agents don't.
4. **Lifted bans.** The brief's bans on Docker Desktop and on WSL are lifted
   only for this purpose: Docker Desktop with the WSL 2 backend on a Windows
   host. WSL is not allowed for anything else, and the ban on Python is not
   lifted.
5. **Moving.** A move needs the repository, the encrypted settings, a restored
   backup and `docker compose up`. Pulled images are pinned by digest. The
   Meanders application image is built from the repository, and part 4 decides
   how to make that build reproducible. A restore-on-a-scratch-machine drill is
   a release check (tier 4).

## Alternatives considered

* systemd services on the Dell, as the brief implies. Rejected by the owner:
  it doesn't recreate the system on another PC with one command.
* Compose on Linux only. Offered, and the owner chose to include Windows.
* Docker Desktop with the Hyper-V backend and no WSL. Rejected by the owner
  in favor of the standard WSL 2 backend. The Docker Desktop documentation
  also describes GPU access for containers only through the WSL 2 backend.

## Consequences

* **Memory.** Compose supports a memory limit for each service. A limit for the
  whole group needs a parent cgroup that the services are placed under (the
  Compose `cgroup_parent` option). That works on Linux hosts, and part 4
  specifies the mechanism. Inside each limit, the JVM heap, the OpenSearch heap
  and the Postgres buffers still follow the brief's budget. On a Windows host,
  the WSL 2 virtual machine has its own memory limit, set in the `.wslconfig`
  file, and it defaults to half of the PC's memory. It must be set so that the
  stack can't starve the PC. The PC that the owner also uses for other creative
  work has 16 GB, so a 12 GB stack plus that work would not fit. Moving the
  stack to a Windows PC needs a smaller budget or a bigger PC.
* **Data on the Dell.** Volumes and Docker's data root stay on the second SSD
  (ADR-0011, ADR-0013). The data location is a setting, so no host path is
  hardcoded in the Compose file.
* **Data on a Windows host.** The brief forbids build caches and runtime data
  on an OS drive (ADR-0013), and the Windows PC has 56 GB free. Where Docker
  Desktop keeps its image layers and volumes is not verified here. Part 4 must
  require that they resolve to a non-OS drive, or the owner must approve an
  exception that names the rule it overrides.
* **Pruning.** The 7-day pruning in ADR-0011 applies only to labeled test
  resources. It never touches the stack's volumes.
* **GPU.** The Docker Desktop documentation describes GPU access in containers
  on Windows through the WSL 2 backend, with an NVIDIA GPU and a driver that
  supports it. A future GPU worker could therefore run as a container on a
  Windows host. It would register with the primary host as the brief's worker
  model requires. Part 4 confirms this before relying on it.
* **CPU features.** The brief's model servers rely on CPU features of the Dell
  (AVX2 and AVX-VNNI). A different PC needs the same or equivalent features, or
  the models run slower.
* **Resource scheduler.** The scheduler that keeps overnight jobs, tests and
  builds from overlapping must read container memory use, not only process
  memory.
* **Secrets.** Real values stay outside the repository (ADR-0019). Compose
  reads them from encrypted settings decrypted at start-up.
* **Updates and rollback.** An update pulls pinned images, checks health, and
  rolls back to the previous digests if a check fails (gaps 37 and 39).
* **Java start-up.** The brief's ahead-of-time cache and class-data sharing
  goals (gap 82) are not changed in principle. They are shipped inside the
  image, and part 4 confirms how.
* **Docker Desktop licensing.** Docker Desktop's terms depend on a
  subscription. The owner checks them before using it on a Windows PC. Docker
  Engine on Linux is not affected.
* **Not decided here:** the image build tool, the health checks, the network
  layout, and whether backups run inside or beside the stack. The CI runner
  profile also needs a decision: a containerized runner that drives
  Testcontainers (ADR-0011) usually needs access to the host's Docker, which
  gives it very wide power, and its workspace and caches must stay on the
  second SSD. Part 4 decides all of these.
