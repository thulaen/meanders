#!/usr/bin/env bash
# Idempotent UPS low-battery shutdown hook & thermal/inode preflight (B0.5-05).
# REQ: REQ-04-076
# REQ: REQ-14-081
# REQ: REQ-33-005
set -euo pipefail; export LC_ALL=C.UTF-8
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}" TMP_BASE="${MEANDERS_TMPDIR:-}"
BACKEND="${MEANDERS_UPS_BACKEND:-nut}" UPS_MODE="${MEANDERS_UPS_MODE:-none}"
UPS_NAME="${MEANDERS_UPS_NAME:-meanders-ups}"
UPS_DRV="${MEANDERS_UPS_DRIVER:-usbhid-ups}"
UPS_PORT="${MEANDERS_UPS_PORT:-auto}"
STOP_SEC="${MEANDERS_SHUTDOWN_TIMEOUT:-30}"
COMPOSE_PROJ="${MEANDERS_COMPOSE_PROJECT:-meanders}"
COMPOSE_FILE="${MEANDERS_COMPOSE_FILE:-}"
TEMP_WARN="${MEANDERS_TEMP_WARN_C:-85}" TEMP_CRIT="${MEANDERS_TEMP_CRIT_C:-95}"
INODE_WARN="${MEANDERS_INODE_WARN_PCT:-80}"
INODE_CRIT="${MEANDERS_INODE_CRIT_PCT:-95}"
PASS_FILE="${MEANDERS_NUT_PASS_FILE:-}"
HOOK_PATH="/usr/local/sbin/meanders-ups-shutdown.sh"
DRY_RUN=0 ROOT="" DO_PRE=0 DO_SIM=0 DO_VER=0 VER_FAIL=0 PRE_WARN=0 PRE_CRIT=0
ok() { printf 'setup-ups: OK   %s\n' "$1"; }
warn() { printf 'setup-ups: WARN %s\n' "$1" >&2; }
dry() { printf 'setup-ups: DRY  %s\n' "$1"; }
fail() { printf 'setup-ups: FAIL %s\n' "$1" >&2; VER_FAIL=$((VER_FAIL + 1)); }
die() { printf 'setup-ups: ERR  %s\n' "$1" >&2; exit 1; }
chk_int() {
  local nm=$1 v=$2 lo=$3 hi=$4
  [[ $v =~ ^[0-9]+$ ]] || die "${nm} must be integer: ${v}"
  [ $((10#$v)) -ge "$lo" ] || die "${nm} below min ${lo}: ${v}"
  [ "$hi" -eq 0 ] || [ $((10#$v)) -le "$hi" ] || die "${nm} above ${hi}: ${v}"
}
parse_args() {
  local re='^/[A-Za-z0-9_./+-]+$'
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;; --preflight) DO_PRE=1; shift ;;
      --simulate-lowbatt) DO_SIM=1; shift ;; --verify) DO_VER=1; shift ;;
      --backend) [ "$#" -ge 2 ] || die "--backend needs value"
        BACKEND=$2; shift 2 ;;
      --ups-mode) [ "$#" -ge 2 ] || die "--ups-mode needs value"
        UPS_MODE=$2; shift 2 ;;
      --root) [ "$#" -ge 2 ] || die "--root needs path"
        [ -d "$2" ] || die "missing root: $2"
        ROOT=$(cd -- "$2" && pwd -P); [ "$ROOT" != "/" ] || die "--root != /"
        [[ $ROOT =~ $re ]] || die "invalid root: ${ROOT}"; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done
}
chk_paths() {
  local re='^/[A-Za-z0-9_./+-]+$'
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
  [ -n "$COMPOSE_FILE" ] \
    || COMPOSE_FILE="${DATA_ROOT}/meanders/compose/compose.yaml"
  [[ $COMPOSE_FILE =~ $re ]] || die "invalid COMPOSE_FILE"
  case "$COMPOSE_FILE" in *..* ) die "COMPOSE_FILE contains .." ;; esac
}
chk_cfg() {
  chk_paths
  case "$BACKEND" in nut|apcupsd) ;; *) die "bad backend: ${BACKEND}" ;; esac
  case "$UPS_MODE" in none|standalone) ;;
    *) die "bad ups-mode: ${UPS_MODE}" ;; esac
  [[ $UPS_NAME =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || die "invalid UPS_NAME"
  [[ $UPS_DRV =~ ^[A-Za-z0-9_.-]+$ ]] || die "invalid UPS_DRIVER"
  [[ $UPS_PORT =~ ^[A-Za-z0-9_./:-]+$ ]] || die "invalid UPS_PORT"
  [[ $COMPOSE_PROJ =~ ^[a-z0-9][a-z0-9_-]*$ ]] || die "invalid COMPOSE_PROJ"
  chk_int STOP_SEC "$STOP_SEC" 10 120
  chk_int TEMP_WARN "$TEMP_WARN" 70 95; chk_int TEMP_CRIT "$TEMP_CRIT" 75 110
  [ $((10#$TEMP_CRIT)) -gt $((10#$TEMP_WARN)) ] || die "TEMP_CRIT <= WARN"
  chk_int INODE_WARN "$INODE_WARN" 70 95; chk_int INODE_CRIT "$INODE_CRIT" 75 99
  [ $((10#$INODE_CRIT)) -gt $((10#$INODE_WARN)) ] || die "INODE_CRIT <= WARN"
  if [ "$DO_PRE" -eq 0 ] && [ "$DO_SIM" -eq 0 ] && [ "$DO_VER" -eq 0 ] \
    && [ "$DRY_RUN" -eq 0 ] && [ -z "$ROOT" ] && [ "$EUID" -ne 0 ]; then
    die "run as root (or use --dry-run / --root)"; fi
}
set_grp() {
  if [ -n "$1" ] && [ -z "$ROOT" ] && [ "$EUID" -eq 0 ] \
    && getent group "$1" >/dev/null 2>&1; then chgrp "$1" "$2"; fi
}
write_file() {
  local dst=$1 mode=$2 grp=${3:-} body dir tmp=""
  body=$(cat)
  if [ -f "$dst" ] && printf '%s\n' "$body" | cmp -s - "$dst"; then
    if [ "$DRY_RUN" -eq 0 ]; then chmod "$mode" "$dst"; set_grp "$grp" "$dst"
    fi; ok "unchanged ${dst}"; return 0
  fi
  [ "$DRY_RUN" -eq 1 ] && { dry "write ${dst}"; return 0; }
  dir=$(dirname "$dst"); mkdir -p "$dir"
  tmp=$(mktemp "${dir}/.mnd.XXXXXX")
  trap 'rm -f "${tmp:-}"' EXIT
  printf '%s\n' "$body" > "$tmp"; chmod "$mode" "$tmp"
  set_grp "$grp" "$tmp"; mv -f "$tmp" "$dst"; tmp=""; trap - EXIT
  ok "wrote ${dst}"
}
priv_cmd() {
  local op=$1 f=$2
  if [ "$op" = "cat" ] && [ -r "$f" ]; then cat "$f"
  elif [ "$op" = "mode" ] && { [ -r "$f" ] || [ -e "$f" ]; }; then
    stat -c '%a' "$f" 2>/dev/null
  elif [ -z "$ROOT" ] && [ "$EUID" -ne 0 ] && sudo -n true 2>/dev/null; then
    if [ "$op" = "cat" ]; then sudo -n cat "$f"
    else sudo -n stat -c '%a' "$f" 2>/dev/null; fi
  else return 1; fi
}
resolve_nut_pass() {
  local uf="${ROOT}/etc/nut/upsd.users" p=""
  if [ -n "$PASS_FILE" ]; then
    [ -f "$PASS_FILE" ] && [ -r "$PASS_FILE" ] || die "bad NUT_PASS_FILE"
    p=$(tr -d '\r\n' < "$PASS_FILE")
    [[ $p =~ ^[A-Za-z0-9._-]{8,}$ ]] || die "invalid NUT password chars"
    printf '%s' "$p"; return 0; fi
  if [ -f "$uf" ]; then
    p=$(priv_cmd cat "$uf" 2>/dev/null \
      | awk -F= '/^[[:space:]]*password[[:space:]]*=/{
          gsub(/^[[:space:]]+|[[:space:]]+$/,"",$2); print $2; exit}' || true)
    [[ $p =~ ^[A-Za-z0-9._-]{8,}$ ]] && { printf '%s' "$p"; return 0; }; fi
  od -An -tx1 -N16 /dev/urandom | tr -d ' \n'
}
emit_hook_head() {
  cat <<EOF
#!/usr/bin/env bash
# Managed by setup-ups.sh: Runbook 2 UPS clean shutdown (REQ-14-081)
set -euo pipefail; export LC_ALL=C.UTF-8
DATA_ROOT="\${MEANDERS_DATA_ROOT:-${DATA_ROOT}}"
PROJ="\${MEANDERS_COMPOSE_PROJECT:-${COMPOSE_PROJ}}"
CFILE="\${MEANDERS_COMPOSE_FILE:-${COMPOSE_FILE}}"
TIMEOUT="\${MEANDERS_SHUTDOWN_TIMEOUT:-${STOP_SEC}}"
SIM="\${MEANDERS_UPS_SIMULATE:-0}" DRY="\${MEANDERS_UPS_DRY_RUN:-0}"
SIM_DKR="\${MEANDERS_UPS_SIM_DOCKER:-0}"
EVENT="\${NOTIFYTYPE:-LOWBATT}" POWEROFF=0 NOTIFY=0 NMSG=""
while [ "\$#" -gt 0 ]; do
  case "\$1" in
    --simulate) SIM=1; shift ;; --dry-run) DRY=1; shift ;;
    --poweroff) POWEROFF=1; shift ;; --notify) NOTIFY=1; shift ;;
    --event) [ "\$#" -ge 2 ] || exit 1; EVENT=\$2; shift 2 ;;
    --*) printf 'meanders-ups-shutdown: bad arg: %s\n' "\$1" >&2; exit 1 ;;
    *) if [ "\$NOTIFY" -eq 1 ] && [ -z "\$NMSG" ]; then NMSG=\$1; shift
      else printf 'meanders-ups-shutdown: bad arg: %s\n' "\$1" >&2; exit 1
      fi ;;
  esac
done
[[ \$TIMEOUT =~ ^[0-9]+$ ]] && [ \$((10#\$TIMEOUT)) -ge 10 ] \
  && [ \$((10#\$TIMEOUT)) -le 120 ] || TIMEOUT=30
EOF
}
emit_hook_sim() {
  cat <<'EOF'
LOG_FILE="${MEANDERS_UPS_LOG_FILE:-}"
if [ -z "$LOG_FILE" ]; then
  if [ "$SIM" -eq 1 ] || [ "$DRY" -eq 1 ]; then
    LOG_FILE="${MEANDERS_TMPDIR:-${DATA_ROOT}/meanders/tmp}/ups-simulate.log"
  else LOG_FILE="${DATA_ROOT}/meanders/run/ups-shutdown.log"; fi
fi
log() {
  local ln; ln="$(date -u +%Y-%m-%dT%H:%M:%SZ) event=${EVENT} $1"
  printf 'meanders-ups-shutdown: %s\n' "$ln"
  { mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null \
    && printf '%s\n' "$ln" >> "$LOG_FILE"; } 2>/dev/null || true
  if [ "$SIM" -eq 0 ] && [ "$DRY" -eq 0 ] \
    && command -v logger >/dev/null 2>&1; then
    logger -t meanders-ups "$ln" 2>/dev/null || true; fi
}
[ "$NOTIFY" -eq 1 ] && { log "notify ups=${UPSNAME:-unknown} ${NMSG}"; exit 0; }
cf=(); [ -f "$CFILE" ] && cf=(-f "$CFILE")
if [ "$SIM" -eq 1 ] || [ "$DRY" -eq 1 ]; then
  log "SIM step1 drain worker (timeout=${TIMEOUT}s)"
  log "SIM step2 docker compose -p ${PROJ} down --timeout ${TIMEOUT}"
  if [ "$SIM_DKR" -eq 1 ] && command -v docker >/dev/null 2>&1; then
    docker compose -p "$PROJ" "${cf[@]}" stop -t "$TIMEOUT" worker || true
    docker compose -p "$PROJ" "${cf[@]}" down --timeout "$TIMEOUT" || true
    docker compose -p "$PROJ" "${cf[@]}" ps -q || true
  fi
  log "SIM step3 verify zero containers and flush buffers"
  log "SIM step4 skip host poweroff (simulation mode)"; exit 0
fi
EOF
}
emit_hook_live() {
  cat <<'EOF'
log "step1 drain worker (timeout=${TIMEOUT}s)"
if command -v docker >/dev/null 2>&1; then
  docker compose -p "$PROJ" "${cf[@]}" stop -t "$TIMEOUT" worker || true
  log "step2 docker compose down --timeout ${TIMEOUT} (volumes kept)"
  docker compose -p "$PROJ" "${cf[@]}" down --timeout "$TIMEOUT" || true
  rem=$(docker compose -p "$PROJ" "${cf[@]}" ps -q 2>/dev/null || true)
  if [ -z "$rem" ]; then log "step3 verified zero running containers"
  else log "step3 warn remaining containers: ${rem}"; fi
else log "step2 warn docker binary unavailable"; fi
sync || true; log "step3 filesystem buffers flushed (sync)"
if [ "$POWEROFF" -eq 1 ]; then
  log "step4 invoking host poweroff"
  if command -v systemctl >/dev/null 2>&1; then systemctl poweroff
  else shutdown -h now; fi
fi
EOF
}
install_pkg() {
  local bin="upsmon" pkg="nut"
  [ "$BACKEND" = "apcupsd" ] && { bin="apcupsd"; pkg="apcupsd"; }
  [ -n "$ROOT" ] && { ok "pkg skipped under --root (${pkg})"; return 0; }
  command -v "$bin" >/dev/null 2>&1 && { ok "pkg present (${pkg})"; return 0; }
  [ "$DRY_RUN" -eq 1 ] && { dry "apt-get install ${pkg}"; return 0; }
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    "$pkg" >/dev/null || die "apt-get install ${pkg} failed"
  ok "installed ${pkg}"
}
write_nut_cfg() {
  local d="${ROOT}/etc/nut" h='# Managed by setup-ups.sh (REQ-14-081)' pass
  pass=$(resolve_nut_pass)
  printf '%s\n' "$h" "MODE=${UPS_MODE}" | write_file "${d}/nut.conf" 0644 nut
  printf '%s\n' "$h" 'maxretry = 3' '' "[${UPS_NAME}]" "  driver = ${UPS_DRV}" \
    "  port = ${UPS_PORT}" '  desc = "Meanders host UPS"' \
    | write_file "${d}/ups.conf" 0640 nut
  printf '%s\n' "$h" 'LISTEN 127.0.0.1 3493' \
    | write_file "${d}/upsd.conf" 0640 nut
  printf '%s\n' "$h" '[monuser]' "  password = ${pass}" '  upsmon primary' \
    | write_file "${d}/upsd.users" 0640 nut
  printf '%s\n' "$h" "MONITOR ${UPS_NAME}@127.0.0.1 1 monuser ${pass} primary" \
    'MINSUPPLIES 1' "SHUTDOWNCMD \"${HOOK_PATH} --event FSD --poweroff\"" \
    "NOTIFYCMD \"${HOOK_PATH} --notify\"" 'POLLFREQ 5' 'POLLFREQALERT 5' \
    'HOSTSYNC 15' 'DEADTIME 15' 'POWERDOWNFLAG /etc/killpower' \
    'NOTIFYFLAG ONLINE SYSLOG+EXEC' 'NOTIFYFLAG ONBATT SYSLOG+WALL+EXEC' \
    'NOTIFYFLAG LOWBATT SYSLOG+WALL+EXEC' 'NOTIFYFLAG FSD SYSLOG+WALL+EXEC' \
    'RBWARNTIME 43200' 'NOCOMMWARNTIME 300' 'FINALDELAY 5' \
    | write_file "${d}/upsmon.conf" 0640 nut
}
write_apcupsd_cfg() {
  local d="${ROOT}/etc/apcupsd" h='# Managed by setup-ups.sh (REQ-14-081)' c=no
  [ "$UPS_MODE" = "standalone" ] && c="yes"
  printf '%s\n' "$h" "UPSNAME ${UPS_NAME}" 'UPSCABLE usb' 'UPSTYPE usb' \
    'DEVICE' 'LOCKFILE /var/lock' 'SCRIPTDIR /etc/apcupsd' 'TIMEOUT 0' \
    'PWRFAILDIR /etc/apcupsd' 'NOLOGINDIR /etc' 'ONBATTERYDELAY 6' \
    'BATTERYLEVEL 15' 'MINUTES 5' 'UPSCLASS standalone' 'UPSMODE disable' \
    'NETSERVER on' 'NISIP 127.0.0.1' 'NISPORT 3551' \
    | write_file "${d}/apcupsd.conf" 0644
  printf '%s\n' "$h" "ISCONFIGURED=${c}" \
    | write_file "${ROOT}/etc/default/apcupsd" 0644
  printf '%s\n' '#!/usr/bin/env bash' "$h" 'set -euo pipefail' \
    "${HOOK_PATH} --event doshutdown --poweroff" 'exit 99' \
    | write_file "${d}/doshutdown" 0755
}
apply_service() {
  local svcs=(nut-driver-enumerator.path nut-driver-enumerator.service
    "nut-driver@${UPS_NAME}.service" nut-driver.target nut.target
    nut-monitor.service nut-server.service)
  [ "$BACKEND" = "apcupsd" ] && svcs=(apcupsd.service)
  [ "$DRY_RUN" -eq 1 ] && { dry "service ${BACKEND} ${UPS_MODE}"; return 0; }
  [ -n "$ROOT" ] && { ok "service step skipped under --root"; return 0; }
  if [ "$UPS_MODE" = "none" ]; then
    systemctl disable --now "${svcs[@]}" 2>/dev/null || true
    systemctl reset-failed "${svcs[@]}" 2>/dev/null || true
    ok "backend=${BACKEND} prepared (MODE=none)"; return 0; fi
  systemctl daemon-reload
  if [ "$BACKEND" = "nut" ]; then
    systemctl enable --now nut-driver-enumerator.path nut.target \
      nut-driver.target nut-server.service nut-monitor.service
  else systemctl enable --now apcupsd.service; fi
  ok "backend=${BACKEND} active (MODE=standalone)"
}
run_simulate() {
  local hk="${ROOT}${HOOK_PATH}" out
  [ -x "$hk" ] || { fail "hook missing or not exec: ${hk}"; return 1; }
  out=$(MEANDERS_DATA_ROOT="$DATA_ROOT" MEANDERS_TMPDIR="$TMP_BASE" \
    MEANDERS_SHUTDOWN_TIMEOUT="$STOP_SEC" \
    "$hk" --simulate --event LOWBATT 2>&1) \
    || { fail "simulate failed: ${out}"; return 1; }
  if [[ "$out" == *"SIM step1 drain worker"* ]] \
    && [[ "$out" == *"SIM step2 docker compose"* ]] \
    && [[ "$out" == *"SIM step4 skip host poweroff"* ]]; then
    ok "simulated LOWBATT Runbook 2 sequence verified (poweroff guarded)"
  else fail "simulation missing Runbook 2 steps"; return 1; fi
}
verify_nut() {
  local d="${ROOT}/etc/nut" f m txt
  if [ -z "$ROOT" ] && ! command -v upsmon >/dev/null 2>&1; then
    fail "upsmon binary not installed"; fi
  for f in nut.conf ups.conf upsd.conf upsd.users upsmon.conf; do
    [ -e "${d}/${f}" ] || fail "missing ${d}/${f}"; done
  if grep -qE '^MODE=(none|standalone)$' "${d}/nut.conf" 2>/dev/null; then
    ok "nut.conf MODE valid"; else fail "nut.conf MODE invalid"; fi
  txt=$(priv_cmd cat "${d}/upsmon.conf" 2>/dev/null || true)
  if printf '%s\n' "$txt" | grep -qE "^SHUTDOWNCMD \"${HOOK_PATH}" \
    && printf '%s\n' "$txt" | grep -qx 'NOTIFYFLAG LOWBATT SYSLOG+WALL+EXEC' \
    && printf '%s\n' "$txt" | grep -qx 'NOTIFYFLAG FSD SYSLOG+WALL+EXEC'; then
    ok "nut upsmon.conf wired to meanders-ups-shutdown.sh"
  else fail "nut upsmon.conf missing SHUTDOWNCMD or LOWBATT/FSD flags"; fi
  for f in upsd.users upsmon.conf; do
    m=$(priv_cmd mode "${d}/${f}" 2>/dev/null || echo 777)
    if [ "$m" = "640" ] || [ "$m" = "600" ]; then ok "${f} mode ${m}"
    else fail "${f} insecure mode ${m}"; fi
  done
  txt=$(priv_cmd cat "${d}/upsd.conf" 2>/dev/null || true)
  if printf '%s\n' "$txt" | grep -qx 'LISTEN 127.0.0.1 3493' \
    && ! printf '%s\n' "$txt" \
      | grep -E '^LISTEN[[:space:]]' | grep -qv '^LISTEN 127\.0\.0\.1 '; then
    ok "upsd loopback only"
  else fail "upsd.conf missing or non-loopback LISTEN"; fi
}
verify_apcupsd() {
  local d="${ROOT}/etc/apcupsd" c="${ROOT}/etc/apcupsd/apcupsd.conf"
  [ -n "$ROOT" ] || command -v apcupsd >/dev/null 2>&1 || fail "no apcupsd"
  if [ -r "$c" ] && grep -qx 'NISIP 127.0.0.1' "$c"; then ok "apcupsd NIS ok"
  else fail "missing or invalid ${c}"; fi
  [ -r "${ROOT}/etc/default/apcupsd" ] || fail "missing /etc/default/apcupsd"
  if [ -x "${d}/doshutdown" ] && grep -q "$HOOK_PATH" "${d}/doshutdown"; then
    ok "apcupsd doshutdown hook wired"
  else fail "apcupsd doshutdown missing or unwired"; fi
}
run_verify() {
  local hk="${ROOT}${HOOK_PATH}"
  if [ -x "$hk" ] && bash -n "$hk" && grep -q 'docker compose' "$hk" \
    && ! grep -qE 'docker compose.*down.*(-v|--volumes)' "$hk"; then
    ok "shutdown hook syntax, mode, and no-volume-wipe verified"
  else fail "shutdown hook invalid or unsafe: ${hk}"; fi
  if [ "$BACKEND" = "nut" ]; then verify_nut; else verify_apcupsd; fi
  [ "$VER_FAIL" -eq 0 ] && run_simulate; [ "$VER_FAIL" -eq 0 ]
}
chk_thermal() {
  local hd="${ROOT}/sys/class/hwmon" cd="${ROOT}/sys/devices/system/cpu"
  local f raw chip lbl deg max_mc=-999999 max_lbl="" found=0 thr=0 v tc=0 tw=0
  local wmc=$((10#$TEMP_WARN * 1000)) cmc=$((10#$TEMP_CRIT * 1000))
  for f in "${hd}"/hwmon*/temp*_input; do
    [ -r "$f" ] || continue
    raw=$(cat "$f" 2>/dev/null || true); [[ $raw =~ ^-?[0-9]+$ ]] || continue
    found=$((found + 1))
    chip=$(cat "$(dirname "$f")/name" 2>/dev/null || echo "hwmon")
    lbl=$(cat "${f%_input}_label" 2>/dev/null || basename "$f" _input)
    deg=$((raw / 1000))
    [ "$raw" -gt "$max_mc" ] && { max_mc=$raw; max_lbl="${chip}/${lbl}"; }
    if [ "$raw" -ge "$cmc" ]; then tc=$((tc + 1)); PRE_CRIT=$((PRE_CRIT + 1))
      fail "thermal ${chip}/${lbl}=${deg}C >= crit ${TEMP_CRIT}C"
    elif [ "$raw" -ge "$wmc" ]; then tw=$((tw + 1)); PRE_WARN=$((PRE_WARN + 1))
      warn "thermal ${chip}/${lbl}=${deg}C >= warn ${TEMP_WARN}C"
    fi
  done
  if [ "$found" -eq 0 ]; then PRE_CRIT=$((PRE_CRIT + 1))
    fail "thermal no readable hwmon temp*_input sensors"; return 0; fi
  for f in "${cd}"/cpu*/thermal_throttle/package_throttle_count; do
    [ -r "$f" ] || continue; v=$(cat "$f" 2>/dev/null || echo 0)
    [[ $v =~ ^[0-9]+$ ]] && [ $((10#$v)) -gt "$thr" ] && thr=$((10#$v))
  done
  if [ "$tc" -eq 0 ] && [ "$tw" -eq 0 ]; then
    ok "thermal max=$((max_mc/1000))C (${max_lbl}, n=${found}, thr=${thr})"; fi
}
chk_inodes() {
  local mps=("/" "$DATA_ROOT") mp tgt row pct tot
  for mp in "${mps[@]}"; do
    tgt="${ROOT}${mp}"
    if [ ! -d "$tgt" ]; then PRE_CRIT=$((PRE_CRIT + 1))
      fail "inode mount missing: ${mp}"; continue; fi
    row=$(df -i -P "$tgt" 2>/dev/null | awk 'NR==2 {print $2, $5}' || true)
    tot=$(printf '%s\n' "$row" | awk '{print $1}')
    pct=$(printf '%s\n' "$row" | awk '{gsub(/%/,"",$2); print $2}')
    if ! [[ $pct =~ ^[0-9]+$ ]] || ! [[ $tot =~ ^[1-9][0-9]*$ ]]; then
      PRE_CRIT=$((PRE_CRIT + 1)); fail "inode unreadable on ${mp}"; continue; fi
    if [ $((10#$pct)) -ge $((10#$INODE_CRIT)) ]; then
      PRE_CRIT=$((PRE_CRIT + 1)); fail "inode ${mp}=${pct}% >= ${INODE_CRIT}%"
    elif [ $((10#$pct)) -ge $((10#$INODE_WARN)) ]; then
      PRE_WARN=$((PRE_WARN + 1)); warn "inode ${mp}=${pct}% >= ${INODE_WARN}%"
    else ok "inode ${mp}=${pct}% (warn=${INODE_WARN}%, crit=${INODE_CRIT}%)"
    fi
  done
}
main() {
  parse_args "$@"; chk_cfg
  if [ "$DO_PRE" -eq 1 ] || [ "$DO_SIM" -eq 1 ] || [ "$DO_VER" -eq 1 ]; then
    local rc=0
    [ "$DO_VER" -eq 1 ] && { run_verify || rc=1; }
    [ "$DO_SIM" -eq 1 ] && [ "$DO_VER" -eq 0 ] && { run_simulate || rc=1; }
    if [ "$DO_PRE" -eq 1 ]; then
      chk_thermal; chk_inodes
      [ "$PRE_CRIT" -gt 0 ] && rc=1
      [ "$PRE_WARN" -gt 0 ] && [ "$rc" -eq 0 ] && rc=2
    fi; exit "$rc"
  fi
  install_pkg
  if [ "$BACKEND" = "nut" ] && [ "$UPS_MODE" = "none" ] && [ -z "$ROOT" ] \
    && [ "$DRY_RUN" -eq 0 ]; then
    systemctl disable --now nut-driver-enumerator.path \
      nut-driver-enumerator.service 2>/dev/null || true; fi
  { emit_hook_head; emit_hook_sim; emit_hook_live; } \
    | write_file "${ROOT}${HOOK_PATH}" 0755
  if [ "$BACKEND" = "nut" ]; then write_nut_cfg; else write_apcupsd_cfg; fi
  apply_service
}
main "$@"
