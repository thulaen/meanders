#!/usr/bin/env bash
# Monthly <= EUR 50/mo AWS CodeBuild spend ledger and guard (ADR-0107).
# Tracks 2XLARGE (ceil mins) and Lambda (per-second) compute in EUR.
# REQ: REQ-04-079
# REQ: REQ-04-080
# REQ: REQ-29-024
set -eu; export LC_ALL=C.UTF-8
DATA_ROOT=${MEANDERS_DATA_ROOT:-/srv/data/meanders}
SOFT_EUR=${MEANDERS_CODEBUILD_SOFT_WARN_EUR:-35}
HARD_EUR=${MEANDERS_CODEBUILD_HARD_CUTOFF_EUR:-45}
CAP_EUR=${MEANDERS_CODEBUILD_MONTHLY_CAP_EUR:-50}
RATE_2XL=${MEANDERS_CB_2XL_EUR_PER_MIN:-0.14}
RATE_LAM=${MEANDERS_CB_LAMBDA_EUR_PER_SEC:-0.0005}
die() { echo "codebuild-spend: $1" >&2; exit "${2:-2}"; }
valid_dec() { [[ "$1" =~ ^(0|[1-9][0-9]*)(\.[0-9]+)?$ ]]; }
default_spend_file() {
  local ym; ym=$(date -u +%Y-%m)
  printf '%s\n' "${MEANDERS_SPEND_FILE:-${DATA_ROOT}/logs/aws-spend-${ym}.json}"
}
eur_to_cents() {
  awk -v v="$1" 'BEGIN { if (v !~ /^(0|[1-9][0-9]*)(\.[0-9]+)?$/) exit 1
    printf "%d\n", int(v*100 + 0.5) }'
}

init_ledger() {
  local sf=$1 dir tmp ym ts
  dir=$(dirname "$sf"); mkdir -p "$dir" || die "cannot create dir: $dir"
  chmod 0755 "$dir" 2>/dev/null || true
  [ -f "$sf" ] && return 0
  ym=$(date -u +%Y-%m); ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  tmp=$(mktemp "${dir}/.spend.XXXXXX") || die "cannot create temp file"
  jq -n --arg ym "$ym" --arg ts "$ts" \
    --argjson sw "$SOFT_EUR" --argjson hc "$HARD_EUR" --argjson mc "$CAP_EUR" '
    {schema_version:1,month:$ym,currency:"EUR",compute_2xl_eur:0.0,
     compute_lambda_eur:0.0,total_eur:0.0,billed_minutes_2xl:0,
     billed_seconds_lambda:0,soft_warn_eur:$sw,hard_cutoff_eur:$hc,
     monthly_cap_eur:$mc,runs:0,updated_at:$ts}' > "$tmp" \
    || { rm -f "$tmp"; die "ledger init failed"; }
  chmod 0644 "$tmp"; mv -f "$tmp" "$sf"
}

eval_check() {
  local sf=$1 fb=$2 dry=$3 tot cents sc hc mc
  sc=$(eur_to_cents "$SOFT_EUR") || die "invalid soft warn"
  hc=$(eur_to_cents "$HARD_EUR") || die "invalid hard cutoff"
  mc=$(eur_to_cents "$CAP_EUR") || die "invalid monthly cap"
  [ "$sc" -lt "$hc" ] && [ "$hc" -lt "$mc" ] || die "invalid spend thresholds"
  if [ "$dry" -eq 1 ] && [ ! -f "$sf" ]; then tot="0.00"
  else
    [ "$dry" -eq 1 ] || init_ledger "$sf"
    tot=$(jq -er '.total_eur' "$sf" 2>/dev/null) || die "malformed spend: $sf"
  fi
  cents=$(eur_to_cents "$tot") || die "invalid total_eur: $tot"
  if [ "$cents" -ge "$hc" ]; then
    echo "codebuild-spend: spend ${tot} EUR >= ${HARD_EUR} EUR cutoff" >&2
    if [ "$fb" -eq 1 ]; then printf 'dell-ci\n'; return 0; fi
    echo "codebuild-spend: recommend --allow-dell-fallback" >&2; return 3
  elif [ "$cents" -ge "$sc" ]; then
    echo "WARNING: AWS CodeBuild spend ${tot} EUR >= ${SOFT_EUR} EUR" \
      "(cap ${CAP_EUR})" >&2
  fi
  printf 'codebuild\n'
}

