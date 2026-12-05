#!/usr/bin/env bash
# Unit & edge-case tests for tools/host/setup-ups.sh (B0.5-05).
# REQ: REQ-04-076
# REQ: REQ-14-081
# REQ: REQ-33-005
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
SETUP="${HOST_DIR}/setup-ups.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-ups.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); printf 'test-ups: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-ups: FAIL %s\n' "$1" >&2; }
assert_ok() {
  local nm=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$nm"; else bad "$nm"; fi
}
assert_rc() {
  local nm=$1 want=$2 rc=0; shift 2
  "$@" >/dev/null 2>&1 || rc=$?
  if [ "$rc" -eq "$want" ]; then ok "$nm"
  else bad "$nm (rc=${rc}, want=${want})"; fi
}
assert_out() {
  local nm=$1 want_rc=$2 pat=$3 out rc=0; shift 3
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq "$want_rc" ] && [[ "$out" == *"$pat"* ]]; then ok "$nm"
  else bad "$nm (rc=${rc}/${want_rc}, want=${pat}, out=${out})"; fi
}
make_mocks_sys() {
  local b=$1; mkdir -p "$b"
  cat > "${b}/docker" <<'EOF'
#!/usr/bin/env bash
printf 'docker %s\n' "$*" >> "${MOCK_STATE}/log"
if [[ " $* " == *" -v "* ]] || [[ " $* " == *" --volumes "* ]]; then
  printf 'FORBIDDEN_VOL_WIPE\n' >> "${MOCK_STATE}/log"; exit 99
fi
if [[ "$*" == *"ps -q"* ]] && [ -f "${MOCK_STATE}/rem_ctrs" ]; then
  cat "${MOCK_STATE}/rem_ctrs"
fi
EOF
  cat > "${b}/systemctl" <<'EOF'
#!/usr/bin/env bash
printf 'systemctl %s\n' "$*" >> "${MOCK_STATE}/log"
EOF
  cat > "${b}/shutdown" <<'EOF'
#!/usr/bin/env bash
printf 'shutdown %s\n' "$*" >> "${MOCK_STATE}/log"
EOF
  cat > "${b}/sync" <<'EOF'
#!/usr/bin/env bash
printf 'sync\n' >> "${MOCK_STATE}/log"
EOF
}
make_mocks_df() {
  local b=$1
  cat > "${b}/df" <<'EOF'
#!/usr/bin/env bash
t="${!#}"
printf 'Filesystem Inodes IUsed IFree IUse%% Mounted on\n'
if [[ "$t" == *"/srv/data"* ]]; then
  printf '/dev/sda1 %s 1000 9000 %s %s\n' \
    "${MOCK_DATA_ITOT:-60000000}" "${MOCK_DATA_IPCT:-1%}" "$t"
else
  printf '/dev/nvme0n1p2 %s 1000 9000 %s %s\n' \
    "${MOCK_ROOT_ITOT:-15000000}" "${MOCK_ROOT_IPCT:-5%}" "$t"
fi
EOF
  chmod +x "${b}/"*
}
init_env() {
  local d=$1 dr=${2:-/srv/data}
  local td="${d}/root/sys/devices/system/cpu/cpu0/thermal_throttle"
  rm -rf "$d"
  mkdir -p "${d}/root${dr}/meanders/tmp" "${d}/root${dr}/meanders/run" \
    "${d}/root${dr}/meanders/compose" "${d}/root/sys/class/hwmon/hwmon0" \
    "$td" "${d}/bin" "${d}/state"
  make_mocks_sys "${d}/bin"; make_mocks_df "${d}/bin"
  printf 'coretemp\n' > "${d}/root/sys/class/hwmon/hwmon0/name"
  printf 'Package id 0\n' > "${d}/root/sys/class/hwmon/hwmon0/temp1_label"
  printf '42000\n' > "${d}/root/sys/class/hwmon/hwmon0/temp1_input"
  printf '3\n' > "${td}/package_throttle_count"
  printf 'services: {}\n' > "${d}/root${dr}/meanders/compose/compose.yaml"
}
test_arg_and_cfg_validation() {
  local d="${WORK}/val"; init_env "$d"; local r="${d}/root"
  assert_out "reject unknown option" 1 "unknown option" bash "$SETUP" --bogus
  assert_out "reject --root /" 1 "--root != /" bash "$SETUP" --root /
  assert_out "reject missing --root" 1 "missing root" \
    bash "$SETUP" --root "${d}/nope"
  assert_out "reject relative DATA_ROOT" 1 "invalid DATA_ROOT" \
    env MEANDERS_DATA_ROOT=relative/path bash "$SETUP" --root "$r" --dry-run
  assert_out "reject DATA_ROOT .." 1 "DATA_ROOT contains .." \
    env MEANDERS_DATA_ROOT=/srv/../etc bash "$SETUP" --root "$r" --dry-run
  assert_out "reject TMPDIR outside DATA_ROOT" 1 "TMPDIR outside" \
    env MEANDERS_TMPDIR=/opt/outside-tmp bash "$SETUP" --dry-run
  assert_out "reject COMPOSE_FILE .." 1 "COMPOSE_FILE contains .." \
    env MEANDERS_COMPOSE_FILE=/srv/data/../bad.yml \
    bash "$SETUP" --root "$r" --dry-run
  assert_out "reject bad backend" 1 "bad backend" \
    bash "$SETUP" --root "$r" --backend bogus
  assert_out "reject bad ups-mode" 1 "bad ups-mode" \
    bash "$SETUP" --root "$r" --ups-mode netclient
  assert_out "reject bad UPS_NAME" 1 "invalid UPS_NAME" \
    env MEANDERS_UPS_NAME='-bad' bash "$SETUP" --root "$r" --dry-run
  assert_out "reject bad COMPOSE_PROJ" 1 "invalid COMPOSE_PROJ" \
    env MEANDERS_COMPOSE_PROJECT='BAD_PROJ' bash "$SETUP" --root "$r" --dry-run
  assert_out "reject timeout < 10" 1 "below min 10" \
    env MEANDERS_SHUTDOWN_TIMEOUT=9 bash "$SETUP" --root "$r" --dry-run
  assert_out "reject timeout > 120" 1 "above 120" \
    env MEANDERS_SHUTDOWN_TIMEOUT=121 bash "$SETUP" --root "$r" --dry-run
  assert_out "reject temp crit <= warn" 1 "TEMP_CRIT <= WARN" \
    env MEANDERS_TEMP_WARN_C=85 MEANDERS_TEMP_CRIT_C=85 \
    bash "$SETUP" --root "$r" --dry-run
  assert_out "reject inode crit <= warn" 1 "INODE_CRIT <= WARN" \
    env MEANDERS_INODE_WARN_PCT=90 MEANDERS_INODE_CRIT_PCT=85 \
    bash "$SETUP" --root "$r" --dry-run
  if [ "$EUID" -ne 0 ]; then
    assert_out "reject non-root live install" 1 "run as root" bash "$SETUP"; fi
}
test_dry_run() {
  local d="${WORK}/dry"; init_env "$d"; local r="${d}/root"
  assert_out "dry-run nut prints DRY" 0 "DRY  write ${r}/etc/nut/upsmon.conf" \
    bash "$SETUP" --root "$r" --dry-run
  if [ ! -e "${r}/etc/nut/upsmon.conf" ] \
    && [ ! -e "${r}/usr/local/sbin/meanders-ups-shutdown.sh" ]; then
    ok "dry-run creates zero files"
  else bad "dry-run created files unexpectedly"; fi
  assert_out "dry-run apcupsd prints DRY" 0 \
    "DRY  write ${r}/etc/apcupsd/doshutdown" \
    bash "$SETUP" --root "$r" --backend apcupsd --dry-run
}
test_nut_install_and_verify() {
  local d="${WORK}/nut"; init_env "$d"; local r="${d}/root" p1 p2
  local hk="${r}/usr/local/sbin/meanders-ups-shutdown.sh"
  local uf="${r}/etc/nut/upsd.users" mf="${r}/etc/nut/upsmon.conf"
  assert_ok "nut install under --root" bash "$SETUP" --root "$r"
  assert_ok "generated hook passes bash -n" bash -n "$hk"
  assert_ok "generated hook passes shellcheck" shellcheck "$hk"
  assert_ok "nut.conf MODE=none" grep -qx 'MODE=none' "${r}/etc/nut/nut.conf"
  assert_ok "upsd.conf loopback" \
    grep -qx 'LISTEN 127.0.0.1 3493' "${r}/etc/nut/upsd.conf"
  assert_ok "upsmon.conf mode 640" test "$(stat -c '%a' "$mf")" = "640"
  assert_ok "upsmon.conf LOWBATT EXEC" \
    grep -qx 'NOTIFYFLAG LOWBATT SYSLOG+WALL+EXEC' "$mf"
  assert_ok "upsd.users mode 640" test "$(stat -c '%a' "$uf")" = "640"
  p1=$(awk -F= '/password/{gsub(/ /,"",$2); print $2}' "$uf")
  if [ "${#p1}" -ge 16 ] && grep -q "monuser ${p1} primary" "$mf"; then
    ok "nut random password synced"
  else bad "nut password mismatch or short (${#p1})"; fi
  assert_out "nut idempotent rerun unchanged" 0 "unchanged ${mf}" \
    bash "$SETUP" --root "$r"
  p2=$(awk -F= '/password/{gsub(/ /,"",$2); print $2}' "$uf")
  assert_ok "nut rerun preserves password" test "$p1" = "$p2"
  local p="${d}/bin:${PATH}" cf="${r}/srv/data/meanders/compose/compose.yaml"
  assert_ok "nut --verify passes" env PATH="$p" MOCK_STATE="${d}/state" \
    MEANDERS_COMPOSE_FILE="$cf" bash "$SETUP" --root "$r" --verify
  assert_ok "nut --simulate-lowbatt passes" env PATH="$p" \
    MOCK_STATE="${d}/state" MEANDERS_COMPOSE_FILE="$cf" \
    bash "$SETUP" --root "$r" --simulate-lowbatt
  printf 'CustomPass-123456\n' > "${d}/pass.txt"
  assert_ok "custom MEANDERS_NUT_PASS_FILE" \
    env MEANDERS_NUT_PASS_FILE="${d}/pass.txt" bash "$SETUP" --root "$r"
  assert_ok "custom pass in upsmon.conf" grep -q 'CustomPass-123456' "$mf"
  printf 'bad pass spaces\n' > "${d}/badpass.txt"
  assert_out "reject bad chars in PASS_FILE" 1 "invalid NUT password chars" \
    env MEANDERS_NUT_PASS_FILE="${d}/badpass.txt" bash "$SETUP" --root "$r"
  assert_ok "nut standalone mode" \
    bash "$SETUP" --root "$r" --ups-mode standalone
  assert_ok "nut.conf MODE=standalone" \
    grep -qx 'MODE=standalone' "${r}/etc/nut/nut.conf"
}
test_nut_verify_failures() {
  local d="${WORK}/nfail"; init_env "$d"; local r="${d}/root"
  local hk="${r}/usr/local/sbin/meanders-ups-shutdown.sh"
  local p="${d}/bin:${PATH}" cf="${r}/srv/data/meanders/compose/compose.yaml"
  bash "$SETUP" --root "$r" >/dev/null
  chmod 0644 "${r}/etc/nut/upsmon.conf"
  assert_out "verify catches insecure upsmon.conf mode" 1 "insecure mode 644" \
    env PATH="$p" MOCK_STATE="${d}/state" MEANDERS_COMPOSE_FILE="$cf" \
    bash "$SETUP" --root "$r" --verify
  chmod 0640 "${r}/etc/nut/upsmon.conf"
  chmod 0644 "${r}/etc/nut/upsd.users"
  assert_out "verify catches insecure upsd.users mode" 1 "insecure mode 644" \
    env PATH="$p" MOCK_STATE="${d}/state" MEANDERS_COMPOSE_FILE="$cf" \
    bash "$SETUP" --root "$r" --verify
  chmod 0640 "${r}/etc/nut/upsd.users"
  printf '%s\n' 'LISTEN 127.0.0.1 3493' 'LISTEN 0.0.0.0 3493' \
    > "${r}/etc/nut/upsd.conf"
  assert_out "verify catches non-loopback upsd" 1 "non-loopback LISTEN" \
    env PATH="$p" MOCK_STATE="${d}/state" MEANDERS_COMPOSE_FILE="$cf" \
    bash "$SETUP" --root "$r" --verify
  bash "$SETUP" --root "$r" >/dev/null
  printf 'MODE=bogus\n' > "${r}/etc/nut/nut.conf"
  assert_out "verify catches invalid nut.conf MODE" 1 "MODE invalid" \
    env PATH="$p" MOCK_STATE="${d}/state" MEANDERS_COMPOSE_FILE="$cf" \
    bash "$SETUP" --root "$r" --verify
  bash "$SETUP" --root "$r" >/dev/null
  sed -i 's/down --timeout/down -v --timeout/' "$hk"
  assert_out "verify catches forbidden docker compose down -v" 1 \
    "shutdown hook invalid" env PATH="$p" MOCK_STATE="${d}/state" \
    MEANDERS_COMPOSE_FILE="$cf" bash "$SETUP" --root "$r" --verify
  bash "$SETUP" --root "$r" >/dev/null
  chmod 0644 "$hk"
  assert_out "verify catches non-executable hook" 1 "shutdown hook invalid" \
    env PATH="$p" MOCK_STATE="${d}/state" MEANDERS_COMPOSE_FILE="$cf" \
    bash "$SETUP" --root "$r" --verify
}
test_apcupsd_backend() {
  local d="${WORK}/apc"; init_env "$d"; local r="${d}/root"
  local ds="${r}/etc/apcupsd/doshutdown" p="${d}/bin:${PATH}"
  local cf="${r}/srv/data/meanders/compose/compose.yaml"
  assert_ok "apcupsd install under --root" \
    bash "$SETUP" --root "$r" --backend apcupsd
  assert_ok "apcupsd ISCONFIGURED=no in none mode" \
    grep -qx 'ISCONFIGURED=no' "${r}/etc/default/apcupsd"
  assert_ok "apcupsd doshutdown executable" test -x "$ds"
  assert_ok "apcupsd doshutdown exits 99" grep -qx 'exit 99' "$ds"
  assert_ok "apcupsd --verify passes" env PATH="$p" MOCK_STATE="${d}/state" \
    MEANDERS_COMPOSE_FILE="$cf" bash "$SETUP" --root "$r" \
    --backend apcupsd --verify
  assert_ok "apcupsd standalone sets ISCONFIGURED=yes" \
    bash "$SETUP" --root "$r" --backend apcupsd --ups-mode standalone
  assert_ok "ISCONFIGURED=yes confirmed" \
    grep -qx 'ISCONFIGURED=yes' "${r}/etc/default/apcupsd"
  chmod 0644 "$ds"
  assert_out "apcupsd verify catches non-exec doshutdown" 1 \
    "doshutdown missing or unwired" env PATH="$p" MOCK_STATE="${d}/state" \
    MEANDERS_COMPOSE_FILE="$cf" bash "$SETUP" --root "$r" \
    --backend apcupsd --verify
}
test_hook_sim_and_notify() {
  local d="${WORK}/hsim"; init_env "$d"; local r="${d}/root"
  local hk="${r}/usr/local/sbin/meanders-ups-shutdown.sh"
  local cf="${r}/srv/data/meanders/compose/compose.yaml"
  local lg="${d}/state/hook.log"
  bash "$SETUP" --root "$r" >/dev/null
  assert_out "hook --notify accepts upsmon message arg" 0 \
    "battery is low" env PATH="${d}/bin:${PATH}" MOCK_STATE="${d}/state" \
    NOTIFYTYPE=LOWBATT UPSNAME=testups MEANDERS_UPS_LOG_FILE="$lg" \
    "$hk" --notify "UPS testups@127.0.0.1 battery is low"
  if [ ! -e "${d}/state/log" ]; then ok "hook --notify ran zero external cmds"
  else bad "hook --notify ran external cmds"; fi
  assert_out "hook --simulate --poweroff still guards poweroff" 0 \
    "SIM step4 skip host poweroff" \
    env PATH="${d}/bin:${PATH}" MOCK_STATE="${d}/state" \
    MEANDERS_COMPOSE_FILE="$cf" MEANDERS_UPS_SIM_DOCKER=1 \
    MEANDERS_UPS_LOG_FILE="$lg" "$hk" --simulate --poweroff --event LOWBATT
  if grep -q 'stop -t 30 worker' "${d}/state/log" \
    && grep -q 'down --timeout 30' "${d}/state/log" \
    && ! grep -q 'FORBIDDEN_VOL_WIPE' "${d}/state/log" \
    && ! grep -q 'systemctl' "${d}/state/log"; then
    ok "hook sim-docker ran Runbook 2 without -v or poweroff"
  else bad "hook sim-docker log unexpected: $(cat "${d}/state/log")"; fi
  assert_rc "hook rejects bad arg" 1 "$hk" --unknown
}
test_hook_live_runbook2() {
  local d="${WORK}/hlive"; init_env "$d"; local r="${d}/root"
  local hk="${r}/usr/local/sbin/meanders-ups-shutdown.sh"
  local cf="${r}/srv/data/meanders/compose/compose.yaml"
  local lg="${d}/state/hook.log" want
  bash "$SETUP" --root "$r" >/dev/null
  assert_out "hook live FSD --poweroff runs full Runbook 2" 0 \
    "step4 invoking host poweroff" \
    env PATH="${d}/bin:${PATH}" MOCK_STATE="${d}/state" \
    MEANDERS_COMPOSE_FILE="$cf" MEANDERS_SHUTDOWN_TIMEOUT=45 \
    MEANDERS_UPS_LOG_FILE="$lg" "$hk" --event FSD --poweroff
  want=$(printf '%s\n' \
    "docker compose -p meanders -f ${cf} stop -t 45 worker" \
    "docker compose -p meanders -f ${cf} down --timeout 45" \
    "docker compose -p meanders -f ${cf} ps -q" \
    "sync" "systemctl poweroff")
  if [ "$(cat "${d}/state/log")" = "$want" ]; then
    ok "hook live Runbook 2 exact command sequence verified"
  else bad "hook live sequence mismatch: $(cat "${d}/state/log")"; fi
  printf 'ctr123\n' > "${d}/state/rem_ctrs"
  assert_out "hook logs remaining container warning safely" 0 \
    "warn remaining containers: ctr123" \
    env PATH="${d}/bin:${PATH}" MOCK_STATE="${d}/state" \
    MEANDERS_COMPOSE_FILE="$cf" MEANDERS_SHUTDOWN_TIMEOUT=999 \
    MEANDERS_UPS_LOG_FILE="$lg" "$hk" --event FSD
}
test_preflight_thermal_and_inodes() {
  local d="${WORK}/pre"; init_env "$d"; local r="${d}/root" p="${d}/bin:${PATH}"
  local tf="${r}/sys/class/hwmon/hwmon0/temp1_input"
  assert_out "preflight healthy exits 0" 0 "thermal max=42C" \
    env PATH="$p" MOCK_ROOT_IPCT="12%" MOCK_DATA_IPCT="15%" \
    bash "$SETUP" --root "$r" --preflight
  printf '86000\n' > "$tf"
  assert_out "preflight thermal WARN exits 2" 2 "WARN thermal" \
    env PATH="$p" bash "$SETUP" --root "$r" --preflight
  printf '96000\n' > "$tf"
  assert_out "preflight thermal CRIT exits 1" 1 "FAIL thermal" \
    env PATH="$p" bash "$SETUP" --root "$r" --preflight
  printf '42000\n' > "$tf"
  assert_out "preflight inode WARN (REQ-04-076 82%) exits 2" 2 \
    "WARN inode /srv/data=82%" \
    env PATH="$p" MOCK_DATA_IPCT="82%" bash "$SETUP" --root "$r" --preflight
  assert_out "preflight inode CRIT (96%) exits 1" 1 \
    "FAIL inode /srv/data=96%" \
    env PATH="$p" MOCK_DATA_IPCT="96%" bash "$SETUP" --root "$r" --preflight
  printf '72000\n' > "$tf"
  assert_out "preflight thermal WARN + inode CRIT => exits 1" 1 \
    "FAIL inode" env PATH="$p" MOCK_DATA_IPCT="96%" \
    MEANDERS_TEMP_WARN_C=70 MEANDERS_TEMP_CRIT_C=90 \
    bash "$SETUP" --root "$r" --preflight
  assert_out "preflight custom thresholds honored" 2 "WARN thermal" \
    env PATH="$p" MEANDERS_TEMP_WARN_C=70 MEANDERS_TEMP_CRIT_C=80 \
    bash "$SETUP" --root "$r" --preflight
  printf '42000\n' > "$tf"
  assert_out "preflight zero total inodes fails closed" 1 "inode unreadable" \
    env PATH="$p" MOCK_DATA_ITOT="0" MOCK_DATA_IPCT="0%" \
    bash "$SETUP" --root "$r" --preflight
  rm -rf "${r}/sys/class/hwmon/hwmon0"
  assert_out "preflight missing hwmon sensors fails closed" 1 \
    "no readable hwmon" env PATH="$p" bash "$SETUP" --root "$r" --preflight
}
test_arg_and_cfg_validation
test_dry_run
test_nut_install_and_verify
test_nut_verify_failures
test_apcupsd_backend
test_hook_sim_and_notify
test_hook_live_runbook2
test_preflight_thermal_and_inodes
printf 'test-ups: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
