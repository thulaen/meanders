---
name: storage-backup-review
description: Use when a staged change touches storage paths, caches, drive management, or pgBackRest backups to verify /srv/data placement and PITR safety.
---

# Storage and backup review

Run this review whenever the staged change touches filesystem paths, build
caches, drive-move workflows, or pgBackRest backup/restore logic. Read the
whole staged diff first (`git diff --cached`). Don't edit files during a
review. Report findings only.

## Checklist

* Every build cache, temp file, package store, model file, and runtime data
  directory resolves to `/srv/data` — zero writes to the OS drive.
* Drives are identified by stable volume/filesystem ID, never fragile mount
  letters or paths.
* Full-disk or drive-failure mid-job pauses safely with zero data corruption
  and triggers free-space alerts.
* Backups (pgBackRest PITR) target `{BACKUP_HOST}` (ADR-0013, ADR-0034),
  never the same drive as runtime data, and are encrypted at rest.
* Database migrations during updates take an automatic backup first.

## What blocks

Any OS-drive cache/temp path, backup written to the runtime data drive, or
unprotected full-disk write path is blocking.

## Output

Report each finding with the file, the line, the problem and a fix. End with
exactly one line:

`REVIEW storage-backup-review: PASS` when there are no blocking findings, or
`REVIEW storage-backup-review: FAIL (<count> blocking)` otherwise.

A review that did not read the whole diff must not report PASS.

Record PASS verdicts in the diff-bound review receipt with
`tools/hooks/review-receipt.sh record` before committing (ADR-0085).
