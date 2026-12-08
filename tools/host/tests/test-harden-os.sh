#!/usr/bin/env bash
# Unit tests for tools/host/harden-os.sh and tools/host/verify-host.sh.
# REQ: REQ-04-076
# REQ: REQ-33-005
# REQ: REQ-34-021
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
HARDEN="${HOST_DIR}/harden-os.sh"
VERIFY="${HOST_DIR}/verify-host.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-harden.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); printf 'test-harden: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-harden: FAIL %s\n' "$1" >&2; }
assert_ok() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi
}
assert_fail() {
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then bad "$name (expected fail)"; else ok "$name"; fi
}
assert_err() {
  local name=$1 want=$2 out rc=0; shift 2
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -ne 0 ] && [[ "$out" == *"$want"* ]]; then ok "$name"
  else bad "$name (rc=${rc}, want=${want})"; fi
}
make_mocks_core() {
  local b=$1
  cat > "${b}/findmnt" <<'EOF'
#!/usr/bin/env bash
cat "${MOCK_STATE}/mount_opts"
EOF
  cat > "${b}/mount" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "mount $*" >> "${MOCK_STATE}/log"
if [ "$1" = "-o" ] && [ "$2" = "remount,noatime" ]; then
  printf 'rw,noatime\n' > "${MOCK_STATE}/mount_opts"; exit 0
fi
if [ "$1" = "--bind" ]; then
  mkdir -p "${3}${MOCK_DATA_ROOT:-/srv/data}"
  if [ -f "${MOCK_STATE}/dirty_underlying" ]; then
    touch "${3}${MOCK_DATA_ROOT:-/srv/data}/stray.dat"
  fi
  exit 0
fi
exit 1
EOF
  cat > "${b}/umount" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "umount $*" >> "${MOCK_STATE}/log"
rm -rf "${1:?}/"* 2>/dev/null || true
EOF
  cat > "${b}/lsattr" <<'EOF'
#!/usr/bin/env bash
printf '%s %s\n' "$(cat "${MOCK_STATE}/attrs")" "$2"
EOF
  cat > "${b}/chattr" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "chattr $*" >> "${MOCK_STATE}/log"
if [ "$1" = "+i" ]; then
  printf '%s\n' '----i---------e-------' > "${MOCK_STATE}/attrs"
fi
EOF
}
make_mocks_sys() {
  local b=$1
  cat > "${b}/sysctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "sysctl $*" >> "${MOCK_STATE}/log"
if [ "$1" = "-p" ]; then
  awk -F= '/vm\.max_map_count/{gsub(/[[:space:]]/,"",$2);print $2}' \
    "$2" > "${MOCK_STATE}/max_map"
  awk -F= '/fs\.file-max/{gsub(/[[:space:]]/,"",$2);print $2}' \
    "$2" > "${MOCK_STATE}/file_max"
  exit 0
fi
if [ "$1" = "-n" ] && [ "$2" = "vm.max_map_count" ]; then
  cat "${MOCK_STATE}/max_map"; exit 0
fi
if [ "$1" = "-n" ] && [ "$2" = "fs.file-max" ]; then
  cat "${MOCK_STATE}/file_max"; exit 0
fi
exit 1
EOF
  cat > "${b}/systemctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "systemctl $*" >> "${MOCK_STATE}/log"
case "$1" in
  daemon-reload) exit 0 ;;
  enable)
    u="${!#}"
    case "$u" in meanders-*) ;; *) printf '%s\n' "$u" \
      >> "${MOCK_STATE}/enabled"; exit 0 ;; esac
    [ -z "${MOCK_ROOT:-}" ] || [ ! -d "${MOCK_ROOT}/etc/systemd/system" ] \
      || [ -e "${MOCK_ROOT}/etc/systemd/system/${u}" ] \
      || [ -d "${MOCK_ROOT}/etc/systemd/system/${u}.d" ] \
      || { printf 'unit %s not installed\n' "$u" >&2; exit 1; }
    printf '%s\n' "$u" >> "${MOCK_STATE}/enabled"
    [ "$u" != "meanders-zram.service" ] || printf '/dev/zram0 %s\n' \
      "${MOCK_ZRAM_BYTES:-2147483648}" > "${MOCK_STATE}/zram_swap" ;;
  is-enabled) grep -qxF "$2" "${MOCK_STATE}/enabled" ;;
