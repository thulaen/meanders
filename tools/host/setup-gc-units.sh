#!/usr/bin/env bash
# Writes the weekly Docker/Testcontainers GC service and timer.
# REQ: REQ-04-076
#
# Seven-day retention for build cache, containers and images comes
# from meanders-ctl gc (ADR-0011). Labeled volumes are pruned when
# unused; unlabeled volumes are never touched, so service data is
# safe. harden-os.sh enables the timer.
set -euo pipefail; export LC_ALL=C.UTF-8

ROOT=""
DATA_ROOT="/srv/data"
DRY_RUN=0
HERE=$(cd "$(dirname "$0")" && pwd -P)
REPO=$(cd "${HERE}/../.." && pwd -P)
while [ "$#" -gt 0 ]; do
  case "$1" in
    --root) [ "$#" -ge 2 ] || { echo "missing --root value" >&2
      exit 2; }; ROOT=$2; shift ;;
    --data-root) [ "$#" -ge 2 ] || { echo "missing --data-root" >&2
      exit 2; }; DATA_ROOT=$2; shift ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help)
      printf '%s\n' \
        "Usage: setup-gc-units.sh [--root DIR] [--data-root DIR]" \
        "  [--dry-run]"
      exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

case "$DATA_ROOT" in
  "") echo "refusing empty DATA_ROOT" >&2; exit 2 ;;
  /*) ;;
  *) echo "refusing relative DATA_ROOT" >&2; exit 2 ;;
esac
case "$ROOT" in
  "") ;;
  /*) case "$ROOT" in *..*) echo "refusing ROOT with .." >&2
        exit 2 ;; esac ;;
  *) echo "refusing relative ROOT" >&2; exit 2 ;;
esac
case "$DATA_ROOT" in
  /) echo "refusing DATA_ROOT=/" >&2; exit 2 ;;
  *..*) echo "refusing DATA_ROOT with .." >&2; exit 2 ;;
  *[!A-Za-z0-9_./+-]*) echo "refusing unsafe DATA_ROOT" >&2
    exit 2 ;;
esac

SD="${ROOT}/etc/systemd/system"
RUN="ExecStart=/usr/bin/env bash"
RUN+=" ${REPO}/tools/ctl/meanders-ctl.sh gc"

. "$(cd "$(dirname "$0")" && pwd -P)/lib-write.sh"

write_host_file "${SD}/meanders-gc.service" 0644 "$DRY_RUN" \
  "$(printf '%s\n' '# Managed by harden-os.sh (REQ-04-076)' \
    '[Unit]' \
    'Description=Meanders weekly Docker build and Testcontainers GC' \
    "RequiresMountsFor=${DATA_ROOT}" \
    'After=docker.service' 'Requires=docker.service' \
    '[Service]' 'Type=oneshot' \
    "Environment=MEANDERS_DATA_ROOT=${DATA_ROOT}" \
    "$RUN")"

write_host_file "${SD}/meanders-gc.timer" 0644 "$DRY_RUN" \
  "$(printf '%s\n' '# Managed by harden-os.sh (REQ-04-076)' \
    '[Unit]' \
    'Description=Meanders weekly GC timer (seven-day retention)' \
    '[Timer]' 'OnCalendar=Wed *-*-* 03:00:00' 'Persistent=true' \
    'RandomizedDelaySec=1h' \
    '[Install]' 'WantedBy=timers.target')"
