#!/usr/bin/env bash
# Dual 7-day age and 2 GB oldest-first compact CI artifact pruner (ADR-0107).
# Invoked on every run-codebuild-gate.sh run and daily meanders-ci-prune.timer.
# REQ: REQ-04-081
# REQ: REQ-29-025
set -eu
export LC_ALL=C.UTF-8

DATA_ROOT=${MEANDERS_DATA_ROOT:-/srv/data/meanders}
ART_DIR=${MEANDERS_CI_ARTIFACTS_DIR:-${DATA_ROOT}/ci-artifacts}
MAX_DAYS=${MEANDERS_CB_RETENTION_DAYS:-7}
CAP_GB=${MEANDERS_CB_ARTIFACT_CAP_GB:-2}
MAX_MB=""
DRY_RUN=0

die() { echo "codebuild-prune: $1" >&2; exit "${2:-2}"; }
need_val() { [ "$1" -ge 2 ] || die "missing value for $2"; }

parse_args() {
  while [ $# -gt 0 ]; do case "$1" in
    --dir) need_val $# "$1"; ART_DIR=$2; shift 2 ;;
    --max-days) need_val $# "$1"; MAX_DAYS=$2; shift 2 ;;
    --max-mb) need_val $# "$1"; MAX_MB=$2; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help)
      echo "Usage: codebuild-prune.sh [--dir d] [--max-days n] [--max-mb n]" \
        "[--dry-run]"
      exit 0 ;;
    *) die "unknown option: $1" ;;
  esac; done
  if [ -z "$MAX_MB" ]; then
    [[ "$CAP_GB" =~ ^[1-9][0-9]*$ ]] || die "invalid CAP_GB: $CAP_GB"
    MAX_MB=$((CAP_GB * 1024))
  fi
  [ -n "$ART_DIR" ] && [ "$ART_DIR" != "/" ] || die "unsafe --dir: $ART_DIR"
  [[ "$MAX_DAYS" =~ ^[1-9][0-9]*$ ]] || die "invalid --max-days: $MAX_DAYS"
  [[ "$MAX_MB" =~ ^[1-9][0-9]*$ ]] || die "invalid --max-mb: $MAX_MB"
}

remove_dir() {
  local reason=$1 d=$2
  if [ "$DRY_RUN" -eq 1 ]; then printf 'DRY-RUN prune(%s): %s\n' "$reason" "$d"
  else rm -rf -- "$d"; fi
}

prune_artifacts() {
  local now cutoff cap_kb total_kb=0 aged=0 sized=0 mt d bn sz entry
  local -a kept=()
  if [ ! -d "$ART_DIR" ]; then
    printf 'codebuild-prune: pruned_age=0 pruned_size=0 remaining_kb=0\n'
    return 0
  fi
  if [ "$DRY_RUN" -eq 0 ]; then exec 9>"${ART_DIR}/.prune.lock"; flock -x 9; fi
  now=${MEANDERS_NOW_EPOCH:-$(date -u +%s)}
  [[ "$now" =~ ^[0-9]+$ ]] || die "invalid MEANDERS_NOW_EPOCH: $now"
  cutoff=$((now - MAX_DAYS * 86400)); cap_kb=$((MAX_MB * 1024))
  while IFS=$'\t' read -r mt d; do
    [ -n "$d" ] && [ -d "$d" ] && [ ! -L "$d" ] || continue
    bn=$(basename -- "$d")
    case "$bn" in .*|*.tmp) continue ;; esac
    if [ "$mt" -lt "$cutoff" ]; then
      remove_dir "age" "$d"; aged=$((aged + 1))
    else
      sz=$(du -sk -- "$d" 2>/dev/null | awk '{print $1}')
      [[ "$sz" =~ ^[0-9]+$ ]] || continue
      total_kb=$((total_kb + sz)); kept+=("${sz}|${d}")
    fi
  done < <(
    for p in "$ART_DIR"/*; do
      [ -d "$p" ] && [ ! -L "$p" ] || continue
      mt=$(stat -c '%Y' -- "$p" 2>/dev/null) || continue
      printf '%s\t%s\n' "$mt" "$p"
    done | sort -t $'\t' -k1,1n -k2,2
  )
  for entry in "${kept[@]}"; do
    [ "$total_kb" -gt "$cap_kb" ] || break
    sz=${entry%%|*}; d=${entry#*|}
    remove_dir "size" "$d"; total_kb=$((total_kb - sz)); sized=$((sized + 1))
  done
  if [ "$DRY_RUN" -eq 0 ]; then flock -u 9; fi
  printf 'codebuild-prune: pruned_age=%s pruned_size=%s remaining_kb=%s\n' \
    "$aged" "$sized" "$total_kb"
}

parse_args "$@"
prune_artifacts
