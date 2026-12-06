#!/usr/bin/env bash
# Horizontal zero-wave 32-vCPU Spot VM fleet runner (ADR-0102, ADR-0104).
# Enforces <= EUR 50/mo spend guard, 80% disk guard, 5m auto-shutdown timers,
# <= 3m target / 5m hard block budget, and four-sink redacted reporting.
# REQ: REQ-04-078
# REQ: REQ-04-079
# REQ: REQ-15-123
# REQ: REQ-15-124
# REQ: REQ-20-029
# REQ: REQ-23-095
# REQ: REQ-23-096
# REQ: REQ-29-021
# REQ: REQ-29-022
# REQ: REQ-29-024
set -eu
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd)
REPORT_BIN="${HERE}/spot-gate-report.sh"
SPEND_BIN="${HERE}/spot-gate-spend.sh"
DATA_ROOT=${MEANDERS_DATA_ROOT:-/srv/data/meanders}
SDK_GCLOUD="/srv/data/meanders/tools/google-cloud-sdk/bin/gcloud"
GCLOUD_BIN=${MEANDERS_GCLOUD_BIN:-$SDK_GCLOUD}
GH_BIN=${MEANDERS_GH_BIN:-gh}
GCP_PROJECT=${MEANDERS_GCP_PROJECT:-}
GCP_ZONE=${MEANDERS_GCP_ZONE:-europe-west2-a}
REPO_PLACEHOLDER='{GITHUB_REPO}'
REPO=${MEANDERS_GITHUB_REPO:-$REPO_PLACEHOLDER}
WARN_SECS=${MEANDERS_SPOT_WARN_SECS:-180}
HARD_SECS=${MEANDERS_SPOT_HARD_SECS:-300}

STAGE="B1"; SHARD="S1"; SHARDS_JSON=""; SHARD_CMD=""; RUN_ID=""
MOCK_DIR=""; DRY_RUN=0; ALLOW_DELL_FALLBACK=0; MODE="spot-vm"
WORK_DIR=""; VMS_STOPPED=0; CLEANED_UP=0; SHARD_COUNT=0

die() { echo "run-spot-gate: $1" >&2; exit "${2:-2}"; }

usage() {
  printf '%s\n' \
    "Usage: run-spot-gate.sh [--shard id] [--shards-json spec] [--cmd cmd]" \
    "  [--stage B1..B5] [--project id] [--zone z] [--run-id id] [--dry-run]" \
    "  [--mock-dir d] [--repo o/r] [--warn-secs n] [--hard-secs n]" \
    "  [--allow-dell-fallback]"
}
need_val() { [ "$1" -ge 2 ] || die "missing value for $2"; }
parse_args() {
  while [ $# -gt 0 ]; do case "$1" in
    --shard) need_val $# "$1"; SHARD=$2; shift 2 ;;
    --shards-json) need_val $# "$1"; SHARDS_JSON=$2; shift 2 ;;
    --cmd) need_val $# "$1"; SHARD_CMD=$2; shift 2 ;;
    --stage) need_val $# "$1"; STAGE=$2; shift 2 ;;
    --project) need_val $# "$1"; GCP_PROJECT=$2; shift 2 ;;
    --zone) need_val $# "$1"; GCP_ZONE=$2; shift 2 ;;
    --run-id) need_val $# "$1"; RUN_ID=$2; shift 2 ;;
    --mock-dir) need_val $# "$1"; MOCK_DIR=$2; shift 2 ;;
    --repo) need_val $# "$1"; REPO=$2; shift 2 ;;
    --warn-secs) need_val $# "$1"; WARN_SECS=$2; shift 2 ;;
    --hard-secs) need_val $# "$1"; HARD_SECS=$2; shift 2 ;;
    --allow-dell-fallback) ALLOW_DELL_FALLBACK=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;; *) die "unknown option: $1" ;;
  esac; done
}

