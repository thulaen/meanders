# ADR-0101: Local Dell-only backup target mode with optional `{BACKUP_HOST}` SSH expansion

Status: Accepted
Date: 2026-12-05
Decided by: Owner (thulaen), who directed on 2026-12-05 that backups run on the
Dell only for initial deployment while keeping `{BACKUP_HOST}` SSH mode
configurable. Drafted by an agent.
Amends: [ADR-0013](0013-drive-layout-and-external-backups.md),
[ADR-0034](0034-dell-cap-observability-and-backup-host-role.md),
[ADR-0097](0097-pre-coding-hardening-gaps-233-to-261-and-gate-080.md)

## Context

`ADR-0013` and `ADR-0034` specified an external backup target (`{BACKUP_HOST}`),
and `ADR-0097` (Gap 240) specified shipping PostgreSQL WAL segments from
`{DATA_ROOT}/wal-spool` over forced-command SSH to `{BACKUP_HOST}` with
`expire-auto=n`.

For the initial Release 1 deployment on the Dell, no separate `{BACKUP_HOST}`
machine is currently online. Waiting for a second machine would stall Stage
`B0.5` host provisioning and leave initial deployments without automated
`pgBackRest` backups or local offline image and Sigstore root caches. On
2026-12-05, the owner explicitly directed: **"backup on dell only"** for the
initial deployment, while keeping `{BACKUP_HOST}` SSH forced-command support
configurable so attaching a second machine later requires only switching the
backup mode and installing the generated forced-command key.

## Decision

1. **Two backup target modes (`local` default, `remote` optional).**
   * **`local` mode (initial Release 1 default on the Dell):** `pgBackRest`
     writes encrypted backups and archives spooled WAL segments from
     `{DATA_ROOT}/wal-spool` into a dedicated local repository directory
     `{DATA_ROOT}/backups/pgbackrest` (`0750` restricted backup group
     ownership, logically separated from `PGDATA` and application write paths).
     The configuration file `{DATA_ROOT}/config/pgbackrest/pgbackrest.conf`
     sets `expire-auto=n`, `repo1-retention-full-type=count`, and
     `repo1-retention-full=4` (retaining four weekly full backups by default,
     configurable by the owner on the host) so the Dell application, `backup`
     container, and coding agents cannot auto-expire historical backups.
   * **Privileged retention expiration in `local` mode:** Because `local` mode
     has no `{BACKUP_HOST}` to run remote retention pruning, bounded disk use on
     `{DATA_ROOT}` is maintained through an explicit owner-authorized
     privileged host command (`pgbackrest --stanza=meanders expire` run as root
     or the dedicated `postgres` host account under Runbook 6, outside the
     application and agent privilege boundary).
   * **`remote` mode (configurable for future `{BACKUP_HOST}` expansion):**
     When a second machine is attached, switching to `remote` mode directs
     `pgBackRest` to `{BACKUP_HOST}` over SSH using an isolated Ed25519
     keypair under `{DATA_ROOT}/backups/ssh/` (`0700` directory, `0600` private
     key, never committed to the repository) paired with a forced-command
     `authorized_keys` restriction snippet invoking a server-side wrapper that
     inspects `$SSH_ORIGINAL_COMMAND` (permitting `pgbackrest` remote protocol
     commands for `--stanza=meanders` while rejecting `expire` and
     `stanza-delete`, with
     `no-port-forwarding,no-X11-forwarding,no-agent-forwarding,no-pty`) and
     `expire-auto=n` (Gap 240). Even in `local` mode, host provisioning
     prepares the isolated SSH directory, keypair, and forced-command wrapper
     template under `{DATA_ROOT}/backups/ssh/` so future migration to `remote`
     mode is a configuration switch rather than a re-bootstrap.

2. **Storage separation and dashboard visibility in `local` mode.**
   * In `remote` mode, the different-filesystem-UUID rule of `ADR-0013` and
     [part 4](../spec/04-infrastructure.md) remains strictly enforced.
   * In owner-approved `local` mode, the storage module accepts
     `{DATA_ROOT}/backups/pgbackrest` on the Dell data drive after passing the
     write/read-back acceptance test, preserves `postgres.wal.max_local_gb` and
     `storage.free_hard_pct` protections (part 4), and surfaces a visible
     dashboard reminder that off-host redundancy is inactive until
     `{BACKUP_HOST}` or an offline encrypted 3-2-1 copy is attached.

3. **Local offline image and Sigstore root cache layout (Gaps 174, 177, 240).**
   Host provisioning creates
   `{DATA_ROOT}/offline-cache/{images,sigstore-tuf,manifests}` (`0750`) on the
   Dell so pinned image archives, Sigstore TUF root metadata, and release
   manifests remain available locally for deterministic recovery before
   `{BACKUP_HOST}` is online and mirror cleanly to `{BACKUP_HOST}` once
   attached.

## Alternatives considered

* **Require `{BACKUP_HOST}` before completing Stage `B0.5`:** Rejected by the
  owner; blocks initial Dell deployment without a second machine online.
* **Remove `{BACKUP_HOST}` SSH support altogether:** Rejected; the owner wants
  a clean expansion path when a second machine is added later.
* **Use `chattr +a` on local backup files:** Rejected for the same reason as
  Gap 240 (`pgBackRest` requires atomic updates to `backup.info`); restricted
  `0750` group ownership plus `expire-auto=n` provides non-destructive
  protection without breaking `pgBackRest`.

## Consequences

* **Positive:** Stage `B0.5-15` provisions and verifies real, live `pgBackRest`
  local backup directories, `expire-auto=n` configuration, isolated SSH
  forced-command templates, and offline image/Sigstore caches immediately on
  the Dell.
* **Positive:** Upgrading from Dell-only `local` mode to `{BACKUP_HOST}`
  `remote` mode later requires zero script rewrites—only switching `--mode
  remote` and installing the generated forced-command wrapper and public key on
  `{BACKUP_HOST}`.
* **Trade-off:** While running in `local` mode, backups share the physical Dell
  second SSD with runtime data and do not protect against total drive failure
  or host loss until `{BACKUP_HOST}` or periodic offline encrypted 3-2-1 copies
  are attached. The dashboard displays this state explicitly, and Runbook 6
  documents owner-authorized `pgbackrest expire` pruning so local backups do
  not fill `{DATA_ROOT}`.