esac
EOF
}
make_mocks_swap() {
  local b=$1
  cat > "${b}/swapon" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *--show=NAME,USED*)
    cat "${MOCK_STATE}/disk_used" "${MOCK_STATE}/zram_used" 2>/dev/null || true
    ;;
  *--show=NAME,SIZE*)
    cat "${MOCK_STATE}/disk_size" "${MOCK_STATE}/zram_swap" 2>/dev/null || true
    ;;
  *) exit 1 ;;
esac
EOF
  cat > "${b}/swapoff" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "swapoff $*" >> "${MOCK_STATE}/log"
: > "${MOCK_STATE}/disk_used"; : > "${MOCK_STATE}/disk_size"
EOF
  chmod +x "${b}/"*
}
init_env() {
  local d=$1 dr=${2:-/srv/data}
  rm -rf "$d"
  mkdir -p "${d}/root/etc/apt/apt.conf.d" "${d}/root/proc" \
    "${d}/root/sys/class/rtc/rtc0" "${d}/root${dr}/meanders/tmp" \
    "${d}/bin" "${d}/state"
  make_mocks_core "${d}/bin"; make_mocks_sys "${d}/bin"
  make_mocks_swap "${d}/bin"
  printf '%s\n' '# fstab' \
    '/dev/nvme0n1p2 / ext4 defaults 0 1' \
    '/swap.img none swap sw 0 0' \
    "UUID=1234 ${dr} ext4 defaults,relatime 0 2" > "${d}/root/etc/fstab"
  printf 'MemTotal:       16000000 kB\nMemAvailable:   12000000 kB\n' \
    > "${d}/root/proc/meminfo"
  date -u +%s > "${d}/root/sys/class/rtc/rtc0/since_epoch"
  printf 'rw,relatime\n' > "${d}/state/mount_opts"
  printf '%s\n' '--------------e-------' > "${d}/state/attrs"
  printf '65530\n' > "${d}/state/max_map"
  printf '500000\n' > "${d}/state/file_max"
  printf '/swap.img 2800000000\n' > "${d}/state/disk_used"
  printf '/swap.img 8589934592\n' > "${d}/state/disk_size"
  : > "${d}/state/zram_swap"; : > "${d}/state/zram_used"
  : > "${d}/state/enabled"; : > "${d}/state/log"
}
run_in() {
  local d=$1 dr=$2; shift 2
  PATH="${d}/bin:${PATH}" MOCK_STATE="${d}/state" MOCK_DATA_ROOT="$dr" \
    MOCK_ROOT="${d}/root" MEANDERS_DATA_ROOT="$dr" "$@"
}
test_dry_run() {
  local d="${WORK}/t-dry"
  init_env "$d"
  assert_ok "harden --dry-run succeeds" \
    run_in "$d" /srv/data bash "$HARDEN" --dry-run --root "${d}/root"
  assert_fail "dry-run creates no docker drop-in" \
    test -e "${d}/root/etc/systemd/system/docker.service.d/99-meanders.conf"
  assert_fail "dry-run creates no gc units" \
    test -e "${d}/root/etc/systemd/system/meanders-gc.service"
  assert_fail "dry-run creates no gc timer" \
    test -e "${d}/root/etc/systemd/system/meanders-gc.timer"
  assert_fail "dry-run creates no gradle caps" \
    test -e "${d}/root${HOME}/.gradle/gradle.properties"
  assert_ok "dry-run leaves fstab untouched" \
    grep -q 'relatime' "${d}/root/etc/fstab"
  assert_fail "dry-run calls no mutating commands" \
    test -s "${d}/state/log"
}
test_happy_and_idempotent() {
  local d="${WORK}/t-happy" r="${WORK}/t-happy/root"
  init_env "$d"
  assert_ok "harden applies cleanly" \
    run_in "$d" /srv/data bash "$HARDEN" --root "$r"
  assert_ok "gradle fork caps written under the staging root" \
    grep -q '^# BEGIN meanders-managed' \
    "${r}${HOME}/.gradle/gradle.properties"
  assert_ok "verify-host passes after harden" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  assert_ok "fstab has noatime without relatime" \
    grep -Eq '/srv/data[[:space:]]+ext4[[:space:]]+defaults,noatime[[:space:]]'\
    "${r}/etc/fstab"
  assert_ok "fstab commented out /swap.img" \
    grep -q '^# meanders-disabled: /swap.img' "${r}/etc/fstab"
  assert_ok "remount noatime called" \
    grep -q 'mount -o remount,noatime /srv/data' "${d}/state/log"
  assert_ok "chattr +i called" grep -q 'chattr +i' "${d}/state/log"
  assert_ok "swapoff called" grep -q 'swapoff /swap.img' "${d}/state/log"
  assert_ok "meanders-zram.service escapes systemd vars" \
    grep -qF "\$\$d" "${r}/etc/systemd/system/meanders-zram.service"
  : > "${d}/state/log"
  assert_ok "harden second run idempotent" \
    run_in "$d" /srv/data bash "$HARDEN" --root "$r"
  assert_fail "second run skips chattr +i" grep -q 'chattr' "${d}/state/log"
  assert_fail "second run skips remount" grep -q 'remount' "${d}/state/log"
  assert_fail "second run skips swapoff" grep -q 'swapoff' "${d}/state/log"
}
test_harden_negatives() {
  local d="${WORK}/t-hneg" r="${WORK}/t-hneg/root" bad_tmp
  bad_tmp="/t""mp/bad"
  init_env "$d"
  assert_err "reject DATA_ROOT=/" "invalid DATA_ROOT" \
    run_in "$d" / bash "$HARDEN" --dry-run --root "$r"
  assert_err "reject DATA_ROOT with .." "contains .." \
    run_in "$d" /srv/../etc bash "$HARDEN" --dry-run --root "$r"
  assert_err "reject live TMPDIR outside DATA_ROOT" "TMPDIR outside" \
    env MEANDERS_DATA_ROOT=/srv/data MEANDERS_TMPDIR="$bad_tmp" \
    bash "$HARDEN" --dry-run
  assert_err "reject ZRAM_SIZE_MB=512" "below min 1024" \
    run_in "$d" /srv/data env MEANDERS_ZRAM_SIZE_MB=512 \
    bash "$HARDEN" --dry-run --root "$r"
  assert_err "reject ZRAM_SIZE_MB=4096" "above max 2048" \
    run_in "$d" /srv/data env MEANDERS_ZRAM_SIZE_MB=4096 \
    bash "$HARDEN" --dry-run --root "$r"
  assert_err "reject CHRONY_TIMEOUT=61" "above max 60" \
    run_in "$d" /srv/data env MEANDERS_CHRONY_TIMEOUT=61 \
    bash "$HARDEN" --dry-run --root "$r"
  assert_err "reject MAX_MAP_COUNT=65536" "below min 262144" \
    run_in "$d" /srv/data env MEANDERS_MAX_MAP_COUNT=65536 \
    bash "$HARDEN" --dry-run --root "$r"
  assert_err "reject unknown flag" "unknown option" bash "$HARDEN" --bogus
  assert_err "reject --root /" "--root cannot be /" \
    bash "$HARDEN" --dry-run --root /
  assert_err "reject --root ///" "--root cannot be /" \
    bash "$HARDEN" --dry-run --root ///
  assert_err "verify reject --root ///" "--root cannot be /" \
    bash "$VERIFY" --root ///
}
test_harden_guards() {
  local d="${WORK}/t-hgrd" r="${WORK}/t-hgrd/root"
  init_env "$d"
  touch "${d}/state/dirty_underlying"
  assert_err "refuse chattr +i on non-empty underlying dir" "not empty" \
    run_in "$d" /srv/data bash "$HARDEN" --root "$r"
  rm -f "${d}/state/dirty_underlying"
  printf 'MemAvailable: 1000000 kB\n' > "${r}/proc/meminfo"
  assert_err "refuse swapoff with insufficient MemAvailable" "MemAvailable" \
    run_in "$d" /srv/data bash "$HARDEN" --root "$r"
  init_env "$d" /mnt/custom-data
  assert_ok "custom DATA_ROOT hardens" \
    run_in "$d" /mnt/custom-data bash "$HARDEN" --root "$r"
  assert_ok "custom DATA_ROOT verifies" \
    run_in "$d" /mnt/custom-data bash "$VERIFY" --root "$r"
}
test_verify_negatives_a() {
  local d="${WORK}/t-vnega" r="${WORK}/t-vnega/root"
  init_env "$d"
  run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  sed -i 's/MemorySwapMax=0/MemorySwapMax=1G/' \
    "${r}/etc/systemd/system/meanders.slice.d/10-hardening.conf"
  assert_fail "detect MemorySwapMax != 0" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf '%s\n' '--------------e-------' > "${d}/state/attrs"
  assert_fail "detect missing chattr +i" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf 'rw,relatime\n' > "${d}/state/mount_opts"
  assert_fail "detect live mount missing noatime" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf '/swap.img 8589934592\n' > "${d}/state/disk_size"
  assert_fail "detect active disk swap" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf '/dev/zram0 536870912\n' > "${d}/state/zram_swap"
  assert_fail "detect zram below 1 GB" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  printf '/dev/zram0 3221225472\n' > "${d}/state/zram_swap"
  assert_fail "detect zram above 2 GB" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
}
test_verify_negatives_b() {
  local d="${WORK}/t-vnegb" r="${WORK}/t-vnegb/root"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf '65530\n' > "${d}/state/max_map"
  assert_fail "detect live vm.max_map_count < 262144" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  sed -i 's/1048576/1024/g' "${r}/etc/security/limits.d/99-meanders.conf"
  assert_fail "detect limits.d nofile < 65536" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  sed -i 's/TimeoutStartSec=60/TimeoutStartSec=120/' \
    "${r}/etc/systemd/system/chrony-wait.service.d/99-meanders.conf"
  assert_fail "detect chrony-wait > 60s" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf '1000000000\n' > "${r}/sys/class/rtc/rtc0/since_epoch"
  assert_fail "detect RTC drift > 300s" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf 'Unattended-Upgrade::Automatic-Reboot "true";\n' \
    > "${r}/etc/apt/apt.conf.d/99bad-override"
  assert_fail "detect effective apt Automatic-Reboot=true override" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
}
test_verify_negatives_c() {
  local d="${WORK}/t-vnegc" r="${WORK}/t-vnegc/root"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf 'MemorySwapMax=1G\n' \
    >> "${r}/etc/systemd/system/meanders.slice.d/10-hardening.conf"
  assert_fail "detect later MemorySwapMax override" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf 'TimeoutStartSec=120\n' \
    >> "${r}/etc/systemd/system/chrony-wait.service.d/99-meanders.conf"
  assert_fail "detect later TimeoutStartSec override" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  printf 'BrokenSyntaxWithoutSemicolon\n' > "${r}/etc/apt/apt.conf.d/98broken"
  assert_err "detect malformed apt.conf.d cleanly" "Automatic-Reboot" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
  assert_fail "no leaked aptcfg temp file" \
    bash -c "compgen -G '${r}/srv/data/meanders/tmp/aptcfg.*' >/dev/null"
  init_env "$d"; run_in "$d" /srv/data bash "$HARDEN" --root "$r" >/dev/null
  grep -v '^fstrim\.timer$' "${d}/state/enabled" > "${d}/state/enabled.new"
  mv "${d}/state/enabled.new" "${d}/state/enabled"
  assert_fail "detect disabled fstrim.timer" \
    run_in "$d" /srv/data bash "$VERIFY" --root "$r"
}
test_dry_run
test_happy_and_idempotent
test_harden_negatives
test_harden_guards
test_verify_negatives_a
test_verify_negatives_b
test_verify_negatives_c
printf 'test-harden-os: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
