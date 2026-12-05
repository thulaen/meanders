#!/usr/bin/env bash
# Spike 2 (B0.5-10): Dagger rootless-sandbox acceptance test (ADR-0033).
# REQ: REQ-18-011
# REQ: REQ-23-060
# REQ: REQ-33-001
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P); SELF="${HERE}/$(basename "$0")"
TMP_REPORT="" TMP_MARKERS="" DRY_RUN=0 PROBE_MODE=0 FORMAT="text"
REPORT_PATH="" ENV_SET=0; [ -n "${SPIKE_ENV_FILE:-}" ] && ENV_SET=1
ENV_FILE="${SPIKE_ENV_FILE-/srv/data/meanders/tools/env.sh}"
CI_USER="${SPIKE_CI_USER:-meanders-ci}" MODE="${SPIKE_SLICE_MODE:-day}"
DAGGER_BIN="${SPIKE_DAGGER_BIN:-dagger}"
DOCKER_BIN="${SPIKE_DOCKER_BIN:-docker}"
ID_BIN="${SPIKE_ID_BIN:-id}" GETENT_BIN="${SPIKE_GETENT_BIN:-getent}"
SUDO_BIN="${SPIKE_SUDO_BIN:-sudo}"
SYSCTL_BIN="${SPIKE_SYSTEMCTL_BIN:-systemctl}"
SLICE_GUARD="${SPIKE_SLICE_GUARD:-${HERE}/../host/meanders-ci-slice-guard.sh}"
ROOTFUL_SOCK="${SPIKE_ROOTFUL_SOCK:-/var/run/docker.sock}"
PROC_ROOT="${SPIKE_PROC_ROOT:-/proc}" OS_SSD_DIRS="${SPIKE_OS_SSD_DIRS:-}"
OS_TMP_DIR="${SPIKE_OS_TMP_DIR:-/tmp}" MARKER_FILE="${SPIKE_MARKER_FILE:-}"
DATA_ROOT="" ALLOW_C="" CANON_ROOT="" ROOTLESS_ROOT="" DOCKER_SOCK=""
DAGGER_VER="" CI_UID="" CI_GROUPS="" CI_HOME="" ROOTFUL_DENIED="skipped"
DOCKER_ROOT_DIR="" CGROUP_DRIVER="" STORAGE_DRIVER="" OUT_MEM_MAX=""
OUT_SWAP_MAX="" OUT_M_MEM="" OUT_DAGGER="" OUT_ENG_PID="" OUT_ENG_UID=""
OUT_ENG_CG="" OUT_ENG_MAP="" OUT_ENG_MNT="" OUT_ROOTFUL_PS=""
SNAP_BEFORE="" ELAPSED_MS=0 OS_SSD_CLEAN="skipped"
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  printf 'Usage: dagger-rootless-spike.sh [--dry-run] [--ci-user <name>] '
  printf '[--mode day|test-stage] [--format text|json|markdown] '
  printf '[--report <path>] [-h|--help]\n'
}
cleanup() {
  [ -n "$TMP_REPORT" ] && rm -f -- "$TMP_REPORT"
  [ -n "$TMP_MARKERS" ] && rm -f -- "$TMP_MARKERS"; return 0
}
trap cleanup EXIT; trap 'cleanup; exit 130' INT; trap 'cleanup; exit 143' TERM
now_ms() {
  local ms; ms=$(date +%s%3N 2>/dev/null || true)
  [[ "$ms" =~ ^[0-9]+$ ]] && echo "$ms" || printf '%s000\n' "$(date +%s)"
}
json_esc() {
  local s=$1; s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/ }
  s=${s//$'\r'/}; s=${s//$'\t'/ }; printf '%s' "$s"
}
strip_slash() {
  local p=$1; while [[ "$p" == */ && "$p" != "/" ]]; do p=${p%/}; done
  printf '%s' "$p"
}
no_symlink_ancestors() {
  local p; p=$(strip_slash "$1")
  while [ -n "$p" ] && [ "$p" != "/" ] && [ "$p" != "." ]; do
    [ ! -L "$p" ] || die "Symlink in path not allowed: ${1}"
    p=$(dirname -- "$p")
  done
}
check_safe_path() {
  local label=$1 raw=$2 clean; [ -n "$raw" ] || die "${label} is unset or empty"
  [[ "$raw" == /* ]] || die "${label} must be an absolute path: ${raw}"
  [[ "$raw" != *..* ]] || die "${label} must not contain '..': ${raw}"
  [[ "$raw" != *//* ]] || die "${label} must not contain '//': ${raw}"
  clean=$(strip_slash "$raw"); no_symlink_ancestors "$clean"
}
run_notty() { local s=$1; shift; setsid -w timeout -k 5 "$s" "$@"; }
extract_marker() { printf '%s\n' "$1" | sed -n "s/^${2}=//p" | head -n 1; }
parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --_probe) PROBE_MODE=1; shift ;;
      --ci-user) [ $# -ge 2 ] && [ -n "$2" ] || exit 2; CI_USER=$2; shift 2 ;;
      --mode) [ $# -ge 2 ] || exit 2; MODE=$2; shift 2 ;;
      --format) [ $# -ge 2 ] || exit 2; FORMAT=$2; shift 2 ;;
      --report) [ $# -ge 2 ] && [ -n "$2" ] || exit 2
        REPORT_PATH=$2; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) printf 'ERROR: unknown option: %s\n' "$1" >&2; exit 2 ;;
    esac
  done
  [[ "$CI_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "Invalid user: $CI_USER"
  case "$MODE" in day|test-stage) ;; *) die "Invalid mode: $MODE" ;; esac
  case "$FORMAT" in text|json|markdown) ;; *) exit 2 ;; esac
  if [ -n "$REPORT_PATH" ]; then
    [[ "$REPORT_PATH" != -* ]] || die "Report starts with '-': $REPORT_PATH"
    [[ "$REPORT_PATH" != */ ]] || die "Report ends with '/': $REPORT_PATH"
    [[ "$REPORT_PATH" != *..* ]] || die "Report has '..': $REPORT_PATH"
    no_symlink_ancestors "$REPORT_PATH"
    [ ! -d "$REPORT_PATH" ] || die "Report path is directory: $REPORT_PATH"
  fi
}
load_env() {
  local ef; if [ -n "$ENV_FILE" ]; then ef=$(strip_slash "$ENV_FILE")
    if [ -e "$ef" ] || [ -L "$ef" ]; then no_symlink_ancestors "$ef"
      [ -f "$ef" ] || die "Env path is not a regular file: $ef"
      # shellcheck disable=SC1090
      source "$ef"
    elif [ "$ENV_SET" -eq 1 ]; then die "Env file not found: $ef"; fi
  fi
  DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data/meanders}"
  if [ -z "$OS_SSD_DIRS" ]; then
    [ -n "${HOME:-}" ] || die "HOME is unset"
    OS_SSD_DIRS="${HOME}/.cache/dagger:${HOME}/.config/dagger"
    OS_SSD_DIRS="${OS_SSD_DIRS}:${HOME}/.local/share/docker:/home/${CI_USER}"
  fi
}
verify_paths() {
  local allow var val canon r_canon s_canon rf_c
  allow="${MEANDERS_ALLOWED_PREFIX:-/srv/data}"
  check_safe_path "MEANDERS_ALLOWED_PREFIX" "$allow"
  ALLOW_C=$(realpath -m -- "$allow")
  [ -n "$ALLOW_C" ] && [ "$ALLOW_C" != "/" ] || die "Allowed prefix is '/'"
  check_safe_path "MEANDERS_DATA_ROOT" "$DATA_ROOT"
  CANON_ROOT=$(realpath -m -- "$DATA_ROOT")
  [ -n "$CANON_ROOT" ] && [ "$CANON_ROOT" != "/" ] || die "Data root is '/'"
  [[ "$CANON_ROOT" == "$ALLOW_C" || "$CANON_ROOT" == "${ALLOW_C}/"* ]] \
    || die "MEANDERS_DATA_ROOT (${CANON_ROOT}) outside ${ALLOW_C}"
  ROOTLESS_ROOT="${SPIKE_ROOTLESS_ROOT:-${CANON_ROOT}/rootless-ci}"
  check_safe_path "ROOTLESS_ROOT" "$ROOTLESS_ROOT"
  r_canon=$(realpath -m -- "$ROOTLESS_ROOT")
  [[ "$r_canon" == "${CANON_ROOT}/"* ]] \
    || die "ROOTLESS_ROOT (${r_canon}) outside ${CANON_ROOT}"
  ROOTLESS_ROOT="$r_canon"
  DOCKER_SOCK="${SPIKE_DOCKER_SOCK:-${ROOTLESS_ROOT}/run/docker.sock}"
  check_safe_path "DOCKER_SOCK" "$DOCKER_SOCK"
  s_canon=$(realpath -m -- "$DOCKER_SOCK")
  rf_c=$(realpath -m -- "$ROOTFUL_SOCK")
  [[ "$s_canon" == "${ROOTLESS_ROOT}/"* ]] \
    || die "DOCKER_SOCK (${s_canon}) outside ${ROOTLESS_ROOT}"
  [ "$s_canon" != "$rf_c" ] || die "DOCKER_SOCK equals rootful sock"
  DOCKER_SOCK="$s_canon"
  for var in DAGGER_CACHE_DIR XDG_CACHE_HOME TMPDIR; do
    val="${!var:-}"; check_safe_path "$var" "$val"
    canon=$(realpath -m -- "$val")
    [[ "$canon" == "${CANON_ROOT}/"* ]] || die "${var} outside ${CANON_ROOT}"
  done
}
check_dagger_version() {
  command -v "$DAGGER_BIN" >/dev/null 2>&1 || die "Dagger missing: $DAGGER_BIN"
  local out
  out=$(run_notty 15 env DO_NOT_TRACK=1 DAGGER_NO_NAG=1 \
    "$DAGGER_BIN" version </dev/null 2>&1) || die "dagger version failed"
  printf '%s\n' "$out" | grep -qE '^dagger v0\.21\.[0-9]+' \
    || die "Dagger version is not v0.21.x: ${out}"
  DAGGER_VER=$(printf '%s\n' "$out" | head -n 1)
}
check_ci_user() {
  local pw g hc
  CI_UID=$("$ID_BIN" -u "$CI_USER" 2>/dev/null) \
    || die "CI user missing: $CI_USER"
  [[ "$CI_UID" =~ ^[1-9][0-9]*$ ]] || die "CI user must be non-root: $CI_UID"
  CI_GROUPS=$("$ID_BIN" -Gn "$CI_USER" 2>/dev/null) || die "id -Gn failed"
  for g in $CI_GROUPS; do
    case "$g" in root|sudo|wheel|docker|lxd|adm)
      die "CI user ${CI_USER} in forbidden privileged group: ${g}" ;; esac
  done
  pw=$("$GETENT_BIN" passwd "$CI_USER" 2>/dev/null) || die "getent failed"
  CI_HOME=$(printf '%s\n' "$pw" | awk -F: '{print $6; exit}')
  check_safe_path "CI_HOME" "$CI_HOME"; hc=$(realpath -m -- "$CI_HOME")
  [[ "$hc" == "${ROOTLESS_ROOT}/"* ]] \
    || die "CI_HOME (${hc}) outside ${ROOTLESS_ROOT}"
  CI_HOME="$hc"
}
snapshot_os_ssd() {
  local old_ifs=$IFS p; IFS=':'
  for p in $OS_SSD_DIRS; do
    [ -n "$p" ] || continue
    if [ ! -e "$p" ] && [ ! -L "$p" ]; then printf 'ABSENT\t%s\n' "$p"
    else printf 'PRESENT\t%s\n' "$p"
      find -H "$p" -printf '%P\t%y\t%s\t%T@\n' | LC_ALL=C sort; fi
  done
  IFS=$old_ifs
  if [ -d "$OS_TMP_DIR" ] && [[ "$CI_UID" =~ ^[1-9][0-9]*$ ]]; then
    printf 'OSTMP\t%s\n' "$OS_TMP_DIR"
    (find "$OS_TMP_DIR" -maxdepth 2 -uid "$CI_UID" \
      -printf '%P\t%y\t%s\t%T@\n' 2>/dev/null || true) | LC_ALL=C sort
  fi
}
ci_docker() {
  run_notty 30 "$SUDO_BIN" -n -u "$CI_USER" env HOME="$CI_HOME" \
    DOCKER_HOST="unix://${DOCKER_SOCK}" \
    DOCKER_CONFIG="${ROOTLESS_ROOT}/config/docker" "$DOCKER_BIN" "$@" </dev/null
}
check_rootful_denied() {
  local err="" rc=0
  err=$(run_notty 15 "$SUDO_BIN" -n -u "$CI_USER" env HOME="$CI_HOME" \
    DOCKER_CONFIG="${ROOTLESS_ROOT}/config/docker" "$DOCKER_BIN" \
    -H "unix://${ROOTFUL_SOCK}" info </dev/null 2>&1) || rc=$?
  [ "$rc" -ne 0 ] \
    || die "CI user ${CI_USER} unexpectedly accessed rootful ${ROOTFUL_SOCK}"
  printf '%s\n' "$err" | grep -qi 'permission denied' \
    || die "Rootful socket check failed unexpectedly (rc=${rc}): ${err}"
  ROOTFUL_DENIED="true"
}
check_rootless_daemon() {
  local fmt out cg_ver rc_dir
  fmt='RootDir={{.DockerRootDir}}|CgroupDriver={{.CgroupDriver}}'
  fmt="${fmt}|CgroupVersion={{.CgroupVersion}}|Sec={{.SecurityOptions}}"
  fmt="${fmt}|Driver={{.Driver}}"
  out=$(ci_docker info --format "$fmt" 2>&1) || die "Rootless docker failed"
  printf '%s\n' "$out" | grep -q 'name=rootless' \
    || die "Docker daemon not rootless: ${out}"
  cg_ver=$(printf '%s\n' "$out" | sed -n 's/.*CgroupVersion=\([^|]*\).*/\1/p')
  [ "$cg_ver" = "2" ] || die "Expected cgroup v2, got: ${cg_ver}"
  DOCKER_ROOT_DIR=$(printf '%s\n' "$out" | sed -n 's/^RootDir=\([^|]*\).*/\1/p')
  check_safe_path "DockerRootDir" "$DOCKER_ROOT_DIR"
  rc_dir=$(realpath -m -- "$DOCKER_ROOT_DIR")
  [[ "$rc_dir" == "${ROOTLESS_ROOT}/"* ]] || die "DockerRootDir outside root"
  CGROUP_DRIVER=$(printf '%s\n' "$out" \
    | sed -n 's/.*CgroupDriver=\([^|]*\).*/\1/p')
  [ "$CGROUP_DRIVER" = "systemd" ] || die "Bad cgroup driver: $CGROUP_DRIVER"
  STORAGE_DRIVER=$(printf '%s\n' "$out" | sed -n 's/.*Driver=\([^|]*\).*/\1/p')
}
probe_engine() {
  local cid pid mfmt mnt uid cgn cg umap rps
  cid=$(ci_docker ps -q --filter 'name=dagger-engine' 2>/dev/null | head -n 1)
  [[ "$cid" =~ ^[0-9a-fA-F]{6,64}$ ]] || die "No valid dagger-engine CID: $cid"
  pid=$(ci_docker inspect --format '{{.State.Pid}}' "$cid" 2>/dev/null)
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] && [ "$pid" -gt 1 ] \
    || die "Bad engine PID: $pid"
  mfmt='{{range .Mounts}}{{if eq .Destination "/var/lib/dagger"}}'
  mnt=$(ci_docker inspect --format "${mfmt}{{.Source}}{{end}}{{end}}" \
    "$cid" 2>/dev/null)
  [[ "$mnt" != *$'\n'* ]] || die "Multiline engine mount"
  uid=$(awk '/^Uid:/{print $2":"$3":"$4":"$5; exit}' \
    "${PROC_ROOT}/${pid}/status")
  cgn=$(wc -l < "${PROC_ROOT}/${pid}/cgroup")
  [ "$cgn" -eq 1 ] || die "Expected single cgroup v2 line, got: $cgn"
  cg=$(head -n 1 "${PROC_ROOT}/${pid}/cgroup")
  umap=$(awk 'NF>=3{
    if($2!~/^[1-9][0-9]*$/||$3!~/^[1-9][0-9]*$/)b=1
    if($1==0){z=$1":"$2":"$3;c++}
  } END{print (b||c!=1)?"INVALID":z}' "${PROC_ROOT}/${pid}/uid_map")
  rps=$("$DOCKER_BIN" -H "unix://${ROOTFUL_SOCK}" ps -aq \
    --filter 'name=dagger-engine' 2>/dev/null | tr '\n' ' ')
  printf 'SPIKE_ENGINE_PID=%s\nSPIKE_ENGINE_UID=%s\n' "$pid" "$uid"
  printf 'SPIKE_ENGINE_CGROUP=%s\nSPIKE_ENGINE_UIDMAP=%s\n' "$cg" "$umap"
  printf 'SPIKE_ENGINE_MOUNT=%s\nSPIKE_ROOTFUL_PS=%s\n' "$mnt" "$rps"
}
run_probe_inner() {
  check_safe_path "SPIKE_MARKER_FILE" "$MARKER_FILE"
  local cs="user-${CI_UID}.slice" mm sm mmm q dbin ddir dout
  local bp="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
  mm=$("$SYSCTL_BIN" show "$cs" -p MemoryMax --value)
  sm=$("$SYSCTL_BIN" show "$cs" -p MemorySwapMax --value)
  mmm=$("$SYSCTL_BIN" show meanders.slice -p MemoryMax --value)
  dbin=$(command -v "$DAGGER_BIN"); ddir=$(dirname "$dbin")
  q='{container{from(address:"alpine:3.21"){withExec(args:["/bin/sh","-c",'
  q="${q}\"echo DAGGER_ROOTLESS_OK uid=\$(id -u) arch=\$(uname -m)\""
  q="${q}]){stdout}}}}"
  no_symlink_ancestors "${ROOTLESS_ROOT}/tmp"; cd "${ROOTLESS_ROOT}/tmp"
  dout=$(run_notty 120 "$SUDO_BIN" -n -u "$CI_USER" env -i \
    PATH="${ddir}:${bp}" HOME="$CI_HOME" XDG_RUNTIME_DIR="/run/user/${CI_UID}" \
    XDG_DATA_HOME="${ROOTLESS_ROOT}/data" \
    XDG_CONFIG_HOME="${ROOTLESS_ROOT}/config" \
    XDG_CACHE_HOME="${ROOTLESS_ROOT}/cache" \
    DAGGER_CACHE_DIR="${ROOTLESS_ROOT}/cache/dagger" \
    TMPDIR="${ROOTLESS_ROOT}/tmp" DOCKER_HOST="unix://${DOCKER_SOCK}" \
    DOCKER_CONFIG="${ROOTLESS_ROOT}/config/docker" DO_NOT_TRACK=1 \
    DAGGER_NO_NAG=1 "$dbin" --progress=plain query <<< "$q" 2>/dev/null)
  {
    printf 'SPIKE_SLICE_MEM_MAX=%s\nSPIKE_SLICE_SWAP_MAX=%s\n' "$mm" "$sm"
    printf 'SPIKE_MEANDERS_MEM_MAX=%s\n' "$mmm"
    printf 'SPIKE_DAGGER_OUT=%s\n' "$(printf '%s' "$dout" | tr '\n' ' ')"
    probe_engine
  } > "$MARKER_FILE"
}
verify_live_markers() {
  local raw=$1 mc exp_u="${CI_UID}:${CI_UID}:${CI_UID}:${CI_UID}"
  OUT_MEM_MAX=$(extract_marker "$raw" "SPIKE_SLICE_MEM_MAX")
  OUT_SWAP_MAX=$(extract_marker "$raw" "SPIKE_SLICE_SWAP_MAX")
  OUT_M_MEM=$(extract_marker "$raw" "SPIKE_MEANDERS_MEM_MAX")
  OUT_DAGGER=$(extract_marker "$raw" "SPIKE_DAGGER_OUT")
  OUT_ENG_PID=$(extract_marker "$raw" "SPIKE_ENGINE_PID")
  OUT_ENG_UID=$(extract_marker "$raw" "SPIKE_ENGINE_UID")
  OUT_ENG_CG=$(extract_marker "$raw" "SPIKE_ENGINE_CGROUP")
  OUT_ENG_MAP=$(extract_marker "$raw" "SPIKE_ENGINE_UIDMAP")
  OUT_ENG_MNT=$(extract_marker "$raw" "SPIKE_ENGINE_MOUNT")
  OUT_ROOTFUL_PS=$(extract_marker "$raw" "SPIKE_ROOTFUL_PS")
  [[ "$OUT_MEM_MAX" =~ ^[1-9][0-9]*$ ]] || die "Slice MemoryMax unbounded"
  [ "$OUT_SWAP_MAX" = "0" ] || die "Slice MemorySwapMax != 0: $OUT_SWAP_MAX"
  [[ "$OUT_M_MEM" =~ ^[1-9][0-9]*$ ]] || die "meanders.slice MemoryMax bad"
  printf '%s\n' "$OUT_DAGGER" | grep -q 'DAGGER_ROOTLESS_OK' \
    || die "Dagger output missing DAGGER_ROOTLESS_OK: $OUT_DAGGER"
  [[ "$OUT_ENG_PID" =~ ^[1-9][0-9]*$ ]] && [ "$OUT_ENG_PID" -gt 1 ] \
    || die "Bad engine PID: $OUT_ENG_PID"
  [ "$OUT_ENG_UID" = "$exp_u" ] || die "Engine UID $OUT_ENG_UID != $exp_u"
  printf '%s\n' "$OUT_ENG_CG" \
    | grep -qE "^0::/user\.slice/user-${CI_UID}\.slice/" \
    || die "Engine cgroup outside user-${CI_UID}.slice: $OUT_ENG_CG"
  [ "$OUT_ENG_MAP" = "0:${CI_UID}:1" ] \
    || die "Engine uid_map mismatch: $OUT_ENG_MAP"
  check_safe_path "SPIKE_ENGINE_MOUNT" "$OUT_ENG_MNT"
  mc=$(realpath -m -- "$OUT_ENG_MNT")
  [[ "$mc" == "${ROOTLESS_ROOT}/"* ]] || die "Engine mount outside root: $mc"
  [ -z "${OUT_ROOTFUL_PS// /}" ] || die "dagger-engine found on rootful Docker!"
}
run_spike() {
  [ -r "$SLICE_GUARD" ] || die "Slice guard not found: $SLICE_GUARD"
  if [ "$DRY_RUN" -eq 1 ]; then
    env MEANDERS_DATA_ROOT="$ALLOW_C" bash "$SLICE_GUARD" run --dry-run \
      --uid "$CI_UID" --mode "$MODE" -- true >/dev/null \
      || die "Slice guard dry-run failed"; return 0; fi
  check_rootful_denied; check_rootless_daemon; mkdir -p "$TMPDIR"
  TMP_MARKERS=$(mktemp "${TMPDIR}/.spike-markers.XXXXXX")
  chmod 0600 "$TMP_MARKERS"; local out after st raw rc=0 dbin
  dbin=$(command -v "$DAGGER_BIN")
  out=$(run_notty 180 "$SUDO_BIN" -n env MEANDERS_DATA_ROOT="$ALLOW_C" \
    bash "$SLICE_GUARD" run --uid "$CI_UID" --mode "$MODE" -- env \
    MEANDERS_DATA_ROOT="$CANON_ROOT" MEANDERS_ALLOWED_PREFIX="$ALLOW_C" \
    DAGGER_CACHE_DIR="$DAGGER_CACHE_DIR" XDG_CACHE_HOME="$XDG_CACHE_HOME" \
    TMPDIR="$TMPDIR" SPIKE_ENV_FILE="$ENV_FILE" SPIKE_DAGGER_BIN="$dbin" \
    SPIKE_DOCKER_BIN="$DOCKER_BIN" SPIKE_ID_BIN="$ID_BIN" \
    SPIKE_GETENT_BIN="$GETENT_BIN" SPIKE_SUDO_BIN="$SUDO_BIN" \
    SPIKE_SYSTEMCTL_BIN="$SYSCTL_BIN" SPIKE_ROOTFUL_SOCK="$ROOTFUL_SOCK" \
    SPIKE_PROC_ROOT="$PROC_ROOT" SPIKE_ROOTLESS_ROOT="$ROOTLESS_ROOT" \
    SPIKE_DOCKER_SOCK="$DOCKER_SOCK" SPIKE_OS_SSD_DIRS="$OS_SSD_DIRS" \
    SPIKE_OS_TMP_DIR="$OS_TMP_DIR" SPIKE_MARKER_FILE="$TMP_MARKERS" \
    bash "$SELF" --_probe --ci-user "$CI_USER" --mode "$MODE" \
    </dev/null 2>&1) || rc=$?
  after=$(snapshot_os_ssd)
  [ "$SNAP_BEFORE" = "$after" ] || die "OS-SSD cache dirtied during Dagger run"
  OS_SSD_CLEAN="true"
  [ "$rc" -eq 0 ] || die "Guarded rootless Dagger failed (rc=${rc}): ${out}"
  st=$(env MEANDERS_DATA_ROOT="$ALLOW_C" bash "$SLICE_GUARD" status 2>&1) \
    || die "Slice guard status failed: $st"
  printf '%s\n' "$st" | grep -q 'OK   idle ' \
    || die "Slice guard did not restore idle state: $st"
  raw=$(cat "$TMP_MARKERS"); verify_live_markers "$raw"
}
render_json() {
  printf '{"status":"PASS","mode":"%s","dagger_version":"%s",' \
    "$1" "$(json_esc "$DAGGER_VER")"
  printf '"ci_user":"%s","ci_uid":"%s","ci_groups":"%s","ci_home":"%s",' \
    "$(json_esc "$CI_USER")" "$(json_esc "$CI_UID")" \
    "$(json_esc "$CI_GROUPS")" "$(json_esc "$CI_HOME")"
  printf '"rootful_denied":"%s","docker_root_dir":"%s","cgroup_driver":"%s",' \
    "$(json_esc "$ROOTFUL_DENIED")" "$(json_esc "$DOCKER_ROOT_DIR")" \
    "$(json_esc "$CGROUP_DRIVER")"
  printf '"storage_driver":"%s","slice_memory_max":"%s",' \
    "$(json_esc "$STORAGE_DRIVER")" "$(json_esc "$OUT_MEM_MAX")"
  printf '"slice_swap_max":"%s","meanders_mem":"%s","engine_uid":"%s",' \
    "$(json_esc "$OUT_SWAP_MAX")" "$(json_esc "$OUT_M_MEM")" \
    "$(json_esc "$OUT_ENG_UID")"
  printf '"engine_cgroup":"%s","engine_uid_map":"%s","engine_mount":"%s",' \
    "$(json_esc "$OUT_ENG_CG")" "$(json_esc "$OUT_ENG_MAP")" \
    "$(json_esc "$OUT_ENG_MNT")"
  printf '"dagger_stdout":"%s","os_ssd_clean":%s,"elapsed_ms":%s}\n' \
    "$(json_esc "$OUT_DAGGER")" "$2" "$ELAPSED_MS"
}
render_summary() {
  local mode="live" ssd_json="null"
  [ "$DRY_RUN" -eq 1 ] && mode="dry-run"
  [ "$OS_SSD_CLEAN" = "true" ] && ssd_json="true"
  case "$FORMAT" in
    json) render_json "$mode" "$ssd_json" ;;
    markdown)
      printf '| Metric | Value |\n|---|---|\n| Status | PASS (%s) |\n' "$mode"
      printf "| Dagger | \`%s\` |\n| CI User | \`%s\` (%s:%s) |\n" \
        "$DAGGER_VER" "$CI_USER" "$CI_UID" "$CI_GROUPS"
      printf "| Rootful Denied | \`%s\` |\n| Docker | \`%s\` (%s/%s) |\n" \
        "$ROOTFUL_DENIED" "$DOCKER_ROOT_DIR" "$CGROUP_DRIVER" "$STORAGE_DRIVER"
      printf "| Slice Cap | mem=\`%s\` swap=\`%s\` meanders=\`%s\` |\n" \
        "$OUT_MEM_MAX" "$OUT_SWAP_MAX" "$OUT_M_MEM"
      printf "| Engine | uid=\`%s\` map=\`%s\` cg=\`%s\` |\n" \
        "$OUT_ENG_UID" "$OUT_ENG_MAP" "$OUT_ENG_CG"
      printf "| OS SSD Clean | \`%s\` |\n| Elapsed (ms) | \`%s\` |\n" \
        "$OS_SSD_CLEAN" "$ELAPSED_MS" ;;
    text)
      printf 'status=PASS mode=%s\ndagger=%s\nci_user=%s ci_uid=%s\n' \
        "$mode" "$DAGGER_VER" "$CI_USER" "$CI_UID"
      printf 'rootful_denied=%s docker_root=%s driver=%s/%s\n' \
        "$ROOTFUL_DENIED" "$DOCKER_ROOT_DIR" "$CGROUP_DRIVER" "$STORAGE_DRIVER"
      printf 'slice_mem=%s slice_swap=%s meanders_mem=%s\n' \
        "$OUT_MEM_MAX" "$OUT_SWAP_MAX" "$OUT_M_MEM"
      printf 'engine_uid=%s engine_map=%s\nengine_cgroup=%s\n' \
        "$OUT_ENG_UID" "$OUT_ENG_MAP" "$OUT_ENG_CG"
      printf 'engine_mount=%s\nos_ssd_clean=%s elapsed_ms=%s\n' \
        "$OUT_ENG_MNT" "$OS_SSD_CLEAN" "$ELAPSED_MS" ;;
  esac
}
write_report_file() {
  local target=$1 content=$2 rdir; [ -n "$target" ] || return 0
  rdir=$(dirname -- "$target"); no_symlink_ancestors "$target"
  mkdir -p -- "$rdir"; TMP_REPORT=$(mktemp "${rdir}/.spike-report.XXXXXX")
  printf '%s\n' "$content" > "$TMP_REPORT"; chmod 0644 "$TMP_REPORT"
  mv -fT -- "$TMP_REPORT" "$target"; TMP_REPORT=""
}
main() {
  local start_ms end_ms summary
  parse_args "$@"; start_ms=$(now_ms); load_env; verify_paths; check_ci_user
  if [ "$PROBE_MODE" -eq 1 ]; then run_probe_inner; return 0; fi
  SNAP_BEFORE=$(snapshot_os_ssd); check_dagger_version; run_spike
  end_ms=$(now_ms); ELAPSED_MS=$((end_ms - start_ms))
  summary=$(render_summary); printf '%s\n' "$summary"
  write_report_file "$REPORT_PATH" "$summary"
}
main "$@"
