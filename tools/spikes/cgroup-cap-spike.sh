#!/usr/bin/env bash
# Spike 3 (B0.5-11): resources.cap_gb cgroup v2 ceiling enforcement.
# REQ: REQ-33-001
# REQ: REQ-34-001
# REQ: REQ-34-021
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P); SELF="${HERE}/$(basename "$0")"
TMP_REPORT="" TMP_MARKERS="" ACTIVE_UNIT="" FORMAT="text" REPORT_PATH=""
DRY_RUN=0 PROBE_MODE=0 ENV_SET=0; [ -n "${SPIKE_ENV_FILE:-}" ] && ENV_SET=1
ENV_FILE="${SPIKE_ENV_FILE-/srv/data/meanders/tools/env.sh}"
CI_USER="${SPIKE_CI_USER:-meanders-ci}" CAP_GB="${SPIKE_CAP_GB:-13.0}"
PROBE_MB="${SPIKE_PROBE_MB:-64}" SLICE="${SPIKE_SLICE:-meanders.slice}"
DEF_SVCS="docker.service meanders-receiptd.service"
SVCS="${SPIKE_GUARDED_SVCS:-${DEF_SVCS} meanders-egress-proxy.service}"
STAT_BIN="${SPIKE_STAT_BIN:-stat}" ID_BIN="${SPIKE_ID_BIN:-id}"
SUDO_BIN="${SPIKE_SUDO_BIN:-sudo}"
SRUN_BIN="${SPIKE_SYSTEMD_RUN_BIN:-systemd-run}"
SYSCTL_BIN="${SPIKE_SYSTEMCTL_BIN:-systemctl}"
JCTL_BIN="${SPIKE_JOURNALCTL_BIN:-journalctl}"
NODE_BIN="${SPIKE_NODE_BIN:-/srv/data/meanders/tools/node-24/bin/node}"
DEF_GUARD=$(realpath -m -- "${HERE}/../host/meanders-ci-slice-guard.sh")
SLICE_GUARD="${SPIKE_SLICE_GUARD:-$DEF_GUARD}"
CGROUP_ROOT="${SPIKE_CGROUP_ROOT:-/sys/fs/cgroup}"
PROC_SWAPS="${SPIKE_PROC_SWAPS:-/proc/swaps}"
MARKER_FILE="${SPIKE_MARKER_FILE:-}" DATA_ROOT="" ALLOW_C="" CANON_ROOT=""
CI_UID="" CAP_BYTES=0 PROBE_BYTES=0 ALLOC_MB=0 ELAPSED_MS=0 ZRAM_DEVS=0
SLICE_MEM_MAX="" SLICE_SWAP_MAX="" M_CUR_PRE=0 CI_CUR_PRE=0 COMBINED_CUR_PRE=0
DAY_M_MAX="dry-run" DAY_C_MAX="dry-run" DAY_SUM="dry-run" DAY_CUR="dry-run"
TS_M_MAX="dry-run" TS_C_MAX="dry-run" TS_SUM="dry-run" TS_CUR="dry-run"
PROBE_UNIT="skipped" PROBE_RESULT="skipped" PROBE_SIG="skipped"
PROBE_PEAK="skipped" PROBE_SWAP_PEAK="skipped" OOM_DELTA="skipped"
JOURNAL_SCOPED="skipped" SVCS_INTACT="skipped" CLEAN_FAILED="skipped"
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() { printf 'Usage: cgroup-cap-spike.sh [--dry-run] [--ci-user <name>] '
  printf '[--cap-gb <N>] [--probe-mb <N>] [--format text|json|markdown] '
  printf '[--report <path>] [-h|--help]\n'; }
run_notty() { local s=$1; shift; setsid -w timeout -k 5 "$s" "$@"; }
cleanup() {
  if [ -n "$ACTIVE_UNIT" ]; then
    run_notty 15 "$SUDO_BIN" -n "$SYSCTL_BIN" stop "$ACTIVE_UNIT" \
      </dev/null >/dev/null 2>&1 || true
    run_notty 15 "$SUDO_BIN" -n "$SYSCTL_BIN" reset-failed "$ACTIVE_UNIT" \
      </dev/null >/dev/null 2>&1 || true; ACTIVE_UNIT=""
  fi
  [ -n "$TMP_REPORT" ] && rm -f -- "$TMP_REPORT"
  [ -n "$TMP_MARKERS" ] && rm -f -- "$TMP_MARKERS"; return 0; }
