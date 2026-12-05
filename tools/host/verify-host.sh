#!/usr/bin/env bash
# Host OS hardening verification script (B0.5-03).
# REQ: REQ-04-076
# REQ: REQ-33-005
# REQ: REQ-34-021
set -euo pipefail; export LC_ALL=C.UTF-8
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}" TMP_BASE="${MEANDERS_TMPDIR:-}"
ZRAM_MIN="${MEANDERS_ZRAM_MIN_MB:-1024}"
ZRAM_MAX="${MEANDERS_ZRAM_MAX_MB:-2048}"
MAP_MIN="${MEANDERS_MAX_MAP_COUNT:-262144}"
FMAX_MIN="${MEANDERS_FILE_MAX_MIN:-1048576}"
NOFILE_MIN="${MEANDERS_NOFILE_MIN:-65536}"
TASKS_MIN="${MEANDERS_SLICE_TASKS_MIN:-512}"
CHRONY_MAX="${MEANDERS_CHRONY_MAX_SEC:-60}"
MIN_EPOCH="${MEANDERS_MIN_EPOCH:-1735689600}"
RTC_DRIFT="${MEANDERS_RTC_MAX_DRIFT:-300}"
DRY_RUN=0 ROOT="" FAIL=0 BIND_MNT="" SUDO_USED=0 ACFG=""
cleanup() {
  [ -z "$ACFG" ] || rm -f "$ACFG"
  [ -z "$BIND_MNT" ] && return 0
  local p=(); [ "$SUDO_USED" -eq 1 ] && p=(sudo -n)
  "${p[@]}" umount "$BIND_MNT" 2>/dev/null || true
  "${p[@]}" rmdir "$BIND_MNT" 2>/dev/null || true
}
trap cleanup EXIT
ok() { printf 'verify-host: OK   %s\n' "$1"; }
fail() { printf 'verify-host: FAIL %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
die() { printf 'verify-host: ERR  %s\n' "$1" >&2; exit 2; }
parse_args() {
  local re='^/[A-Za-z0-9_./+-]+$'
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --root) [ "$#" -ge 2 ] || die "--root requires a path"
        [ -d "$2" ] || die "missing root: $2"
        ROOT=$(cd -- "$2" && pwd -P)
        [ "$ROOT" != "/" ] || die "--root cannot be /"
        [[ $ROOT =~ $re ]] || die "bad root: ${ROOT}"; shift 2 ;;
      *) die "unknown option: $1" ;;
    esac
  done
  DATA_ROOT="${DATA_ROOT%/}"
  [[ $DATA_ROOT =~ $re ]] || die "bad DATA_ROOT"
  case "$DATA_ROOT" in *..* ) die "DATA_ROOT contains .." ;; esac
  [ -n "$TMP_BASE" ] || TMP_BASE="${ROOT}${DATA_ROOT}/meanders/tmp"
  [[ $TMP_BASE =~ $re ]] || die "bad TMPDIR"
  case "$TMP_BASE" in *..* ) die "TMPDIR contains .." ;; esac
  if [ -z "$ROOT" ]; then
    case "$TMP_BASE" in "$DATA_ROOT"|"$DATA_ROOT"/*) ;;
      *) die "TMPDIR outside ${DATA_ROOT}" ;; esac
  fi
}
kv_val() {
  [ -r "$1" ] || return 1
  awk -F= -v k="$2" '{gsub(/^[[:space:]]+|[[:space:]]+$/,"",$1)
    if($1==k){gsub(/[[:space:]]/,"",$2);v=$2}} END{print v}' "$1"
}
kv_ge() {
  local v; v=$(kv_val "$1" "$2") || return 1
  [[ $v =~ ^[0-9]+$ ]] && [ "$v" -ge "$3" ]
}
chk_units() {
  local sd="${ROOT}/etc/systemd/system" df sf sm
  df="${sd}/docker.service.d/99-meanders.conf"
  if [ -r "$df" ] && grep -qxF "RequiresMountsFor=${DATA_ROOT}" "$df" \
    && grep -qxF "After=time-sync.target" "$df" \
    && grep -qxF "Wants=time-sync.target" "$df" \
    && kv_ge "$df" "LimitNOFILE" "$NOFILE_MIN"; then ok "docker.service drop-in"
  else fail "docker.service drop-in invalid or missing (${df})"; fi
  sf="${sd}/meanders.slice.d/10-hardening.conf"
  sm=$(kv_val "$sf" "MemorySwapMax" 2>/dev/null || true)
  if [ -r "${sd}/meanders.slice" ] && [ -r "$sf" ] \
    && grep -qxF "RequiresMountsFor=${DATA_ROOT}" "$sf" \
    && [ "$sm" = "0" ] && kv_ge "$sf" "TasksMax" "$TASKS_MIN"; then
    ok "meanders.slice hardening"
  else fail "meanders.slice missing MemorySwapMax=0 or TasksMax"; fi
}
chk_mount_guard() {
  local tgt attrs="" ent pfx=()
  if [ "$DRY_RUN" -eq 1 ] && [ -z "$ROOT" ]; then
    ok "mountpoint chattr +i (dry-run: skipped bind probe)"; return 0; fi
  if [ -z "$ROOT" ] && [ "$EUID" -ne 0 ]; then
    if sudo -n true 2>/dev/null; then pfx=(sudo -n); SUDO_USED=1
    else fail "mountpoint chattr +i requires root/sudo or --dry-run"
      return 0; fi
  fi
  if ! "${pfx[@]}" mkdir -p "$TMP_BASE" \
    || ! BIND_MNT=$("${pfx[@]}" mktemp -d "${TMP_BASE}/vbind.XXXXXX"); then
    fail "cannot create bind dir under ${TMP_BASE}"; SUDO_USED=0; return 0; fi
  if ! "${pfx[@]}" mount --bind "${ROOT:-/}" "$BIND_MNT"; then
    fail "bind mount failed"; "${pfx[@]}" rmdir "$BIND_MNT" 2>/dev/null || true
    BIND_MNT=""; SUDO_USED=0; return 0; fi
  tgt="${BIND_MNT}${DATA_ROOT}"
  if "${pfx[@]}" test -d "$tgt" && ! "${pfx[@]}" test -L "$tgt" \
    && ent=$("${pfx[@]}" ls -A "$tgt" 2>/dev/null) && [ -z "$ent" ]; then
    attrs=$("${pfx[@]}" lsattr -d "$tgt" 2>/dev/null | awk '{print $1}' || true)
  fi
  "${pfx[@]}" umount "$BIND_MNT" || true
  "${pfx[@]}" rmdir "$BIND_MNT" 2>/dev/null || true; BIND_MNT=""; SUDO_USED=0
  if [[ "$attrs" == *i* ]]; then ok "underlying ${DATA_ROOT} immutable (+i)"
  else fail "underlying ${DATA_ROOT} not empty/immutable (attrs=${attrs})"; fi
}
chk_fstab_trim() {
  local fstab="${ROOT}/etc/fstab" opts
  if [ -r "$fstab" ] && awk -v dr="$DATA_ROOT" '/^[[:space:]]*(#|$)/{next}
    $2==dr{if((","$4",")~/,noatime,/) f=1} END{exit(f?0:1)}' "$fstab"; then
    ok "fstab noatime on ${DATA_ROOT}"
  else fail "fstab missing noatime on ${DATA_ROOT}"; fi
  opts=$(findmnt -n -o OPTIONS -M "$DATA_ROOT" 2>/dev/null || true)
  if [[ ",${opts}," == *",noatime,"* ]]; then ok "live mount noatime"
  else fail "live mount ${DATA_ROOT} lacks noatime (${opts})"; fi
  if systemctl is-enabled fstrim.timer >/dev/null 2>&1; then ok "fstrim.timer"
  else fail "fstrim.timer not enabled"; fi
}
chk_swap_zram() {
  local fstab="${ROOT}/etc/fstab" sw dev bytes disk=0 zsum=0 lo hi
  if [ -r "$fstab" ] && awk '/^[[:space:]]*(#|$)/{next}
    $3=="swap" && $1!~/^\/dev\/zram/{bad=1} END{exit(bad?1:0)}' "$fstab"; then
    ok "fstab disk swap disabled"
  else fail "fstab contains active non-zram swap"; fi
  sw=$(swapon --show=NAME,SIZE --noheadings --raw --bytes 2>/dev/null) \
    || { fail "swapon query failed"; return 0; }
  while read -r dev bytes; do
    [ -n "$dev" ] || continue
    case "$dev" in /dev/zram*) zsum=$((zsum + ${bytes:-0})) ;; *) disk=1 ;; esac
  done <<< "$sw"
  lo=$((ZRAM_MIN * 1048576 - 65536)); hi=$((ZRAM_MAX * 1048576))
  if [ "$disk" -eq 0 ]; then ok "no active disk swap"
  else fail "active non-zram disk swap detected"; fi
  if [ "$zsum" -ge "$lo" ] && [ "$zsum" -le "$hi" ]; then ok "zram (${zsum}B)"
  else fail "zram out of ${ZRAM_MIN}-${ZRAM_MAX}MB (${zsum})"; fi
  if systemctl is-enabled meanders-zram.service >/dev/null 2>&1; then
    ok "meanders-zram.service enabled"; else fail "zram service disabled"; fi
}
chk_sysctl_limits() {
  local sf="${ROOT}/etc/sysctl.d/99-meanders.conf"
  local lf="${ROOT}/etc/security/limits.d/99-meanders.conf" mm fm
  if kv_ge "$sf" "vm.max_map_count" "$MAP_MIN" \
    && kv_ge "$sf" "fs.file-max" "$FMAX_MIN"; then ok "sysctl config"
  else fail "sysctl config ${sf} missing required thresholds"; fi
  mm=$(sysctl -n vm.max_map_count 2>/dev/null || echo 0)
  fm=$(sysctl -n fs.file-max 2>/dev/null || echo 0)
  if [[ $mm =~ ^[0-9]+$ ]] && [ "$mm" -ge "$MAP_MIN" ] \
    && [[ $fm =~ ^[0-9]+$ ]] && [ "$fm" -ge "$FMAX_MIN" ]; then
    ok "live sysctl vm.max_map_count=${mm} fs.file-max=${fm}"
  else fail "live sysctl below floor (map=${mm}, file-max=${fm})"; fi
  if [ -r "$lf" ] && awk -v m="$NOFILE_MIN" '
    $1=="*"&&$2=="soft"&&$3=="nofile"&&$4+0>=m{s=1}
    $1=="*"&&$2=="hard"&&$3=="nofile"&&$4+0>=m{h=1}
    $1=="*"&&$3=="nproc"&&$4+0>=1024{p=1} END{exit((s&&h&&p)?0:1)}' "$lf"; then
    ok "limits.d nofile/nproc"
  else fail "limits.d ${lf} missing nofile/nproc floors"; fi
}
chk_chrony_rtc() {
  local cf="${ROOT}/etc/systemd/system/chrony-wait.service.d/99-meanders.conf"
  local ts ws now rtc diff
  ts=$(kv_val "$cf" "TimeoutStartSec" 2>/dev/null || true)
  ws=$(awk '/^ExecStart=.*waitsync/{for(i=1;i<=NF;i++) if($i=="waitsync"){
    v=$(i+1)}} END{print v}' "$cf" 2>/dev/null || true)
  if [ -r "$cf" ] && grep -qxF "Before=time-sync.target" "$cf" \
    && grep -qxF "ExecStart=" "$cf" \
    && [[ $ts =~ ^[0-9]+$ ]] && [ "$ts" -ge 1 ] && [ "$ts" -le "$CHRONY_MAX" ] \
    && [[ $ws =~ ^[0-9]+$ ]] && [ "$ws" -ge 1 ] && [ "$ws" -le "$CHRONY_MAX" ] \
    && systemctl is-enabled chrony-wait.service >/dev/null 2>&1; then
    ok "chrony-wait bounded (${ts}s)"
  else fail "chrony-wait drop-in/enable invalid (ts=${ts}, ws=${ws})"; fi
  now=$(date -u +%s)
  if [ "$now" -ge "$MIN_EPOCH" ]; then ok "system clock sane (${now})"
  else fail "system clock below min epoch (${now} < ${MIN_EPOCH})"; fi
  if [ -r "${ROOT}/sys/class/rtc/rtc0/since_epoch" ]; then
    rtc=$(cat "${ROOT}/sys/class/rtc/rtc0/since_epoch")
    if [[ $rtc =~ ^[0-9]+$ ]]; then
      diff=$((now - rtc)); [ "$diff" -ge 0 ] || diff=$((-diff))
      if [ "$diff" -le "$RTC_DRIFT" ]; then ok "RTC sanity (drift=${diff}s)"
      else fail "RTC drift exceeds ${RTC_DRIFT}s (diff=${diff}s)"; fi
    else fail "RTC since_epoch non-numeric"; fi
  else fail "RTC since_epoch unreadable"; fi
}
chk_apt_reboot() {
  local af="${ROOT}/etc/apt/apt.conf.d/51meanders-no-auto-reboot" eff=""
  if [ -r "$af" ] \
    && grep -qxF 'Unattended-Upgrade::Automatic-Reboot "false";' "$af"; then
    ok "apt no-auto-reboot file"; else fail "missing or invalid ${af}"; fi
  if [ -n "$ROOT" ]; then
    mkdir -p "$TMP_BASE"; ACFG=$(mktemp "${TMP_BASE}/aptcfg.XXXXXX")
    printf 'Dir::Etc::parts "%s";\nDir::Etc::main "/dev/null";\n' \
      "${ROOT}/etc/apt/apt.conf.d" > "$ACFG"
    eff=$(APT_CONFIG="$ACFG" apt-config dump 2>/dev/null || true)
    rm -f "$ACFG"; ACFG=""
  else eff=$(apt-config dump 2>/dev/null || true); fi
  eff=$(printf '%s\n' "$eff" \
    | awk '/^Unattended-Upgrade::Automatic-Reboot /{v=$2} END{print v}')
  if [ "$eff" = '"false";' ]; then ok "effective apt Automatic-Reboot=false"
  else fail "effective apt Automatic-Reboot is not false (${eff})"; fi
}
parse_args "$@"; chk_units; chk_mount_guard; chk_fstab_trim
chk_swap_zram; chk_sysctl_limits; chk_chrony_rtc; chk_apt_reboot
[ "$FAIL" -eq 0 ]