init_env() {
  local def_id tmp_base
  command -v jq >/dev/null 2>&1 || die "jq is required"
  [ -x "$REPORT_BIN" ] || die "missing: $REPORT_BIN"
  [ -x "$SPEND_BIN" ] || die "missing: $SPEND_BIN"
  case "$STAGE" in B1|B2|B3|B4|B5) ;; *) die "invalid --stage: $STAGE" ;; esac
  [[ "$WARN_SECS" =~ ^[1-9][0-9]*$ ]] || die "invalid --warn-secs"
  [[ "$HARD_SECS" =~ ^[1-9][0-9]*$ ]] || die "invalid --hard-secs"
  [ "$WARN_SECS" -lt "$HARD_SECS" ] || die "warn-secs must be < hard-secs"
  if [ -n "$MOCK_DIR" ]; then
    [ -d "$MOCK_DIR" ] || die "missing --mock-dir: $MOCK_DIR"
    export PATH="${MOCK_DIR}:${PATH}"
    [ -z "${MEANDERS_GCLOUD_BIN+x}" ] && [ -x "${MOCK_DIR}/gcloud" ] \
      && GCLOUD_BIN="${MOCK_DIR}/gcloud"
    [ -z "${MEANDERS_GH_BIN+x}" ] && [ -x "${MOCK_DIR}/gh" ] \
      && GH_BIN="${MOCK_DIR}/gh"
  fi
  export MEANDERS_GH_BIN="$GH_BIN" MEANDERS_GITHUB_REPO="$REPO"
  export MEANDERS_GCP_PROJECT="$GCP_PROJECT"
  def_id="spot-$(date -u +%Y%m%dT%H%M%SZ)-$$"
  [ -n "$RUN_ID" ] || RUN_ID="${MEANDERS_RUN_ID:-$def_id}"
  tmp_base=${TMPDIR:-${DATA_ROOT}/tmp}
  mkdir -p "$tmp_base" || die "cannot create tmp dir: $tmp_base"
  WORK_DIR=$(mktemp -d "${tmp_base}/spot-gate.XXXXXX")
  trap 'cleanup_all' EXIT
}