trap cleanup EXIT; trap 'cleanup; exit 130' INT; trap 'cleanup; exit 143' TERM
now_ms() { local m; m=$(date +%s%3N 2>/dev/null || true)
  [[ "$m" =~ ^[0-9]+$ ]] && echo "$m" || printf '%s000\n' "$(date +%s)"; }
json_esc() { local s=$1; s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/ }
  s=${s//$'\r'/}; s=${s//$'\t'/ }; printf '%s' "$s"; }
strip_slash() { local p=$1
  while [[ "$p" == */ && "$p" != "/" ]]; do p=${p%/}; done; printf '%s' "$p"; }
no_symlink_ancestors() { local p; p=$(strip_slash "$1")
  while [ -n "$p" ] && [ "$p" != "/" ] && [ "$p" != "." ]; do
    [ ! -L "$p" ] || die "Symlink in path not allowed: ${1}"
    p=$(dirname -- "$p"); done; }
check_safe_path() { local label=$1 raw=$2 clean
  [ -n "$raw" ] || die "${label} is unset or empty"
  [[ "$raw" == /* ]] || die "${label} must be an absolute path: ${raw}"
  [[ "$raw" != *..* ]] || die "${label} must not contain '..': ${raw}"
  [[ "$raw" != *//* ]] || die "${label} must not contain '//': ${raw}"
  clean=$(strip_slash "$raw"); no_symlink_ancestors "$clean"; }
gb_to_cap_bytes() { local v=$1 w f="" c
  [[ $v =~ ^[0-9]{1,2}(\.[0-9]{1,2})?$ ]] || die "Invalid cap-gb: ${v}"
  w=${v%%.*}; [[ $v == *.* ]] && f=${v#*.}
  while [ "${#f}" -lt 2 ]; do f="${f}0"; done
  c=$((10#$w * 100 + 10#$f))
  [ "$c" -ge 800 ] && [ "$c" -le 6400 ] || die "cap-gb out of range: ${v}"
  printf '%s' $(( ((c * 1073741824 / 100) / 4096) * 4096 )); }
extract_kv() { printf '%s\n' "$1" | sed -n "s/^${2}=//p" | head -n 1; }
sys_prop() { run_notty 15 "$SYSCTL_BIN" show "$1" -p "$2" --value \
  </dev/null 2>/dev/null; }
parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;; --_guard-probe) PROBE_MODE=1; shift ;;
      --ci-user) [ $# -ge 2 ] && [ -n "$2" ] || exit 2; CI_USER=$2; shift 2 ;;
      --cap-gb) [ $# -ge 2 ] && [ -n "$2" ] || exit 2; CAP_GB=$2; shift 2 ;;
      --probe-mb) [ $# -ge 2 ] && [ -n "$2" ] || exit 2; PROBE_MB=$2; shift 2 ;;
      --format) [ $# -ge 2 ] || exit 2; FORMAT=$2; shift 2 ;;
      --report) [ $# -ge 2 ] && [ -n "$2" ] || exit 2
        REPORT_PATH=$2; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) printf 'ERROR: unknown option: %s\n' "$1" >&2; exit 2 ;;
    esac
  done
  [[ "$CI_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "Invalid user: $CI_USER"
  [[ "$SLICE" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*\.slice$ ]] \
    || die "Invalid slice: $SLICE"
  [[ "$PROBE_MB" =~ ^[1-9][0-9]*$ ]] && [ "$PROBE_MB" -ge 16 ] \
    && [ "$PROBE_MB" -le 256 ] || die "Invalid probe-mb (16..256): $PROBE_MB"
  case "$FORMAT" in text|json|markdown) ;; *) exit 2 ;; esac
  if [ -n "$REPORT_PATH" ]; then
    [[ "$REPORT_PATH" != -* ]] || die "Report starts with '-': $REPORT_PATH"
    [[ "$REPORT_PATH" != */ ]] || die "Report ends with '/': $REPORT_PATH"
    [[ "$REPORT_PATH" != *..* ]] || die "Report has '..': $REPORT_PATH"
    no_symlink_ancestors "$REPORT_PATH"
    [ ! -d "$REPORT_PATH" ] || die "Report path is directory: $REPORT_PATH"
  fi
}
load_env() { local ef
  if [ -n "$ENV_FILE" ]; then ef=$(strip_slash "$ENV_FILE")
    if [ -e "$ef" ] || [ -L "$ef" ]; then no_symlink_ancestors "$ef"
      [ -f "$ef" ] || die "Env path is not a regular file: $ef"
      # shellcheck disable=SC1090
      source "$ef"
    elif [ "$ENV_SET" -eq 1 ]; then die "Env file not found: $ef"; fi
  fi
  DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data/meanders}"
  CAP_BYTES=$(gb_to_cap_bytes "$CAP_GB")
  PROBE_BYTES=$((PROBE_MB * 1048576)); ALLOC_MB=$((PROBE_MB * 2))
}
verify_paths() {
  local allow="${MEANDERS_ALLOWED_PREFIX:-/srv/data}" tc
  check_safe_path "MEANDERS_ALLOWED_PREFIX" "$allow"
  ALLOW_C=$(realpath -m -- "$allow")
  [ -n "$ALLOW_C" ] && [ "$ALLOW_C" != "/" ] || die "Allowed prefix is '/'"
  check_safe_path "MEANDERS_DATA_ROOT" "$DATA_ROOT"
  CANON_ROOT=$(realpath -m -- "$DATA_ROOT")
  [ -n "$CANON_ROOT" ] && [ "$CANON_ROOT" != "/" ] || die "Data root is '/'"
  [[ "$CANON_ROOT" == "$ALLOW_C" || "$CANON_ROOT" == "${ALLOW_C}/"* ]] \
    || die "MEANDERS_DATA_ROOT (${CANON_ROOT}) outside ${ALLOW_C}"
  check_safe_path "TMPDIR" "${TMPDIR:-}"
  tc=$(realpath -m -- "$TMPDIR")
  [[ "$tc" == "${CANON_ROOT}/"* ]] || die "TMPDIR outside ${CANON_ROOT}"
  check_safe_path "SPIKE_CGROUP_ROOT" "$CGROUP_ROOT"
  check_safe_path "SPIKE_PROC_SWAPS" "$PROC_SWAPS"
  check_safe_path "SPIKE_SLICE_GUARD" "$SLICE_GUARD"
  [ -f "$SLICE_GUARD" ] && [ -r "$SLICE_GUARD" ] \
    || die "Slice guard missing: $SLICE_GUARD"
}
check_ci_user() { CI_UID=$("$ID_BIN" -u "$CI_USER" 2>/dev/null) \
  || die "CI user missing: $CI_USER"
  [[ "$CI_UID" =~ ^[1-9][0-9]*$ ]] || die "CI user must be non-root: $CI_UID"; }
