#!/usr/bin/env bash
# Idempotent Dell host OS hardening script (B0.5-03).
# REQ: REQ-04-076
# REQ: REQ-33-005
# REQ: REQ-34-021
set -euo pipefail; export LC_ALL=C.UTF-8
DATA_ROOT="${MEANDERS_DATA_ROOT:-/srv/data}" TMP_BASE="${MEANDERS_TMPDIR:-}"
ZRAM_MB="${MEANDERS_ZRAM_SIZE_MB:-2048}"
MAX_MAP="${MEANDERS_MAX_MAP_COUNT:-262144}"
FILE_MAX="${MEANDERS_FILE_MAX:-2097152}"
NOFILE="${MEANDERS_NOFILE_LIMIT:-1048576}"
TASKS_MAX="${MEANDERS_SLICE_TASKS_MAX:-8192}"
CHRONY_SEC="${MEANDERS_CHRONY_TIMEOUT:-60}"
MARGIN_MB="${MEANDERS_SWAPOFF_MARGIN_MB:-512}" DRY_RUN=0 ROOT="" BIND_MNT=""
cleanup() {
  [ -z "$BIND_MNT" ] && return 0
  umount "$BIND_MNT" 2>/dev/null || true; rmdir "$BIND_MNT" 2>/dev/null || true
}
trap cleanup EXIT
ok() { printf 'harden-os: OK   %s\n' "$1"; }
dry() { printf 'harden-os: DRY  %s\n' "$1"; }
die() { printf 'harden-os: ERR  %s\n' "$1" >&2; exit 1; }
chk_int() {
  local nm=$1 v=$2 lo=$3 hi=$4
  [[ $v =~ ^[0-9]+$ ]] || die "${nm} must be integer: ${v}"
  [ "$v" -ge "$lo" ] || die "${nm} below min ${lo}: ${v}"
  [ "$hi" -eq 0 ] || [ "$v" -le "$hi" ] || die "${nm} above max ${hi}: ${v}"
}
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
  chk_int ZRAM_MB "$ZRAM_MB" 1024 2048; chk_int MAX_MAP "$MAX_MAP" 262144 0
  chk_int FILE_MAX "$FILE_MAX" 1048576 0; chk_int NOFILE "$NOFILE" 65536 0
  chk_int TASKS_MAX "$TASKS_MAX" 512 0; chk_int CHRONY_SEC "$CHRONY_SEC" 1 60
  chk_int MARGIN_MB "$MARGIN_MB" 64 0
  if [ "$DRY_RUN" -eq 0 ] && [ -z "$ROOT" ] && [ "$EUID" -ne 0 ]; then
    die "run as root (or use --dry-run / --root)"; fi
}
. "$(cd "$(dirname "$0")" && pwd -P)/lib-write.sh"
write_file() {
  local dst=$1 mode=$2 body
  body=$(cat)
  write_host_file "$dst" "$mode" "$DRY_RUN" "$body"
}
harden_core_units() {
  local sd="${ROOT}/etc/systemd/system"
  printf '%s\n' '# Managed by harden-os.sh (REQ-04-076, REQ-33-005)' '[Unit]' \
    "RequiresMountsFor=${DATA_ROOT}" 'After=time-sync.target' \
    'Wants=time-sync.target' '[Service]' "LimitNOFILE=${NOFILE}" \
    'TasksMax=infinity' \
    | write_file "${sd}/docker.service.d/99-meanders.conf" 0644
  printf '%s\n' '# Managed by harden-os.sh (REQ-04-076, REQ-34-021)' '[Unit]' \
    'Description=Meanders workload slice' 'Before=slices.target' \
    | write_file "${sd}/meanders.slice" 0644
  printf '%s\n' '# Managed by harden-os.sh (REQ-04-076, REQ-34-021)' '[Unit]' \
    "RequiresMountsFor=${DATA_ROOT}" '[Slice]' 'MemoryAccounting=yes' \
    'TasksAccounting=yes' 'MemorySwapMax=0' "TasksMax=${TASKS_MAX}" \
    | write_file "${sd}/meanders.slice.d/10-hardening.conf" 0644
}
harden_gc_units() {
  local gc_args=(--root "${ROOT}" --data-root "${DATA_ROOT}")
  [ "$DRY_RUN" -eq 1 ] && gc_args+=(--dry-run)
  bash "$(cd "$(dirname "$0")" && pwd -P)/setup-gc-units.sh" \
    "${gc_args[@]}" || die "gc unit install failed"
}