load_shards() {
  local raw i sid
  if [ -n "$SHARDS_JSON" ]; then
    [ -f "$SHARDS_JSON" ] && raw=$(cat "$SHARDS_JSON") || raw=$SHARDS_JSON
    printf '%s' "$raw" | jq -e 'type == "array" and length >= 1' \
      >/dev/null 2>&1 || die "invalid --shards-json (expect non-empty array)"
    printf '%s' "$raw" | jq -c --arg def "${SHARD_CMD:-true}" \
      '[.[]|if type=="string" then {id:.,cmd:$def,mods:0}
        else {id:(.id//""),cmd:(.cmd//$def),
          mods:((.modules//[])|length)} end]' > "${WORK_DIR}/shards.json"
  else
    jq -n -c --arg id "$SHARD" --arg cmd "${SHARD_CMD:-true}" \
      '[{id: $id, cmd: $cmd}]' > "${WORK_DIR}/shards.json"
  fi
  SHARD_COUNT=$(jq 'length' "${WORK_DIR}/shards.json")
  [ "$SHARD_COUNT" -ge 1 ] && [ "$SHARD_COUNT" -le 6 ] \
    || die "shard count $SHARD_COUNT exceeds N <= 6 (192 vCPU cap)"
  jq -e --argjson m "${MEANDERS_SPOT_MAX_MODULES:-3}" 'all(.[]; .mods <= $m)' \
    "${WORK_DIR}/shards.json" >/dev/null \
    || die "shard exceeds max modules per VM (split the shard)"
  for ((i = 0; i < SHARD_COUNT; i++)); do
    sid=$(jq -r ".[$i].id" "${WORK_DIR}/shards.json")
    [[ "$sid" =~ ^[A-Za-z0-9_-]{1,32}$ ]] || die "invalid shard id: $sid"
  done
}

check_spend_guard() {
  MODE=$("$SPEND_BIN" check "$ALLOW_DELL_FALLBACK" "$DRY_RUN")
}

record_spend() {
  local n_all=0 n_eph=0 vm f
  [ "$DRY_RUN" -eq 0 ] && [ "$MODE" = "spot-vm" ] || return 0
  for f in "${WORK_DIR}"/vm-*.started; do
    [ -f "$f" ] || continue
    vm=$(cat "$f"); n_all=$((n_all + 1))
    case "$vm" in meanders-spot-shard-*) n_eph=$((n_eph + 1)) ;; esac
  done
  "$SPEND_BIN" record "$n_all" "$n_eph"
}

get_disk_used_pct() {
  local v=${MEANDERS_DISK_USED_PCT:-} tgt=$DATA_ROOT
  [ -n "$v" ] && { printf '%s\n' "$v"; return; }
  [ -d "$tgt" ] || tgt="."; df -P "$tgt" | awk 'NR==2{gsub(/%/,"",$5);print $5}'
}

check_disk_guard() {
  local pct guard_bin=${MEANDERS_DISK_GUARD_BIN:-}
  pct=$(get_disk_used_pct)
  [[ "$pct" =~ ^[0-9]+$ ]] || die "invalid disk usage reading: $pct" 4
  [ "$pct" -lt 80 ] && return 0
  echo "WARNING: meanders-disk-guard usage ${pct}% >= 80%" >&2
  if [ -n "$guard_bin" ] && [ -x "$guard_bin" ]; then "$guard_bin" >&2 || true
  elif command -v meanders-disk-guard >/dev/null 2>&1; then
    meanders-disk-guard >&2 || true
  fi
  pct=$(get_disk_used_pct)
  [ "$pct" -lt 80 ] || die "meanders-disk-guard blocked (${pct}% >= 80%)" 4
}

prepare_clean_archive() {
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git archive --format=tar.gz HEAD -o "${WORK_DIR}/clean-src.tar.gz" \
      || die "git archive clean-room snapshot failed"
  fi
}

build_startup_script() {
  printf '%s\n' '#!/usr/bin/env bash' 'set -eu' \
    '# 5-minute (300s) idle shutdown + 80% disk guard' \
    'touch /run/meanders-active' \
    'systemd-run --on-boot=1min --on-unit-active=1min \' \
    '  --unit=meanders-idle-shutdown \' \
    '  bash -c "find /run/meanders-active -mmin +5 | grep -q . && poweroff"' \
    'if command -v meanders-disk-guard >/dev/null 2>&1; then' \
    '  meanders-disk-guard || true' 'fi'
}

stop_or_delete_vm() {
  local vm=$1 action="delete" attempt
  [ "$vm" = "meanders-spot-bench" ] && action="stop"
  for attempt in 1 2; do
    if "$GCLOUD_BIN" compute instances "$action" "$vm" \
        --project="$GCP_PROJECT" --zone="$GCP_ZONE" --quiet \
        >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  echo "run-spot-gate: ERROR failed to $action $vm" >&2
  return 1
}

stop_fleet_vms() {
  local vm f pid rc=0
  [ "$VMS_STOPPED" -eq 0 ] || return 0
  VMS_STOPPED=1
  trap '' INT TERM
  [ -n "$WORK_DIR" ] && [ -d "$WORK_DIR" ] || return 0
  for f in "${WORK_DIR}"/pid-*; do
    [ -f "$f" ] || continue
    pid=$(cat "$f" 2>/dev/null || true)
    if [ -n "$pid" ]; then
      pkill -TERM -P "$pid" 2>/dev/null || true
      kill -TERM "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
  done
  if [ "$DRY_RUN" -eq 0 ] && [ "$MODE" = "spot-vm" ]; then
    for f in "${WORK_DIR}"/vm-*.name; do
      [ -f "$f" ] || continue
      vm=$(cat "$f")
      stop_or_delete_vm "$vm" || rc=1
    done
    record_spend || true
  fi
  return "$rc"
}

cleanup_all() {
  [ "$CLEANED_UP" -eq 0 ] || return 0
  CLEANED_UP=1; stop_fleet_vms || true
  [ -n "$WORK_DIR" ] && [ -d "$WORK_DIR" ] && rm -rf "$WORK_DIR"; }
on_signal() { trap '' INT TERM; cleanup_all; exit "$1"; }

provision_vm() {
  local idx=$1 vm=$2 sf="${WORK_DIR}/startup-${1}.sh"
  printf '%s\n' "$vm" > "${WORK_DIR}/vm-${idx}.name"
  if [ "$idx" -eq 1 ]; then
    "$GCLOUD_BIN" compute instances start "$vm" \
      --project="$GCP_PROJECT" --zone="$GCP_ZONE" --quiet
  else
    build_startup_script > "$sf"
    "$GCLOUD_BIN" compute instances create "$vm" \
      --project="$GCP_PROJECT" --zone="$GCP_ZONE" \
      --machine-type="${MEANDERS_SPOT_MACHINE_TYPE:-e2-custom-32-65536}" \
      --provisioning-model=SPOT --instance-termination-action=DELETE \
      --max-run-duration=10m --boot-disk-size=80GB \
      --boot-disk-type=pd-balanced --boot-disk-auto-delete \
      --metadata-from-file="startup-script=${sf}" \
      --metadata="idle-timeout-sec=300,disk-guard-pct=80" --quiet
  fi
  printf '%s\n' "$vm" > "${WORK_DIR}/vm-${idx}.started"
}

write_shard_result() {
  jq -n -c --arg sid "$2" --arg vm "$3" --argjson rc "$4" --argjson el "$5" \
    --arg st "$6" --arg ec "$7" --arg fc "$8" --arg sum "$9" \
    '{shard_id:$sid,vm:$vm,rc:$rc,elapsed:$el,status:$st,error_code:$ec,
      failure_class:$fc,summary:$sum}' > "${WORK_DIR}/res-${1}.json"
}

spot_thread_env() {
  local gf=${MEANDERS_SPOT_GRADLE_FLAGS:-} vc="/var/cache/meanders"
  [ -n "$gf" ] || gf='-PtestForks=4 -PjunitThreads=8 -PpitestThreads=32'
  printf 'export MEANDERS_SPOT_GRADLE_FLAGS="%s" ' "$gf"
  printf 'MEANDERS_SPOT_STRYKER_FLAGS="%s" ' \
    "${MEANDERS_SPOT_STRYKER_FLAGS:---concurrency 24}"
  printf 'MEANDERS_SPOT_SHELL_MUT_JOBS="%s" ' \
    "${MEANDERS_SPOT_SHELL_MUT_JOBS:-32}"
  printf 'MEANDERS_SPOT_INFECTION_FLAGS="%s" ' \
    "${MEANDERS_SPOT_INFECTION_FLAGS:---threads=32}"
  printf 'MEANDERS_SPOT_PLAYWRIGHT_FLAGS="%s" ' \
    "${MEANDERS_SPOT_PLAYWRIGHT_FLAGS:---workers=16}"
  printf 'MEANDERS_SPOT_VITEST_FLAGS="%s"; ' \
    "${MEANDERS_SPOT_VITEST_FLAGS:---maxWorkers=32}"
  printf 'if [ -d %s ]; then export GRADLE_USER_HOME="%s/gradle" ' \
    "$vc" "$vc"
  printf 'npm_config_cache="%s/npm" COMPOSER_CACHE_DIR="%s/composer" ' \
    "$vc" "$vc"
  printf 'PLAYWRIGHT_BROWSERS_PATH="%s/playwright" ' "$vc"
  printf 'INFER_HOME="%s/infer"; fi; ' "$vc"
}

exec_shard_cmd() {
  local idx=$1 vm=$2 cmd=$3 rcmd te
  if [ "$MODE" = "dell-ci" ]; then
    timeout --kill-after=2 "$HARD_SECS" bash -c "$cmd" \
      >"${WORK_DIR}/out-${idx}.log" 2>&1; return $?
  fi
  te=$(spot_thread_env)
  rcmd="${te}if command -v meanders-disk-guard >/dev/null 2>&1; then"
  rcmd="${rcmd} meanders-disk-guard || exit 4; fi; ${cmd}"
  [ -z "${MEANDERS_GCLOUD_RAW_CMD:-}" ] || [ -z "$MOCK_DIR" ] || rcmd=$cmd
  timeout --kill-after=2 "$HARD_SECS" "$GCLOUD_BIN" compute ssh "$vm" \
    --project="$GCP_PROJECT" --zone="$GCP_ZONE" --quiet \
    --command="$rcmd" >"${WORK_DIR}/out-${idx}.log" 2>&1
}

run_one_shard() {
  local idx=$1 sid=$2 cmd=$3 vm t0 t1 el rc=0 st ec fc sum
  if [ "$MODE" = "dell-ci" ]; then vm="dell-local"
  elif [ "$idx" -eq 1 ]; then vm="meanders-spot-bench"
  else vm="meanders-spot-shard-${idx}"; fi
  if [ "$MODE" = "spot-vm" ] && ! provision_vm "$idx" "$vm" \
      >"${WORK_DIR}/prov-${idx}.log" 2>&1; then
    sum=$(cat "${WORK_DIR}/prov-${idx}.log")
    write_shard_result "$idx" "$sid" "$vm" 1 0 "FAIL" \
      "SPOT_PROVISION_FAILED" "transient" "$sum"
    return 0
  fi
  t0=$(date -u +%s); exec_shard_cmd "$idx" "$vm" "$cmd" || rc=$?
  t1=$(date -u +%s)
  el=$((t1 - t0))
  [ -z "$MOCK_DIR" ] || el=${MEANDERS_MOCK_ELAPSED_SECS:-$el}
  if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ] || [ "$el" -ge "$HARD_SECS" ]; then
    st="FAIL"; ec="BLOCK_BUDGET_EXCEEDED"; fc="resource_exhaustion"
    sum="Shard ${sid} hit ${el}s >= ${HARD_SECS}s BLOCK_BUDGET_EXCEEDED"
  elif [ "$rc" -ne 0 ]; then
    st="FAIL"; ec="SPOT_GATE_FAILED"; fc="internal_defect"
    [ "$MODE" = "dell-ci" ] && ec="DELL_GATE_FAILED"
    sum=$(tail -n 5 "${WORK_DIR}/out-${idx}.log" | tr '\n' ' ')
  else
    st="PASS"; ec="OK"; fc="none"; sum="ok"
  fi
  write_shard_result "$idx" "$sid" "$vm" "$rc" "$el" "$st" "$ec" "$fc" "$sum"
}

launch_fleet_and_wait() {
  local i idx sid cmd pid
  local -a pids=()
  for ((i = 0; i < SHARD_COUNT; i++)); do
    idx=$((i + 1))
    sid=$(jq -r ".[$i].id" "${WORK_DIR}/shards.json")
    cmd=$(jq -r ".[$i].cmd" "${WORK_DIR}/shards.json")
    run_one_shard "$idx" "$sid" "$cmd" &
    pid=$!; printf '%s\n' "$pid" > "${WORK_DIR}/pid-${idx}"
    pids+=("$pid")
  done
  for pid in "${pids[@]}"; do wait "$pid" || true; done
}

print_dry_run() {
  local i idx sid vm
  printf 'DRY-RUN mode=%s stage=%s zone=%s shards=%s warn=%ss hard=%ss\n' \
    "$MODE" "$STAGE" "$GCP_ZONE" "$SHARD_COUNT" "$WARN_SECS" "$HARD_SECS"
  for ((i = 0; i < SHARD_COUNT; i++)); do
    idx=$((i + 1)); sid=$(jq -r ".[$i].id" "${WORK_DIR}/shards.json")
    local act="delete"
    [ "$idx" -eq 1 ] && { vm="meanders-spot-bench"; act="stop"; } \
      || vm="meanders-spot-shard-${idx}"
    [ "$MODE" = "dell-ci" ] && { vm="dell-local"; act="local"; }
    printf '  shard=%s vm=%s provisioning=SPOT %s=10m idle=300s\n' \
      "$sid" "$vm" "$act"
  done
}

verify_shard_results() {
  local i idx sid rf
  for ((i = 0; i < SHARD_COUNT; i++)); do
    idx=$((i + 1)); sid=$(jq -r ".[$i].id" "${WORK_DIR}/shards.json")
    rf="${WORK_DIR}/res-${idx}.json"
    if [ ! -f "$rf" ] || ! jq -e '.status' "$rf" >/dev/null 2>&1; then
      write_shard_result "$idx" "$sid" "unknown" 1 0 "FAIL" \
        "SPOT_GATE_FAILED" "internal_defect" "Shard ${sid} aborted"
    fi
  done
}

evaluate_and_report() {
  local f st sid el ec fc sum has_fail=0 has_budget=0
  local -a fail_files=()
  verify_shard_results
  for f in "${WORK_DIR}"/res-*.json; do
    [ -f "$f" ] || continue
    st=$(jq -r '.status' "$f"); sid=$(jq -r '.shard_id' "$f")
    el=$(jq -r '.elapsed' "$f"); ec=$(jq -r '.error_code' "$f")
    if [ "$st" = "PASS" ] && [ "$el" -gt "$WARN_SECS" ]; then
      echo "WARNING: shard ${sid} took ${el}s (> ${WARN_SECS}s target," \
        "<= ${HARD_SECS}s cap); recommend splitting another shard" >&2
    elif [ "$st" != "PASS" ]; then
      has_fail=1; fail_files+=("$f")
      [ "$ec" = "BLOCK_BUDGET_EXCEEDED" ] && has_budget=1
    fi
  done
  if [ "$has_fail" -eq 0 ]; then
    "$REPORT_BIN" pass --run-id "$RUN_ID"; return
  fi
  for f in "${fail_files[@]}"; do
    sid=$(jq -r '.shard_id' "$f"); ec=$(jq -r '.error_code' "$f")
    fc=$(jq -r '.failure_class' "$f"); sum=$(jq -r '.summary' "$f")
    "$REPORT_BIN" fail --run-id "$RUN_ID" --stage "$STAGE" --source "$MODE" \
      --error-code "$ec" --failure-class "$fc" --shard "$sid" \
      --summary "$sum" --repo "$REPO"
  done
  [ "$has_budget" -eq 1 ] && return 5; return 1
}

main() {
  parse_args "$@"; init_env; load_shards
  check_spend_guard; check_disk_guard
  [ "$DRY_RUN" -eq 1 ] && { print_dry_run; exit 0; }
  if [ "$MODE" = "spot-vm" ]; then
    [ -n "$GCP_PROJECT" ] || die "MEANDERS_GCP_PROJECT or --project required"
    [ -x "$GCLOUD_BIN" ] || command -v "$GCLOUD_BIN" >/dev/null 2>&1 \
      || die "gcloud not found: $GCLOUD_BIN"
  fi
  trap 'on_signal 130' INT; trap 'on_signal 143' TERM
  prepare_clean_archive; launch_fleet_and_wait
  local stop_rc=0 eval_rc=0
  stop_fleet_vms || stop_rc=$?; evaluate_and_report || eval_rc=$?
  [ "$eval_rc" -ne 0 ] && return "$eval_rc"; return "$stop_rc"
}
main "$@"