cmd_record() {
  local sf=$1 kind=$2 secs=$3 dir tmp ts mins=0 lsec=0
  [ "$secs" -gt 0 ] || return 0
  valid_dec "$RATE_2XL" && valid_dec "$RATE_LAM" || die "invalid rate"
  [ "$kind" = "2xlarge" ] && mins=$(( (secs + 59) / 60 )) || lsec=$secs
  init_ledger "$sf"; dir=$(dirname "$sf"); ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  tmp=$(mktemp "${dir}/.spend.XXXXXX") || die "cannot create temp file"
  jq --argjson m "$mins" --argjson s "$lsec" --argjson r2 "$RATE_2XL" \
     --argjson rl "$RATE_LAM" --arg ts "$ts" '
    (.compute_2xl_eur + ($m * $r2)) as $n2 |
    (.compute_lambda_eur + ($s * $rl)) as $nl |
    .compute_2xl_eur = (($n2 * 10000 | round) / 10000) |
    .compute_lambda_eur = (($nl * 10000 | round) / 10000) |
    .billed_minutes_2xl = ((.billed_minutes_2xl // 0) + $m) |
    .billed_seconds_lambda = ((.billed_seconds_lambda // 0) + $s) |
    .total_eur = ((($n2 + $nl) * 10000 | round) / 10000) |
    .runs = ((.runs // 0) + 1) | .updated_at = $ts
  ' "$sf" > "$tmp" || { rm -f "$tmp"; die "malformed spend: $sf"; }
  chmod 0644 "$tmp"; mv -f "$tmp" "$sf"
}

main() {
  local cmd=${1:-} sf dir rc=0 fb=0 dry=0 kind="2xlarge" secs=0
  [ -n "$cmd" ] || die "usage: codebuild-spend.sh <check|record> [opts]"
  shift; sf=$(default_spend_file)
  while [ $# -gt 0 ]; do case "$1" in
    --allow-dell-fallback) fb=1; shift ;;
    --dry-run) dry=1; shift ;;
    --compute) [ $# -ge 2 ] || die "missing --compute"; kind=$2; shift 2 ;;
    --seconds) [ $# -ge 2 ] || die "missing --seconds"; secs=$2; shift 2 ;;
    *) die "unknown option: $1" ;;
  esac; done
  case "$kind" in 2xlarge|lambda) ;; *) die "invalid --compute: $kind" ;; esac
  [[ "$secs" =~ ^(0|[1-9][0-9]*)$ ]] || die "invalid --seconds: $secs"
  if [ "$dry" -eq 1 ]; then
    case "$cmd" in
      check) eval_check "$sf" "$fb" 1; return ;;
      record) printf 'DRY-RUN record compute=%s seconds=%s\n' "$kind" "$secs"
        return ;;
      *) die "unknown subcommand: $cmd" ;;
    esac
  fi
  dir=$(dirname "$sf"); mkdir -p "$dir" || die "cannot create dir: $dir"
  chmod 0755 "$dir" 2>/dev/null || true; exec 9>"${sf}.lock"; flock -x 9
  case "$cmd" in
    check) eval_check "$sf" "$fb" 0 || rc=$? ;;
    record) cmd_record "$sf" "$kind" "$secs" || rc=$? ;;
    *) flock -u 9; die "unknown subcommand: $cmd" ;;
  esac
  flock -u 9; return "$rc"
}
main "$@"