harden_gradle_caps() {
  local guh extra=()
  if [ -n "$ROOT" ]; then
    guh="${ROOT}${HOME:-/root}/.gradle"
  elif [ -n "${MEANDERS_GRADLE_USER_HOME:-}" ]; then
    guh=$MEANDERS_GRADLE_USER_HOME
  elif [ -n "${GRADLE_USER_HOME:-}" ]; then
    guh=$GRADLE_USER_HOME
  elif [ -n "${SUDO_USER:-}" ]; then
    guh="$(getent passwd "$SUDO_USER" | cut -d: -f6)/.gradle"
  else
    guh="${HOME:-/root}/.gradle"
  fi
  [ "$DRY_RUN" -eq 1 ] && extra+=(--dry-run)
  bash "$(cd "$(dirname "$0")" && pwd -P)/setup-gradle-caps.sh" \
    --gradle-user-home "$guh" \
    --stack-mb "${MEANDERS_STACK_RESERVE_MB:-0}" "${extra[@]}" \
    || { printf 'harden-os: WARN gradle caps failed\n' >&2; return 0; }
}

harden_time_zram_units() {
  local sd="${ROOT}/etc/systemd/system" za zb zc cw
  cw="/usr/bin/chronyc -h 127.0.0.1,::1 waitsync ${CHRONY_SEC} 0.1 0.0 1"
  printf '%s\n' '# Managed by harden-os.sh (REQ-04-076)' '[Unit]' \
    'Before=time-sync.target' 'Wants=time-sync.target' '[Service]' \
    'ExecStart=' "ExecStart=${cw}" "TimeoutStartSec=${CHRONY_SEC}" \
    | write_file "${sd}/chrony-wait.service.d/99-meanders.conf" 0644
  printf '%s\n' '# Managed by harden-os.sh (REQ-04-076, REQ-34-021)' 'zram' \
    | write_file "${ROOT}/etc/modules-load.d/meanders-zram.conf" 0644
  za='if swapon --show=NAME --noheadings --raw | grep -q "^/dev/zram"; '
  za+='then exit 0; fi; '
  zb="d=\$\$(zramctl -f -s ${ZRAM_MB}M -a zstd 2>/dev/null "
  zb+="|| zramctl -f -s ${ZRAM_MB}M -a lz4); "
  zb+="mkswap \"\$\$d\" && swapon -p 100 \"\$\$d\""
  zc="for d in /dev/zram*; do [ -b \"\$\$d\" ] || continue; "
  zc+="swapoff \"\$\$d\" 2>/dev/null || true; "
  zc+="zramctl -r \"\$\$d\" 2>/dev/null || true; done"
  printf '%s\n' '# Managed by harden-os.sh (REQ-04-076, REQ-34-021)' '[Unit]' \
    'Description=Meanders host-only zram swap buffer' 'After=local-fs.target' \
    '[Service]' 'Type=oneshot' 'RemainAfterExit=yes' \
    'ExecStart=/usr/sbin/modprobe zram' \
    "ExecStart=/bin/sh -eu -c '${za}${zb}'" "ExecStop=/bin/sh -c '${zc}'" \
    '[Install]' 'WantedBy=multi-user.target' \
    | write_file "${sd}/meanders-zram.service" 0644
}
harden_sys_conf() {
  local e="${ROOT}/etc"
  printf '%s\n' '# Managed by harden-os.sh (REQ-04-076, REQ-33-005)' \
    "vm.max_map_count = ${MAX_MAP}" "fs.file-max = ${FILE_MAX}" \
    'vm.swappiness = 10' | write_file "${e}/sysctl.d/99-meanders.conf" 0644
  printf '%s\n' '# Managed by harden-os.sh (REQ-33-005, REQ-34-021)' \
    "* soft nofile ${NOFILE}" "* hard nofile ${NOFILE}" \
    "root soft nofile ${NOFILE}" "root hard nofile ${NOFILE}" \
    '* soft nproc 65536' '* hard nproc 65536' \
    | write_file "${e}/security/limits.d/99-meanders.conf" 0644
  printf '%s\n' '// Managed by harden-os.sh (REQ-04-076, REQ-33-005)' \
    'Unattended-Upgrade::Automatic-Reboot "false";' \
    'Unattended-Upgrade::Automatic-Reboot-WithUsers "false";' \
    | write_file "${e}/apt/apt.conf.d/51meanders-no-auto-reboot" 0644
}
harden_fstab() {
  local fstab="${ROOT}/etc/fstab" out opts
  [ -r "$fstab" ] || die "missing ${fstab}"
  out=$(awk -v dr="$DATA_ROOT" '
    BEGIN { found=0 }
    /^[[:space:]]*(#|$)/ { print; next }
    $3 == "swap" && $1 !~ /^\/dev\/zram/ {
      print "# meanders-disabled: " $0; next
    }
    $2 == dr {
      found=1; n=split($4, a, ","); res=""; has=0
      for (i=1; i<=n; i++) {
        if (a[i]=="atime"||a[i]=="relatime"||a[i]=="strictatime") continue
        if (a[i]=="noatime") has=1
        res = (res=="" ? a[i] : res "," a[i])
      }
      if (!has) res = (res=="" ? "noatime" : res ",noatime")
      $4 = res; print; next
    }
    { print }
    END { if (!found) exit 3 }
  ' "$fstab") || die "${DATA_ROOT} missing in ${fstab}"
  printf '%s\n' "$out" | write_file "$fstab" 0644
  opts=$(findmnt -n -o OPTIONS -M "$DATA_ROOT" 2>/dev/null || true)
  [ -n "$opts" ] || die "${DATA_ROOT} is not mounted"
  if [[ ",${opts}," != *",noatime,"* ]]; then
    if [ "$DRY_RUN" -eq 1 ]; then dry "mount -o remount,noatime ${DATA_ROOT}"
    else mount -o remount,noatime "$DATA_ROOT"; ok "remounted noatime"; fi
  fi
}
harden_mountpoint() {
  local tgt
  if [ "$DRY_RUN" -eq 1 ]; then
    dry "bind-mount / and chattr +i underlying ${DATA_ROOT}"; return 0; fi
  [ -d "$TMP_BASE" ] || { mkdir -p "$TMP_BASE" && chmod 1777 "$TMP_BASE"; }
  BIND_MNT=$(mktemp -d "${TMP_BASE}/rootbind.XXXXXX")
  mount --bind "${ROOT:-/}" "$BIND_MNT"; tgt="${BIND_MNT}${DATA_ROOT}"
  [ -d "$tgt" ] && [ ! -L "$tgt" ] || die "underlying ${DATA_ROOT} invalid"
  [ -z "$(ls -A "$tgt")" ] || die "underlying ${DATA_ROOT} not empty"
  lsattr -d "$tgt" | awk '{print $1}' | grep -q 'i' || chattr +i "$tgt"
  lsattr -d "$tgt" | awk '{print $1}' | grep -q 'i' \
    || die "chattr +i check failed on ${DATA_ROOT}"
  umount "$BIND_MNT"; rmdir "$BIND_MNT"; BIND_MNT=""
  ok "chattr +i set on underlying ${DATA_ROOT}"
}
harden_runtime() {
  local sw used=0 avail_kb avail_b need_b dev bytes devs=()
  if [ "$DRY_RUN" -eq 1 ]; then
    dry "sysctl, daemon-reload, zram/fstrim/chrony-wait, swapoff"; return 0; fi
  sysctl -p "${ROOT}/etc/sysctl.d/99-meanders.conf" >/dev/null
  systemctl daemon-reload; systemctl enable --now meanders-zram.service
  sw=$(swapon --show=NAME,USED --noheadings --raw --bytes) \
    || die "swapon query failed"
  while read -r dev bytes; do
    [ -n "$dev" ] || continue
    case "$dev" in /dev/zram*) continue ;; esac
    devs+=("$dev"); used=$((used + ${bytes:-0}))
  done <<< "$sw"
  if [ "${#devs[@]}" -gt 0 ]; then
    avail_kb=$(awk '/^MemAvailable:/{print $2; exit}' "${ROOT}/proc/meminfo")
    [[ $avail_kb =~ ^[0-9]+$ ]] || die "cannot read MemAvailable"
    avail_b=$((avail_kb * 1024)); need_b=$((used + MARGIN_MB * 1048576))
    [ "$avail_b" -ge "$need_b" ] \
      || die "insufficient MemAvailable (${avail_b} < ${need_b}) for swapoff"
    for dev in "${devs[@]}"; do swapoff "$dev"; ok "swapoff ${dev}"; done
  fi
  systemctl enable --now fstrim.timer; systemctl enable chrony-wait.service
  systemctl enable --now meanders-gc.timer
  ok "runtime sysctl, zram, swapoff, timers applied"
}
parse_args "$@"; chk_cfg; harden_core_units; harden_gc_units
harden_time_zram_units
harden_sys_conf; harden_fstab; harden_mountpoint; harden_runtime
harden_gradle_caps
