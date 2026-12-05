#!/usr/bin/env bash
# Idempotent Docker Engine daemon.json and cgroup v2 setup (B0.5-04).
# REQ: REQ-04-050
# REQ: REQ-04-076
# REQ: REQ-34-021
set -euo pipefail; export LC_ALL=C.UTF-8
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}" TMP_BASE="${MEANDERS_TMPDIR:-}"
LOG_MB="${MEANDERS_DOCKER_LOG_MAX_SIZE_MB:-50}"
LOG_FILES="${MEANDERS_DOCKER_LOG_MAX_FILES:-3}"
CAP_GB="${MEANDERS_CAP_GB:-13.0}"
HIGH_PCT="${MEANDERS_MEMORY_HIGH_PCT:-95}"
CGROUP_PARENT="${MEANDERS_CGROUP_PARENT:-meanders.slice}"
DRY_RUN=0 ROOT="" DAEMON_CHANGED=0 TMP_VAL="" TMP_STG=""
CAP_BYTES=0 HIGH_BYTES=0
cleanup() { rm -f ${TMP_VAL:+"$TMP_VAL"} ${TMP_STG:+"$TMP_STG"}; }
trap cleanup EXIT
ok() { printf 'setup-docker-cgroups: OK   %s\n' "$1"; }
dry() { printf 'setup-docker-cgroups: DRY  %s\n' "$1"; }
die() { printf 'setup-docker-cgroups: ERR  %s\n' "$1" >&2; exit 1; }
chk_int() {
  local nm=$1 v=$2 lo=$3 hi=$4
  [[ $v =~ ^[0-9]+$ ]] || die "${nm} must be integer: ${v}"
  [ "$v" -ge "$lo" ] || die "${nm} below min ${lo}: ${v}"
  [ "$hi" -eq 0 ] || [ "$v" -le "$hi" ] || die "${nm} above max ${hi}: ${v}"
}
gb_to_cgb() {
  local nm=$1 v=$2 lo=$3 hi=$4 w f="" c
  [[ $v =~ ^[0-9]+(\.[0-9]{1,2})?$ ]] || die "${nm} invalid GB: ${v}"
  w=${v%%.*}
  if [[ $v == *.* ]]; then f=${v#*.}; fi
  while [ "${#f}" -lt 2 ]; do f="${f}0"; done
  c=$((10#$w * 100 + 10#$f))
  [ "$c" -ge "$lo" ] || die "${nm} below min: ${v}"
  [ "$c" -le "$hi" ] || die "${nm} above max: ${v}"
  printf '%s' "$c"
}
page_floor() { printf '%s' $(( ($1 / 4096) * 4096 )); }
parse_args() {
  local re='^/[A-Za-z0-9_./+-]+$'
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --root) [ "$#" -ge 2 ] || die "--root requires a path"
        [ -d "$2" ] || die "missing root: $2"
        ROOT=$(cd -- "$2" && pwd -P)
        [ "$ROOT" != "/" ] || die "--root cannot be /"
        [[ $ROOT =~ $re ]] || die "invalid root: ${ROOT}"; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done
}
chk_cfg() {
  local re='^/[A-Za-z0-9_./+-]+$' sl='^[A-Za-z0-9_.-]+\.slice$' cap_cgb
  DATA_ROOT="${DATA_ROOT%/}"
  [[ $DATA_ROOT =~ $re ]] || die "invalid DATA_ROOT: ${DATA_ROOT}"
  case "$DATA_ROOT" in *..* ) die "DATA_ROOT contains .." ;; esac
  [ -n "$TMP_BASE" ] || TMP_BASE="${ROOT}${DATA_ROOT}/meanders/tmp"
  [[ $TMP_BASE =~ $re ]] || die "invalid TMPDIR: ${TMP_BASE}"
  case "$TMP_BASE" in *..* ) die "TMPDIR contains .." ;; esac
  if [ -z "$ROOT" ]; then
    case "$TMP_BASE" in "$DATA_ROOT"|"$DATA_ROOT"/*) ;;
      *) die "TMPDIR outside ${DATA_ROOT}: ${TMP_BASE}" ;; esac
  fi
  [[ $CGROUP_PARENT =~ $sl ]] || die "invalid cgroup-parent: ${CGROUP_PARENT}"
  chk_int LOG_MB "$LOG_MB" 10 200; chk_int LOG_FILES "$LOG_FILES" 2 10
  chk_int HIGH_PCT "$HIGH_PCT" 50 100
  cap_cgb=$(gb_to_cgb CAP_GB "$CAP_GB" 800 6400)
  CAP_BYTES=$(page_floor $((cap_cgb * 1073741824 / 100)))
  HIGH_BYTES=$(page_floor $((CAP_BYTES * 10#$HIGH_PCT / 100)))
  command -v jq >/dev/null 2>&1 || die "jq is required"
  if [ "$DRY_RUN" -eq 0 ] && [ -z "$ROOT" ] && [ "$EUID" -ne 0 ]; then
    die "run as root (or use --dry-run / --root)"; fi
}
chk_cgroup_v2() {
  local cf="${ROOT}/sys/fs/cgroup/cgroup.controllers" ctrl
  [ -r "$cf" ] || die "cgroup v2 unavailable (missing ${cf})"
  ctrl=" $(cat "$cf") "
  for c in memory cpu pids; do
    [[ "$ctrl" == *" ${c} "* ]] || die "cgroup v2 missing controller: ${c}"
  done
  ok "cgroup v2 controllers verified (memory cpu pids)"
}
write_file() {
  local dst=$1 mode=$2 body dir
  body=$(cat)
  if [ -f "$dst" ] && printf '%s\n' "$body" | cmp -s - "$dst"; then
    ok "unchanged ${dst}"; return 0; fi
  if [ "$DRY_RUN" -eq 1 ]; then dry "write ${dst}"; return 0; fi
  dir=$(dirname "$dst"); mkdir -p "$dir"; TMP_STG=$(mktemp "${dir}/.mnd.XXXXXX")
  printf '%s\n' "$body" > "$TMP_STG"; chmod "$mode" "$TMP_STG"
  mv -f "$TMP_STG" "$dst"; TMP_STG=""
  ok "wrote ${dst}"
}
merge_daemon_json() {
  local cfg="${ROOT}/etc/docker/daemon.json" src='{}' merged dr dir
  if [ -f "$cfg" ]; then
    jq -e 'type == "object"' "$cfg" >/dev/null 2>&1 \
      || die "existing ${cfg} is not a valid JSON object"
    jq -e '(.["log-opts"] == null) or ((.["log-opts"] | type) == "object")' \
      "$cfg" >/dev/null 2>&1 || die "existing log-opts in ${cfg} not object"
    src=$(cat "$cfg")
  fi
  merged=$(printf '%s\n' "$src" | jq \
    --arg dr "${DATA_ROOT}/docker" --arg ms "${LOG_MB}m" \
    --arg mf "$LOG_FILES" --arg cg "$CGROUP_PARENT" \
    '.["data-root"] = (.["data-root"] // $dr)
     | .["log-driver"] = "json-file"
     | .["log-opts"] = ((.["log-opts"] // {})
         + {"max-size": $ms, "max-file": $mf})
     | .["cgroup-parent"] = $cg') || die "jq merge failed"
  dr=$(printf '%s\n' "$merged" | jq -er '.["data-root"]') \
    || die "missing data-root after merge"
  case "$dr" in *..* ) die "data-root contains ..: ${dr}" ;; esac
  case "$dr" in "$DATA_ROOT"|"$DATA_ROOT"/*) ;;
    *) die "data-root outside ${DATA_ROOT}: ${dr}" ;; esac
  if [ -f "$cfg" ] && printf '%s\n' "$merged" | cmp -s - "$cfg"; then
    ok "unchanged ${cfg}"; return 0; fi
  DAEMON_CHANGED=1
  if [ "$DRY_RUN" -eq 1 ]; then dry "write ${cfg}"; return 0; fi
  [ -d "$TMP_BASE" ] || { mkdir -p "$TMP_BASE" && chmod 1777 "$TMP_BASE"; }
  TMP_VAL=$(mktemp "${TMP_BASE}/daemon-val.XXXXXX.json")
  printf '%s\n' "$merged" > "$TMP_VAL"
  if command -v dockerd >/dev/null 2>&1; then
    dockerd --validate --config-file "$TMP_VAL" >/dev/null \
      || die "dockerd rejected merged daemon.json"; fi
  dir=$(dirname "$cfg"); mkdir -p "$dir"
  TMP_STG=$(mktemp "${dir}/.mnd.XXXXXX")
  cp "$TMP_VAL" "$TMP_STG"; chmod 0644 "$TMP_STG"
  mv -f "$TMP_STG" "$cfg"; rm -f "$TMP_VAL"; TMP_STG=""; TMP_VAL=""
  ok "wrote ${cfg}"
}
write_cgroup_units() {
  local sd="${ROOT}/etc/systemd/system"
  printf '%s\n' '# Managed by setup-docker-cgroups.sh (REQ-04-050)' \
    '[Service]' 'Delegate=memory cpu pids' \
    | write_file "${sd}/user@.service.d/20-meanders-delegate.conf" 0644
  printf '%s\n' \
    '# Managed by setup-docker-cgroups.sh (REQ-04-050, REQ-34-021)' \
    '[Slice]' 'CPUAccounting=yes' 'MemoryAccounting=yes' \
    'TasksAccounting=yes' "MemoryMax=${CAP_BYTES}" \
    "MemoryHigh=${HIGH_BYTES}" 'MemorySwapMax=0' \
    | write_file "${sd}/${CGROUP_PARENT}.d/20-cgroups.conf" 0644
}
apply_and_verify() {
  local info fmt cgv cgd ldrv droot smax sswap cd
  if [ "$DRY_RUN" -eq 1 ]; then
    dry "daemon-reload, enable/start docker.service, verify docker info"
    return 0; fi
  cd="${ROOT}/run/systemd/system.control/${CGROUP_PARENT}.d"
  if [ ! -f "${ROOT}${DATA_ROOT}/meanders/run/ci-slice-lease.env" ]; then
    rm -f "${cd}/50-MemoryMax.conf" "${cd}/50-MemoryHigh.conf"
    rmdir "$cd" 2>/dev/null || true; fi
  systemctl daemon-reload
  if systemctl is-active --quiet docker.service; then
    systemctl is-enabled --quiet docker.service \
      || systemctl enable docker.service >/dev/null
    if [ "$DAEMON_CHANGED" -eq 1 ]; then systemctl restart docker.service; fi
  else systemctl enable --now docker.service; fi
  fmt='{{.CgroupVersion}}|{{.CgroupDriver}}'
  fmt+='|{{.LoggingDriver}}|{{.DockerRootDir}}'
  info=$(docker info --format "$fmt") || die "docker info failed"
  IFS='|' read -r cgv cgd ldrv droot <<< "$info"
  [ "$cgv" = "2" ] || die "docker CgroupVersion != 2 (${cgv})"
  [ "$cgd" = "systemd" ] || die "docker CgroupDriver != systemd (${cgd})"
  [ "$ldrv" = "json-file" ] || die "docker LoggingDriver != json-file (${ldrv})"
  case "$droot" in "$DATA_ROOT"|"$DATA_ROOT"/*) ;;
    *) die "docker root outside ${DATA_ROOT}: ${droot}" ;; esac
  smax=$(systemctl show "$CGROUP_PARENT" -p MemoryMax --value 2>/dev/null) \
    || die "cannot query ${CGROUP_PARENT} MemoryMax"
  sswap=$(systemctl show "$CGROUP_PARENT" \
    -p MemorySwapMax --value 2>/dev/null) \
    || die "cannot query ${CGROUP_PARENT} MemorySwapMax"
  [ "$smax" = "$CAP_BYTES" ] \
    || die "${CGROUP_PARENT} MemoryMax=${smax} != ${CAP_BYTES}"
  [ "$sswap" = "0" ] || die "${CGROUP_PARENT} MemorySwapMax=${sswap} != 0"
  ok "docker info cgroup=v2/${cgd} log=${ldrv} root=${droot} cap=${CAP_BYTES}"
}
parse_args "$@"; chk_cfg; chk_cgroup_v2
merge_daemon_json; write_cgroup_units; apply_and_verify