read_cg_uint() { local f=$1 v; [ -r "$f" ] || die "Missing cgroup file: $f"
  v=$(tr -d '[:space:]' < "$f")
  [[ "$v" =~ ^[0-9]+$ ]] || die "Non-integer in ${f}: ${v}"; printf '%s' "$v"; }
read_cg_event() { local f=$1 k=$2 v; [ -r "$f" ] || die "Missing events: $f"
  v=$(awk -v key="$k" '$1==key{print $2; exit}' "$f")
  [[ "$v" =~ ^[0-9]+$ ]] || die "Missing event ${k}: ${f}"; printf '%s' "$v"; }
check_disk_swap_off() { local disk
  [ -r "$PROC_SWAPS" ] || die "Cannot read swaps: $PROC_SWAPS"
  disk=$(awk 'NR>1 && NF>0 && $1 !~ /^\/dev\/zram[0-9]+$/ {print $1}' \
    "$PROC_SWAPS")
  [ -z "$disk" ] || die "Active disk swap detected: ${disk}"
  ZRAM_DEVS=$(awk 'NR>1 && NF>0 && $1 ~ /^\/dev\/zram[0-9]+$/ {c++}
    END{print c+0}' "$PROC_SWAPS"); }
check_cgroup_and_swap() {
  local fstype cg_s="${CGROUP_ROOT}/${SLICE}" mmax smax sc sp
  local cg_u="${CGROUP_ROOT}/user.slice/user-${CI_UID}.slice/memory.current"
  fstype=$("$STAT_BIN" -fc %T "$CGROUP_ROOT" 2>/dev/null) \
    || die "stat failed on $CGROUP_ROOT"
  [ "$fstype" = "cgroup2fs" ] || die "Expected cgroup2fs, got: ${fstype}"
  SLICE_MEM_MAX=$(sys_prop "$SLICE" MemoryMax)
  SLICE_SWAP_MAX=$(sys_prop "$SLICE" MemorySwapMax)
  [[ "$SLICE_MEM_MAX" =~ ^[1-9][0-9]*$ ]] \
    && [ "$SLICE_MEM_MAX" -le "$CAP_BYTES" ] \
    || die "${SLICE} MemoryMax invalid (${SLICE_MEM_MAX} > ${CAP_BYTES})"
  [ "$SLICE_SWAP_MAX" = "0" ] || die "${SLICE} MemorySwapMax != 0"
  mmax=$(read_cg_uint "${cg_s}/memory.max")
  [ "$mmax" = "$SLICE_MEM_MAX" ] \
    || die "${SLICE} kernel memory.max mismatch (${mmax} != ${SLICE_MEM_MAX})"
  smax=$(read_cg_uint "${cg_s}/memory.swap.max")
  sc=$(read_cg_uint "${cg_s}/memory.swap.current")
  sp=$(read_cg_uint "${cg_s}/memory.swap.peak")
  [ "$smax" = "0" ] && [ "$sc" = "0" ] && [ "$sp" = "0" ] \
    || die "${SLICE} swap nonzero (max=${smax} cur=${sc} peak=${sp})"
  M_CUR_PRE=$(read_cg_uint "${cg_s}/memory.current")
  CI_CUR_PRE=0; [ -r "$cg_u" ] && CI_CUR_PRE=$(read_cg_uint "$cg_u")
  COMBINED_CUR_PRE=$((M_CUR_PRE + CI_CUR_PRE))
  [ "$COMBINED_CUR_PRE" -le "$CAP_BYTES" ] \
    || die "Live combined memory ${COMBINED_CUR_PRE} > cap ${CAP_BYTES}"
  check_disk_swap_off; }
run_guard_probe_inner() {
  check_safe_path "SPIKE_MARKER_FILE" "$MARKER_FILE"
  local cs="user-${CI_UID}.slice" cg_s="${CGROUP_ROOT}/${SLICE}"
  local cg_ud="${CGROUP_ROOT}/user.slice/${cs}"
  local mm ms cm csw mc cc=0 kmm kms kcm="ABSENT" kcs="ABSENT" kcsc="ABSENT"
  mm=$(sys_prop "$SLICE" MemoryMax); ms=$(sys_prop "$SLICE" MemorySwapMax)
  cm=$(sys_prop "$cs" MemoryMax); csw=$(sys_prop "$cs" MemorySwapMax)
  mc=$(read_cg_uint "${cg_s}/memory.current")
  kmm=$(read_cg_uint "${cg_s}/memory.max")
  kms=$(read_cg_uint "${cg_s}/memory.swap.max")
  if [ -d "$cg_ud" ]; then
    local cf="${cg_ud}/memory.current"
    [ -r "$cf" ] && cc=$(read_cg_uint "$cf")
    kcm=$(read_cg_uint "${cg_ud}/memory.max")
    kcs=$(read_cg_uint "${cg_ud}/memory.swap.max")
    kcsc=$(read_cg_uint "${cg_ud}/memory.swap.current")
  fi
  printf 'M_MAX=%s\nM_SWAP=%s\nC_MAX=%s\nC_SWAP=%s\nM_CUR=%s\nC_CUR=%s\n' \
    "$mm" "$ms" "$cm" "$csw" "$mc" "$cc" > "$MARKER_FILE"
  printf 'K_M_MAX=%s\nK_M_SWAP=%s\nK_C_MAX=%s\nK_C_SWAP=%s\nK_C_SWCUR=%s\n' \
    "$kmm" "$kms" "$kcm" "$kcs" "$kcsc" >> "$MARKER_FILE"; }
verify_guard_markers() {
  local mode=$1 raw=$2 mm ms cm csw mc cc kmm kms kcm kcs kcsc sum cur
  mm=$(extract_kv "$raw" M_MAX); ms=$(extract_kv "$raw" M_SWAP)
  cm=$(extract_kv "$raw" C_MAX); csw=$(extract_kv "$raw" C_SWAP)
  mc=$(extract_kv "$raw" M_CUR); cc=$(extract_kv "$raw" C_CUR)
  kmm=$(extract_kv "$raw" K_M_MAX); kms=$(extract_kv "$raw" K_M_SWAP)
  kcm=$(extract_kv "$raw" K_C_MAX); kcs=$(extract_kv "$raw" K_C_SWAP)
  kcsc=$(extract_kv "$raw" K_C_SWCUR)
  [[ "$mm" =~ ^[1-9][0-9]*$ ]] && [[ "$cm" =~ ^[1-9][0-9]*$ ]] \
    || die "Guard ${mode} unbounded caps: ${SLICE}=${mm} ci=${cm}"
  [ "$ms" = "0" ] && [ "$csw" = "0" ] \
    || die "Guard ${mode} swap nonzero: ${SLICE}=${ms} ci=${csw}"
  [ "$kmm" = "$mm" ] && [ "$kms" = "0" ] \
    || die "Guard ${mode} kernel ${SLICE} drift (max=${kmm} swap=${kms})"
  if [ "$kcm" != "ABSENT" ]; then
    [ "$kcm" = "$cm" ] && [ "$kcs" = "0" ] && [ "$kcsc" = "0" ] \
      || die "Guard ${mode} kernel ci drift (${kcm}/${kcs}/${kcsc})"
  fi
  [[ "$mc" =~ ^[0-9]+$ ]] && [[ "$cc" =~ ^[0-9]+$ ]] \
    || die "Guard ${mode} bad current bytes: ${mc}/${cc}"
  sum=$((mm + cm)); cur=$((mc + cc))
  [ "$sum" -le "$CAP_BYTES" ] || die "${mode} cap sum ${sum} > ${CAP_BYTES}"
  [ "$cur" -le "$CAP_BYTES" ] || die "${mode} live cur ${cur} > ${CAP_BYTES}"
  if [ "$mode" = "day" ]; then DAY_M_MAX=$mm; DAY_C_MAX=$cm; DAY_SUM=$sum
    DAY_CUR=$cur; else TS_M_MAX=$mm; TS_C_MAX=$cm; TS_SUM=$sum; TS_CUR=$cur; fi
}
check_guard_mode() {
  local mode=$1 out st raw rc=0
  if [ "$DRY_RUN" -eq 1 ]; then
    out=$(env MEANDERS_DATA_ROOT="$ALLOW_C" MEANDERS_CAP_GB="$CAP_GB" \
      MEANDERS_CGROUP_PARENT="$SLICE" bash "$SLICE_GUARD" run --dry-run \
      --uid "$CI_UID" --mode "$mode" -- true 2>&1) \
      || die "Slice guard dry-run (${mode}) failed: ${out}"
    printf '%s\n' "$out" | grep -qF "sum<=${CAP_BYTES}" \
      || die "Slice guard dry-run (${mode}) missing cap proof: ${out}"
    return 0
  fi
  mkdir -p "$TMPDIR"; TMP_MARKERS=$(mktemp "${TMPDIR}/.cg-markers.XXXXXX")
  chmod 0600 "$TMP_MARKERS"
  out=$(run_notty 60 "$SUDO_BIN" -n env MEANDERS_DATA_ROOT="$ALLOW_C" \
    MEANDERS_CAP_GB="$CAP_GB" MEANDERS_CGROUP_PARENT="$SLICE" \
    bash "$SLICE_GUARD" run --uid "$CI_UID" --mode "$mode" -- env \
    MEANDERS_DATA_ROOT="$CANON_ROOT" MEANDERS_ALLOWED_PREFIX="$ALLOW_C" \
    TMPDIR="$TMPDIR" SPIKE_ENV_FILE="" SPIKE_ID_BIN="$ID_BIN" \
    SPIKE_SYSTEMCTL_BIN="$SYSCTL_BIN" SPIKE_CGROUP_ROOT="$CGROUP_ROOT" \
    SPIKE_PROC_SWAPS="$PROC_SWAPS" SPIKE_SLICE="$SLICE" \
    SPIKE_SLICE_GUARD="$SLICE_GUARD" SPIKE_MARKER_FILE="$TMP_MARKERS" \
    bash "$SELF" --_guard-probe --ci-user "$CI_USER" --cap-gb "$CAP_GB" \
    </dev/null 2>&1) || rc=$?
  [ "$rc" -eq 0 ] || die "Guarded ${mode} run failed (rc=${rc}): ${out}"
  st=$(env MEANDERS_DATA_ROOT="$ALLOW_C" MEANDERS_CAP_GB="$CAP_GB" \
    MEANDERS_CGROUP_PARENT="$SLICE" bash "$SLICE_GUARD" status 2>&1) \
    || die "Guard status failed: ${st}"
  printf '%s\n' "$st" | grep -q 'OK   idle ' \
    || die "Slice guard not idle after ${mode}: ${st}"
  raw=$(cat "$TMP_MARKERS"); rm -f -- "$TMP_MARKERS"; TMP_MARKERS=""
  verify_guard_markers "$mode" "$raw"
}
snapshot_services() { local svc st pid out=""
  for svc in $SVCS; do
    st=$(sys_prop "$svc" ActiveState); pid=$(sys_prop "$svc" MainPID)
    [ "$st" = "active" ] || die "Service ${svc} not active (${st})"
    [[ "$pid" =~ ^[1-9][0-9]*$ ]] && [ "$pid" -gt 1 ] \
      || die "Service ${svc} invalid MainPID (${pid})"
    out="${out}${svc}=${pid}"$'\n'
  done
  [ -n "$out" ] || die "No guarded services configured"; printf '%s' "$out"; }
check_journal_oom() {
  local cursor=$1 epoch=$2 unit=$3 logs="" oom_l="" foreign global i
  local exp="oom_memcg=/${SLICE}/${unit},task_memcg=/${SLICE}/${unit}"
  local jarg="--since=@${epoch}"
  [ -n "$cursor" ] && jarg="--after-cursor=${cursor}"
  for i in 1 2 3; do
    logs=$(run_notty 15 "$SUDO_BIN" -n "$JCTL_BIN" -k "$jarg" --no-pager \
      </dev/null 2>/dev/null) || die "journalctl kernel read failed"
    global=$(printf '%s\n' "$logs" \
      | grep -E '(^|[^a-zA-Z])Out of memory: Killed process' || true)
    [ -z "$global" ] || die "Global host OOM detected: ${global}"
    oom_l=$(printf '%s\n' "$logs" | grep -F 'oom-kill:' || true)
    [ -n "$oom_l" ] && break; [ "$i" -lt 3 ] && sleep 0.1
  done
  [ -n "$oom_l" ] || die "No kernel oom-kill event recorded for ${unit}"
  foreign=$(printf '%s\n' "$oom_l" | awk -v p="$exp" '
    { i=index($0, p); b=(i>1)?substr($0,i-1,1):""; c=substr($0,i+length(p),1)
      if (i<=1 || (b!="," && b!=":" && b!=" ") || (c!="," && c!="")) print }')
  [ -z "$foreign" ] || die "Foreign cgroup OOM detected: ${foreign}"
  JOURNAL_SCOPED="true"; }
verify_probe_outcome() {
  local rc=$1 oom_pre=$2 cursor=$3 epoch=$4 pre_svcs=$5
  local cg_s="${CGROUP_ROOT}/${SLICE}" oom_post sw_cur sw_peak post_svcs fu
  [ "$PROBE_RESULT" = "oom-kill" ] || die "Probe Result != oom-kill"
  [ "$PROBE_SIG" = "9" ] || [ "$PROBE_SIG" = "137" ] || [ "$rc" -eq 137 ] \
    || die "Probe exit signal not SIGKILL (${PROBE_SIG}, rc=${rc})"
  [[ "$PROBE_PEAK" =~ ^[1-9][0-9]*$ ]] && [ "$PROBE_PEAK" -le "$PROBE_BYTES" ] \
    || die "Probe MemoryPeak out of bounds (${PROBE_PEAK} > ${PROBE_BYTES})"
  [ "$PROBE_SWAP_PEAK" = "0" ] || die "Probe MemorySwapPeak != 0"
  oom_post=$(read_cg_event "${cg_s}/memory.events" oom_kill)
  [ "$oom_post" -gt "$oom_pre" ] || die "Slice oom_kill did not increment"
  OOM_DELTA=$((oom_post - oom_pre))
  sw_cur=$(read_cg_uint "${cg_s}/memory.swap.current")
  sw_peak=$(read_cg_uint "${cg_s}/memory.swap.peak")
  [ "$sw_cur" = "0" ] && [ "$sw_peak" = "0" ] \
    || die "Slice swap activity detected (cur=${sw_cur} peak=${sw_peak})"
  check_disk_swap_off; check_journal_oom "$cursor" "$epoch" "$PROBE_UNIT"
  post_svcs=$(snapshot_services)
  [ "$pre_svcs" = "$post_svcs" ] || die "Live service PID changed during probe!"
  SVCS_INTACT="true"
  fu=$(run_notty 15 "$SYSCTL_BIN" --failed --no-legend --no-pager \
    </dev/null 2>/dev/null | grep -F 'meanders-cgroup-cap-probe-' || true)
  [ -z "$fu" ] || die "Probe unit left in failed state: ${fu}"
  CLEAN_FAILED="true"; }
run_oom_stress_probe() {
  local pre_svcs oom_pre cursor epoch js rc=0 cg_s="${CGROUP_ROOT}/${SLICE}"
  check_safe_path "SPIKE_NODE_BIN" "$NODE_BIN"
  [ -x "$NODE_BIN" ] || die "Node binary not executable: $NODE_BIN"
  pre_svcs=$(snapshot_services)
  oom_pre=$(read_cg_event "${cg_s}/memory.events" oom_kill)
  epoch=$(date +%s)
  cursor=$(run_notty 15 "$SUDO_BIN" -n "$JCTL_BIN" -k -n 1 --show-cursor \
    --no-pager </dev/null 2>/dev/null \
    | sed -n 's/^-- cursor: //p' | tail -n 1 || true)
  ACTIVE_UNIT="meanders-cgroup-cap-probe-$$-${epoch}.service"
  PROBE_UNIT="$ACTIVE_UNIT"
  js="const a=[];for(let i=0;i<${ALLOC_MB};i++){"
  js="${js}const b=Buffer.allocUnsafe(1048576);b.fill(i&255);a.push(b);}"
  run_notty 60 "$SUDO_BIN" -n "$SRUN_BIN" --wait --pipe --unit="$ACTIVE_UNIT" \
    --slice="$SLICE" -p "MemoryMax=${PROBE_BYTES}" -p MemorySwapMax=0 \
    -p MemoryAccounting=yes -p OOMPolicy=kill "$NODE_BIN" -e "$js" \
    </dev/null >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ] || die "Stress probe did not hit cgroup OOM cap (rc=0)"
  PROBE_RESULT=$(sys_prop "$ACTIVE_UNIT" Result)
  PROBE_SIG=$(sys_prop "$ACTIVE_UNIT" ExecMainStatus)
  PROBE_PEAK=$(sys_prop "$ACTIVE_UNIT" MemoryPeak)
  PROBE_SWAP_PEAK=$(sys_prop "$ACTIVE_UNIT" MemorySwapPeak)
  if [ "$PROBE_RESULT" != "oom-kill" ]; then
    run_notty 15 "$SUDO_BIN" -n "$SYSCTL_BIN" stop "$ACTIVE_UNIT" \
      </dev/null >/dev/null 2>&1 || true; fi
  run_notty 15 "$SUDO_BIN" -n "$SYSCTL_BIN" reset-failed "$ACTIVE_UNIT" \
    </dev/null >/dev/null 2>&1 || die "Failed to reset probe unit"
  ACTIVE_UNIT=""
  verify_probe_outcome "$rc" "$oom_pre" "$cursor" "$epoch" "$pre_svcs"; }
render_json() {
  printf '{"status":"PASS","mode":"%s","slice":"%s","cap_gb":"%s",' \
    "$1" "$(json_esc "$SLICE")" "$(json_esc "$CAP_GB")"
  printf '"cap_bytes":%s,"ci_user":"%s","ci_uid":"%s",' \
    "$CAP_BYTES" "$(json_esc "$CI_USER")" "$(json_esc "$CI_UID")"
  printf '"slice_memory_max":%s,"slice_swap_max":%s,"zram_devs":%s,' \
    "$SLICE_MEM_MAX" "$SLICE_SWAP_MAX" "$ZRAM_DEVS"
  printf '"live_combined_bytes":%s,"day_sum":"%s","test_stage_sum":"%s",' \
    "$COMBINED_CUR_PRE" "$(json_esc "$DAY_SUM")" "$(json_esc "$TS_SUM")"
  printf '"probe_mb":%s,"probe_unit":"%s","probe_result":"%s",' \
    "$PROBE_MB" "$(json_esc "$PROBE_UNIT")" "$(json_esc "$PROBE_RESULT")"
  printf '"probe_peak":"%s","probe_swap_peak":"%s","oom_kill_delta":"%s",' \
    "$(json_esc "$PROBE_PEAK")" "$(json_esc "$PROBE_SWAP_PEAK")" \
    "$(json_esc "$OOM_DELTA")"
  printf '"journal_oom_scoped":"%s","services_intact":"%s",' \
    "$(json_esc "$JOURNAL_SCOPED")" "$(json_esc "$SVCS_INTACT")"
  printf '"clean_failed_units":"%s","elapsed_ms":%s}\n' \
    "$(json_esc "$CLEAN_FAILED")" "$ELAPSED_MS"; }
render_summary() { local mode="live"; [ "$DRY_RUN" -eq 1 ] && mode="dry-run"
  case "$FORMAT" in
    json) render_json "$mode" ;;
    markdown)
      printf '| Metric | Value |\n|---|---|\n| Status | PASS (%s) |\n' "$mode"
      printf "| Slice Cap | \`%s\` max=\`%s\` swap=\`%s\` cap=\`%s\` |\n" \
        "$SLICE" "$SLICE_MEM_MAX" "$SLICE_SWAP_MAX" "$CAP_BYTES"
      printf "| Live Combined | \`%s\` B (zram=\`%s\`, disk swap=0) |\n" \
        "$COMBINED_CUR_PRE" "$ZRAM_DEVS"
      printf "| Guard Sums | day=\`%s\` test-stage=\`%s\` |\n" \
        "$DAY_SUM" "$TS_SUM"
      printf "| OOM Probe | \`%s\` result=\`%s\` peak=\`%s\` swap=\`%s\` |\n" \
        "$PROBE_UNIT" "$PROBE_RESULT" "$PROBE_PEAK" "$PROBE_SWAP_PEAK"
      printf "| Isolation | oom=\`%s\` j=\`%s\` svcs=\`%s\` clean=\`%s\` |\n" \
        "$OOM_DELTA" "$JOURNAL_SCOPED" "$SVCS_INTACT" "$CLEAN_FAILED"
      printf "| Elapsed (ms) | \`%s\` |\n" "$ELAPSED_MS" ;;
    text)
      printf 'status=PASS mode=%s slice=%s cap_bytes=%s\n' \
        "$mode" "$SLICE" "$CAP_BYTES"
      printf 'slice_max=%s slice_swap=%s live_combined=%s zram=%s\n' \
        "$SLICE_MEM_MAX" "$SLICE_SWAP_MAX" "$COMBINED_CUR_PRE" "$ZRAM_DEVS"
      printf 'day_sum=%s (slice=%s ci=%s cur=%s)\n' \
        "$DAY_SUM" "$DAY_M_MAX" "$DAY_C_MAX" "$DAY_CUR"
      printf 'test_sum=%s (slice=%s ci=%s cur=%s)\n' \
        "$TS_SUM" "$TS_M_MAX" "$TS_C_MAX" "$TS_CUR"
      printf 'probe=%s result=%s peak=%s swap=%s oom_delta=%s\n' \
        "$PROBE_UNIT" "$PROBE_RESULT" "$PROBE_PEAK" "$PROBE_SWAP_PEAK" \
        "$OOM_DELTA"
      printf 'journal_scoped=%s services_intact=%s clean=%s elapsed_ms=%s\n' \
        "$JOURNAL_SCOPED" "$SVCS_INTACT" "$CLEAN_FAILED" "$ELAPSED_MS" ;;
  esac; }
write_report_file() { local t=$1 c=$2 d; [ -n "$t" ] || return 0
  d=$(dirname -- "$t"); no_symlink_ancestors "$t"; mkdir -p -- "$d"
  TMP_REPORT=$(mktemp "${d}/.spike-report.XXXXXX")
  printf '%s\n' "$c" > "$TMP_REPORT"; chmod 0644 "$TMP_REPORT"
  mv -fT -- "$TMP_REPORT" "$t"; TMP_REPORT=""; }
main() { local s e sum
  parse_args "$@"; s=$(now_ms); load_env; verify_paths; check_ci_user
  if [ "$PROBE_MODE" -eq 1 ]; then run_guard_probe_inner; return 0; fi
  check_cgroup_and_swap; check_guard_mode day; check_guard_mode test-stage
  [ "$DRY_RUN" -eq 0 ] && run_oom_stress_probe
  e=$(now_ms); ELAPSED_MS=$((e - s)); sum=$(render_summary)
  printf '%s\n' "$sum"; write_report_file "$REPORT_PATH" "$sum"; }
main "$@"
