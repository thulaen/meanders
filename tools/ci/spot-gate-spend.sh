#!/usr/bin/env bash
# Monthly <= EUR 50/mo GCP Spot spend ledger and guard (ADR-0104, ADR-0105).
# Tracks 80 GB pd-balanced base, Spot compute, and ephemeral auto-delete disks.
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-29-022
set -eu
export LC_ALL=C.UTF-8

DATA_ROOT=${MEANDERS_DATA_ROOT:-/srv/data/meanders}
SHARD_COST_EUR=${MEANDERS_SPOT_SHARD_COST_EUR:-0.10}
DISK_COST_EUR=${MEANDERS_SPOT_EPHEMERAL_DISK_COST_EUR:-0.02}

die() { echo "spot-gate-spend: $1" >&2; exit "${2:-2}"; }

default_spend_file() {
  local ym; ym=$(date -u +%Y-%m)
  printf '%s\n' "${MEANDERS_SPEND_FILE:-${DATA_ROOT}/logs/gcp-spend-${ym}.json}"
}

init_spend_ledger() {
  local sf=$1 dir tmp ym ts
  dir=$(dirname "$sf"); mkdir -p "$dir" || die "cannot create dir: $dir"
  chmod 0755 "$dir" 2>/dev/null || true
  [ -f "$sf" ] && return 0
  ym=$(date -u +%Y-%m); ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  tmp=$(mktemp "${dir}/.spend.XXXXXX")
  jq -n --arg ym "$ym" --arg ts "$ts" '{
    schema_version: 1, month: $ym, currency: "EUR", base_disk_gb: 80,
    base_disk_type: "pd-balanced", base_disk_eur: 8.00, compute_eur: 0.00,
    ephemeral_disk_eur: 0.00, total_eur: 8.00, warn_threshold_eur: 35.00,
    hard_stop_eur: 45.00, monthly_cap_eur: 50.00, runs: 0, updated_at: $ts
  }' > "$tmp"
  chmod 0644 "$tmp"; mv -f "$tmp" "$sf"
}

eur_to_cents() {
  awk -v v="$1" 'BEGIN {
    if (v !~ /^[0-9]+(\.[0-9]+)?$/) exit 1; printf "%d\n", int(v*100 + 0.5)
  }'
}

cmd_check_locked() {
  local sf=$1 allow_fb=${2:-0} dry_run=${3:-0} tot cents
  if [ "$dry_run" -eq 1 ] && [ ! -f "$sf" ]; then tot="8.00"
  else
    [ "$dry_run" -eq 1 ] || init_spend_ledger "$sf"
    tot=$(jq -er '.total_eur' "$sf" 2>/dev/null) || die "malformed spend: $sf"
  fi
  cents=$(eur_to_cents "$tot") || die "invalid total_eur: $tot"
  if [ "$cents" -ge 4500 ]; then
    echo "run-spot-gate: spend ${tot} EUR >= 45.00 EUR hard stop" >&2
    echo "run-spot-gate: recommend --allow-dell-fallback" >&2
    [ "$allow_fb" -eq 1 ] && { printf 'dell-ci\n'; return 0; }
    exit 3
  elif [ "$cents" -ge 3500 ]; then
    echo "WARNING: monthly Spot spend ${tot} EUR >= 35.00 EUR (cap 50)" >&2
  fi
  printf 'spot-vm\n'
}

cmd_record_locked() {
  local sf=$1 n_all=${2:-0} n_eph=${3:-0} dir tmp ts
  [ "$n_all" -gt 0 ] || return 0
  init_spend_ledger "$sf"
  dir=$(dirname "$sf"); ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  tmp=$(mktemp "${dir}/.spend.XXXXXX")
  jq --argjson na "$n_all" --argjson ne "$n_eph" \
     --argjson sc "$SHARD_COST_EUR" --argjson dc "$DISK_COST_EUR" \
     --arg ts "$ts" '
    (.compute_eur + ($na * $sc)) as $nc |
    (.ephemeral_disk_eur + ($ne * $dc)) as $nd |
    .compute_eur = (($nc * 100 | round) / 100) |
    .ephemeral_disk_eur = (($nd * 100 | round) / 100) |
    .total_eur = (((.base_disk_eur + $nc + $nd) * 100 | round) / 100) |
    .runs = ((.runs // 0) + 1) | .updated_at = $ts
  ' "$sf" > "$tmp"
  chmod 0644 "$tmp"; mv -f "$tmp" "$sf"
}

main() {
  local cmd=${1:-} sf dir rc=0
  [ -n "$cmd" ] || die "usage: spot-gate-spend.sh <cmd>"
  shift; sf=$(default_spend_file)
  if [ "$cmd" = "check" ] && [ "${2:-0}" -eq 1 ] && [ ! -f "$sf" ]; then
    cmd_check_locked "$sf" "${1:-0}" 1; return 0
  fi
  dir=$(dirname "$sf"); mkdir -p "$dir" || die "cannot create dir: $dir"
  chmod 0755 "$dir" 2>/dev/null || true
  exec 9>"${sf}.lock"
  flock -x 9
  case "$cmd" in
    check) cmd_check_locked "$sf" "${1:-0}" "${2:-0}" || rc=$? ;;
    record) cmd_record_locked "$sf" "${1:-0}" "${2:-0}" || rc=$? ;;
    *) flock -u 9; die "unknown subcommand: $cmd" ;;
  esac
  flock -u 9
  return "$rc"
}

main "$@"
