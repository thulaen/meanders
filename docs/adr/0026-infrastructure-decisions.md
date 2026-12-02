# ADR-0026: Infrastructure decisions left open by ADR-0023

Status: Accepted (memory cap superseded in part by ADR-0034, 13 GB)
Date: 2026-12-02
Decided by: Owner (approved all on 2026-12-02). Drafted by an agent.

## Context

ADR-0023 chose Docker Compose and left five items for part 4: the image build
tool, the health checks, the network layout, where backups run, and the CI
runner profile. Part 4 of the specification gives the detail. This ADR records
the choices so they can be approved or changed.

## Decision

1. **Image build.** Build the application image with the Spring Boot
   `bootBuildImage` task (Cloud Native Buildpacks). Pin base images by digest,
   lock dependencies and record the image digest in the release record. Jib is
   the fallback if buildpacks cannot produce the ahead-of-time cache archive.
2. **Health checks.** Every service has a Compose health check. Services start
   in order with `depends_on` and `service_healthy`. A failing check marks the
   stack degraded and never starts a restart loop on a stateful service.
3. **Network.** One internal Compose network. Only the application publishes a
   port, bound to the home-network address and to 127.0.0.1 (for the Google loopback redirect), with TLS. No inbound path from the
   internet exists (ADR-0004).
4. **Backups.** A separate `backup` container runs pgBackRest and archive jobs,
   reads data volumes read-only and writes to the external target (ADR-0013).
   The storage module refuses a target on the data drive.
5. **CI runner.** The runner is an optional profile. It uses a rootless Docker
   daemon inside its own sandbox, never the host socket, with its data root and
   workspace on the second SSD.
6. **Memory.** The stack runs under a parent cgroup of 12 GB. Each service has
   its own limit (part 4). Always-on limits total 11.2 GB.

## Alternatives considered

* Dockerfile builds in CI: a second build definition to maintain.
* Mounting the host Docker socket into the runner: gives the runner control of
  the production stack.
* Backups inside the application container: a stack failure would also affect
  the backup.

## Consequences

* The build needs Docker access on the runner, which the rootless daemon gives.
* Memory limits are starting values and are measured in tier 3.
* If the owner rejects an item, part 4 changes with it.
