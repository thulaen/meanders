# ADR-0013: Drive layout and external backups

Status: Accepted (amended in part by ADR-0034 for `{BACKUP_HOST}` and by ADR-0101 for initial local Dell-only backup mode)
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

Backups must never share a drive with their data, and nothing may use the OS drive for caches or data (open question 14).

## Decision

All runtime data, caches, builds and temp files live on the second SSD. Backups go to an external target. The owner chose a network share or NAS on the home network.

## Alternatives considered

Backups on the OS drive (breaks the no-OS-drive rule). A second copy on the same drive (does not meet the different-drive rule). External USB drive or cloud storage.

## Consequences

The backup target needs encryption and a restore drill. The specification defines a backup-target interface with an acceptance test, since the NAS is not yet named.
