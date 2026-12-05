#!/usr/bin/env bash
# Gap 236 rootless CI and meanders.slice cgroup v2 coordinator (B0.5-04).
# REQ: REQ-04-050
# REQ: REQ-04-076
# REQ: REQ-34-021
set -euo pipefail; export LC_ALL=C.UTF-8
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}" STATE_DIR="${MEANDERS_STATE_DIR:-}"
CAP_GB="${MEANDERS_CAP_GB:-13.0}" DAY_GB="${MEANDERS_DAY_JOB_CEILING_GB:-1.5}"
TEST_GB="${MEANDERS_TEST_STAGE_CEILING_GB:-2.4}"
HIGH_PCT="${MEANDERS_MEMORY_HIGH_PCT:-95}"
SLICE="${MEANDERS_CGROUP_PARENT:-meanders.slice}" CI_UID="${MEANDERS_CI_UID:-}"
MODE="day" BUDGET_GB="" DRY_RUN=0 FORCE=0 ROOT="" CMD=""
CAP_BYTES=0 CI_BYTES=0 CI_HIGH=0 M_BYTES=0 M_HIGH=0
LEASE_FILE="" LOCK_FILE="" LEASE_HELD=0 RUN_CMD=()
ok() { printf 'ci-slice-guard: OK   %s\n' "$1"; }
dry() { printf 'ci-slice-guard: DRY  %s\n' "$1"; }
die() { printf 'ci-slice-guard: ERR  %s\n' "$1" >&2; exit 1; }
gb_to_cgb() {
  local nm=$1 v=$2 lo=$3 hi=$4 w f="" c
  [[ $v =~ ^[0-9]+(\.[0-9]{1,2})?$ ]] || die "${nm} invalid GB: ${v}"
  w=${v%%.*}; if [[ $v == *.* ]]; then f=${v#*.}; fi
  while [ "${#f}" -lt 2 ]; do f="${f}0"; done
  c=$((10#$w * 100 + 10#$f))
  [ "$c" -ge "$lo" ] || die "${nm} below min: ${v}"
  [ "$c" -le "$hi" ] || die "${nm} above max: ${v}"
  printf '%s' "$c"
}
page_floor() { printf '%s' $(( ($1 / 4096) * 4096 )); }
parse_args() {
  local re='^/[A-Za-z0-9_./+-]+$'
  [ "$#" -ge 1 ] || die "usage: <enter|leave|run|status> [opts] [-- cmd]"
  CMD=$1; shift
  case "$CMD" in enter|leave|run|status) ;; *) die "unknown cmd: ${CMD}" ;; esac
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --force) FORCE=1; shift ;;
      --uid) [ "$#" -ge 2 ] || die "--uid requires value"; CI_UID=$2; shift 2 ;;
      --mode) [ "$#" -ge 2 ] || die "--mode requires value"; MODE=$2; shift 2 ;;
      --budget-gb) [ "$#" -ge 2 ] || die "--budget-gb needs value"
        BUDGET_GB=$2; shift 2 ;;
      --root) [ "$#" -ge 2 ] || die "--root requires a path"
        [ -d "$2" ] || die "missing root: $2"
        ROOT=$(cd -- "$2" && pwd -P); [ "$ROOT" != "/" ] || die "--root != /"
        [[ $ROOT =~ $re ]] || die "invalid root: ${ROOT}"; shift 2 ;;
      --) shift; RUN_CMD=("$@"); break ;;
      *) die "unknown option: $1" ;;
    esac
  done
}
chk_paths() {
  local re='^/[A-Za-z0-9_./+-]+$' sl='^[A-Za-z0-9_.-]+\.slice$'
  DATA_ROOT="${DATA_ROOT%/}"
  [[ $DATA_ROOT =~ $re ]] || die "invalid DATA_ROOT: ${DATA_ROOT}"
  case "$DATA_ROOT" in *..* ) die "DATA_ROOT contains .." ;; esac
  [ -n "$STATE_DIR" ] || STATE_DIR="${ROOT}${DATA_ROOT}/meanders/run"
  [[ $STATE_DIR =~ $re ]] || die "invalid STATE_DIR: ${STATE_DIR}"
  case "$STATE_DIR" in *..* ) die "STATE_DIR contains .." ;; esac
  if [ -z "$ROOT" ]; then
    case "$STATE_DIR" in "$DATA_ROOT"|"$DATA_ROOT"/*) ;;
      *) die "STATE_DIR outside ${DATA_ROOT}: ${STATE_DIR}" ;; esac
  fi
  [[ $SLICE =~ $sl ]] || die "invalid slice: ${SLICE}"
  LEASE_FILE="${STATE_DIR}/ci-slice-lease.env"
  LOCK_FILE="${STATE_DIR}/ci-slice-guard.lock"
  if [ "$CMD" = "enter" ] || [ "$CMD" = "run" ]; then
    [[ $CI_UID =~ ^[1-9][0-9]*$ ]] || die "invalid CI uid: ${CI_UID}"
  elif [ -n "$CI_UID" ]; then
    [[ $CI_UID =~ ^[1-9][0-9]*$ ]] || die "invalid CI uid: ${CI_UID}"
  fi
  if [ "$DRY_RUN" -eq 0 ] && [ "$CMD" != "status" ] && [ -z "$ROOT" ] \
    && [ "$EUID" -ne 0 ]; then
    die "run as root (or use --dry-run / --root)"; fi
}
chk_budgets() {
  local cap_c ci_c bg
  [[ $HIGH_PCT =~ ^[0-9]+$ ]] && [ "$HIGH_PCT" -ge 50 ] \
    && [ "$HIGH_PCT" -le 100 ] || die "invalid HIGH_PCT: ${HIGH_PCT}"
  cap_c=$(gb_to_cgb CAP_GB "$CAP_GB" 800 6400)
  case "$MODE" in
    day) bg="${BUDGET_GB:-$DAY_GB}"; ci_c=$(gb_to_cgb BUDGET "$bg" 50 400) ;;
    test-stage) bg="${BUDGET_GB:-$TEST_GB}"
      ci_c=$(gb_to_cgb BUDGET "$bg" 100 600) ;;
    *) die "invalid mode: ${MODE}" ;;
  esac
  CAP_BYTES=$(page_floor $((cap_c * 1073741824 / 100)))
  CI_BYTES=$(page_floor $((ci_c * 1073741824 / 100)))
  CI_HIGH=$(page_floor $((CI_BYTES * 10#$HIGH_PCT / 100)))
  M_BYTES=$(page_floor $((CAP_BYTES - CI_BYTES)))
  M_HIGH=$(page_floor $((M_BYTES * 10#$HIGH_PCT / 100)))
  [ "$M_BYTES" -ge 4294967296 ] \
    || die "shrunk ${SLICE} below 4 GB floor (${M_BYTES})"
  [ $((M_BYTES + CI_BYTES)) -le "$CAP_BYTES" ] || die "budget exceeds cap"
}
acquire_lock() {
  mkdir -p "$STATE_DIR"; chmod 0755 "$STATE_DIR"; exec 9>"$LOCK_FILE"
  flock -w 10 9 || die "failed to acquire lock: ${LOCK_FILE}"
}
release_lock() { exec 9>&- 2>/dev/null || true; }
prop_val() { systemctl show "$1" -p "$2" --value 2>/dev/null || true; }
boot_id() {
  local bf="${ROOT}/proc/sys/kernel/random/boot_id"
  if [ -r "$bf" ]; then cat "$bf"; fi
}
read_lease() {
  awk -F= -v k="$1" '$1==k{print $2; exit}' "$LEASE_FILE" 2>/dev/null || true
}
lease_stale() {
  local cur lb; [ -f "$LEASE_FILE" ] || return 1
  cur=$(boot_id); lb=$(read_lease boot_id)
  [ -n "$cur" ] && [ -n "$lb" ] && [ "$cur" != "$lb" ]
}
clear_ctrl() {
  local d="${ROOT}/run/systemd/system.control/${1}.d"
  rm -f "${d}/50-MemoryMax.conf" "${d}/50-MemoryHigh.conf" \
    "${d}/50-MemorySwapMax.conf" "${d}/50-MemoryAccounting.conf" \
    "${d}/50-TasksAccounting.conf"
  rmdir "$d" 2>/dev/null || true
}
write_lease() {
  local tmp bid; bid=$(boot_id); tmp=$(mktemp "${STATE_DIR}/.lease.XXXXXX")
  printf 'uid=%s\nmode=%s\nboot_id=%s\ncap_bytes=%s\nci_bytes=%s\n' \
    "$CI_UID" "$MODE" "$bid" "$CAP_BYTES" "$CI_BYTES" > "$tmp"
  printf 'meanders_bytes=%s\n' "$M_BYTES" >> "$tmp"
  chmod 0644 "$tmp"; mv -f "$tmp" "$LEASE_FILE"
}
do_enter() {
  local cs="user-${CI_UID}.slice" me ce
  if [ "$DRY_RUN" -eq 1 ]; then
    dry "shrink ${SLICE}=${M_BYTES} cap ${cs}=${CI_BYTES} (sum<=${CAP_BYTES})"
    return 0; fi
  acquire_lock; if lease_stale; then rm -f "$LEASE_FILE"; fi
  [ ! -f "$LEASE_FILE" ] || die "active CI lease exists (${LEASE_FILE})"
  systemctl set-property --runtime "$SLICE" \
    "MemoryMax=${M_BYTES}" "MemoryHigh=${M_HIGH}" \
    || die "failed to shrink ${SLICE}"
  if ! systemctl set-property --runtime "$cs" \
    "MemoryMax=${CI_BYTES}" "MemoryHigh=${CI_HIGH}" \
    MemorySwapMax=0 MemoryAccounting=yes TasksAccounting=yes; then
    clear_ctrl "$SLICE"; systemctl daemon-reload || true
    die "failed to cap ${cs}; restored ${SLICE}"
  fi
  me=$(prop_val "$SLICE" MemoryMax); ce=$(prop_val "$cs" MemoryMax)
  if ! [[ $me =~ ^[0-9]+$ ]] || ! [[ $ce =~ ^[0-9]+$ ]] \
    || [ $((me + ce)) -gt "$CAP_BYTES" ]; then
    clear_ctrl "$cs"; clear_ctrl "$SLICE"; systemctl daemon-reload || true
    die "invariant failed: ${SLICE}(${me}) + ${cs}(${ce}) > ${CAP_BYTES}"
  fi
  write_lease; release_lock
  ok "entered uid=${CI_UID} mode=${MODE} ${SLICE}=${me} ${cs}=${ce}"
}
do_leave() {
  local luid="" tuid="" me
  if [ "$DRY_RUN" -eq 1 ]; then
    dry "clear user-${CI_UID:-<lease>}.slice restore ${SLICE}=${CAP_BYTES}"
    return 0; fi
  acquire_lock
  if [ -f "$LEASE_FILE" ]; then
    luid=$(read_lease uid)
    if [ -n "$luid" ] && ! [[ $luid =~ ^[1-9][0-9]*$ ]]; then
      if [ "$FORCE" -eq 1 ]; then luid=""; else die "corrupt uid: ${luid}"; fi
    fi
    if [ -n "$CI_UID" ] && [ -n "$luid" ] && [ "$CI_UID" != "$luid" ] \
      && [ "$FORCE" -eq 0 ]; then
      die "lease uid (${luid}) != --uid (${CI_UID})"; fi
  elif [ "$FORCE" -eq 0 ]; then die "no active CI lease (${LEASE_FILE})"; fi
  tuid="${luid:-$CI_UID}"
  if [ -n "$tuid" ]; then clear_ctrl "user-${tuid}.slice"; fi
  clear_ctrl "$SLICE"; systemctl daemon-reload \
    || die "failed to reload after clearing ${SLICE}"
  me=$(prop_val "$SLICE" MemoryMax)
  [[ $me =~ ^[0-9]+$ ]] && [ "$me" -eq "$CAP_BYTES" ] \
    || die "restored ${SLICE} invalid (${me} != ${CAP_BYTES})"
  rm -f "$LEASE_FILE"; release_lock
  ok "left uid=${tuid:-none} restored ${SLICE}=${me}"
}
cleanup_run() {
  [ "$LEASE_HELD" -eq 1 ] || return 0; LEASE_HELD=0; do_leave || true
}
do_run() {
  local rc=0; [ "${#RUN_CMD[@]}" -gt 0 ] || die "run requires -- <command>"
  do_enter
  if [ "$DRY_RUN" -eq 1 ]; then dry "exec ${RUN_CMD[*]}"; do_leave; return 0; fi
  LEASE_HELD=1; trap cleanup_run EXIT
  trap 'cleanup_run; exit 130' INT; trap 'cleanup_run; exit 143' TERM
  "${RUN_CMD[@]}" || rc=$?; cleanup_run; trap - EXIT INT TERM; return "$rc"
}
do_status() {
  local me ms luid="" ce=0 cs tot
  me=$(prop_val "$SLICE" MemoryMax); ms=$(prop_val "$SLICE" MemorySwapMax)
  [[ $me =~ ^[0-9]+$ ]] || die "${SLICE} MemoryMax not bounded (${me})"
  [ "$ms" = "0" ] || die "${SLICE} MemorySwapMax != 0 (${ms})"
  if [ -f "$LEASE_FILE" ] && ! lease_stale; then
    luid=$(read_lease uid)
    [[ $luid =~ ^[1-9][0-9]*$ ]] || die "corrupt lease uid: ${luid}"
    ce=$(prop_val "user-${luid}.slice" MemoryMax)
    cs=$(prop_val "user-${luid}.slice" MemorySwapMax)
    [[ $ce =~ ^[0-9]+$ ]] || die "user-${luid}.slice unbounded (${ce})"
    [ "$cs" = "0" ] || die "user-${luid}.slice MemorySwapMax != 0 (${cs})"
    tot=$((me + ce))
    [ "$tot" -le "$CAP_BYTES" ] \
      || die "combined ${tot} > cap ${CAP_BYTES}"
    ok "active uid=${luid} ${SLICE}=${me} ci=${ce} sum=${tot} cap=${CAP_BYTES}"
  else
    [ "$me" -le "$CAP_BYTES" ] || die "${SLICE} ${me} > cap ${CAP_BYTES}"
    ok "idle ${SLICE}=${me} cap=${CAP_BYTES} swap=0"
  fi
}
parse_args "$@"; chk_paths; chk_budgets
case "$CMD" in
  enter) do_enter ;; leave) do_leave ;; run) do_run ;; status) do_status ;;
esac
