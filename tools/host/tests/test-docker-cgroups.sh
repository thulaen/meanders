#!/usr/bin/env bash
# Unit tests for setup-docker-cgroups.sh and meanders-ci-slice-guard.sh.
# REQ: REQ-04-050
# REQ: REQ-04-076
# REQ: REQ-34-021
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
SETUP="${HOST_DIR}/setup-docker-cgroups.sh"
GUARD="${HOST_DIR}/meanders-ci-slice-guard.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-dcg.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); printf 'test-dcg: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-dcg: FAIL %s\n' "$1" >&2; }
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
  else bad "$name (rc=${rc}, want=${want}, out=${out})"; fi
}
make_mock_systemctl_hdr() {
  cat > "${1}/systemctl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "systemctl $*" >> "${MOCK_STATE}/log"
kv_in() { awk -F= -v k="$2" '$1==k{v=$2} END{print v}' "$1" 2>/dev/null; }
reload_all() {
  rm -f "${MOCK_STATE}/eff."*; local base d u f k v
  for base in etc/systemd/system run/systemd/system.control; do
    for d in "${MOCK_ROOT}/${base}/"*.d; do
      [ -d "$d" ] || continue; u=${d##*/}; u=${u%.d}
      for f in "$d"/*.conf; do
        [ -r "$f" ] || continue
        for k in MemoryMax MemoryHigh MemorySwapMax; do
          v=$(kv_in "$f" "$k"); [ -n "$v" ] || continue
          printf '%s\n' "$v" > "${MOCK_STATE}/eff.${u}.${k}"
        done
      done
    done
  done
}
EOF
}
make_mock_systemctl() {
  make_mock_systemctl_hdr "$1"
  cat >> "${1}/systemctl" <<'EOF'
case "$1" in
  daemon-reload) reload_all ;;
  is-active) [ -f "${MOCK_STATE}/docker_active" ] ;;
  is-enabled) [ -f "${MOCK_STATE}/docker_enabled" ] ;;
  enable) : > "${MOCK_STATE}/docker_enabled"
    case "$*" in *--now*) : > "${MOCK_STATE}/docker_active" ;; esac ;;
  restart) : > "${MOCK_STATE}/docker_active" ;;
  set-property) shift; [ "${1:-}" != "--runtime" ] || shift
    u=$1; shift; [ ! -f "${MOCK_STATE}/fail_prop_${u}" ]
    cd="${MOCK_ROOT}/run/systemd/system.control/${u}.d"; mkdir -p "$cd"
    for kv in "$@"; do
      k=${kv%%=*}; v=${kv#*=}
      if [ -f "${MOCK_STATE}/tamper_${u}_${k}" ]; then
        v=$(cat "${MOCK_STATE}/tamper_${u}_${k}"); fi
      printf '[Slice]\n%s=%s\n' "$k" "$v" > "${cd}/50-${k}.conf"
      printf '%s\n' "$v" > "${MOCK_STATE}/eff.${u}.${k}"
    done ;;
  show) u=$2; p=""
    for a in "$@"; do
      if [ "$p" = "next" ]; then p=$a; break; fi
      if [ "$a" = "-p" ]; then p="next"; fi
    done
    if [ -r "${MOCK_STATE}/eff.${u}.${p}" ]; then
      cat "${MOCK_STATE}/eff.${u}.${p}"; else printf 'infinity\n'; fi ;;
esac
EOF
}
make_mock_docker() {
  local b=$1
  cat > "${b}/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "docker $*" >> "${MOCK_STATE}/log"
[ "$1" = "info" ] && cat "${MOCK_STATE}/docker_info" && exit 0
exit 1
EOF
  cat > "${b}/dockerd" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "dockerd $*" >> "${MOCK_STATE}/log"
if [ -f "${MOCK_STATE}/fail_dockerd" ]; then exit 1; fi
jq -e 'type == "object"' "$3" >/dev/null 2>&1
EOF
  chmod +x "${b}/"*
}
init_env() {
  local d=$1 dr=${2:-/srv/data}
  rm -rf "$d"
  mkdir -p "${d}/root/etc/docker" "${d}/root/sys/fs/cgroup" \
    "${d}/root/proc/sys/kernel/random" \
    "${d}/root/etc/systemd/system/meanders.slice.d" \
    "${d}/root/etc/systemd/system/docker.service.d" \
    "${d}/root/etc/systemd/system/user-2001.slice.d" \
    "${d}/root${dr}/meanders/tmp" "${d}/root${dr}/meanders/run" \
    "${d}/bin" "${d}/state"
  make_mock_systemctl "${d}/bin"; make_mock_docker "${d}/bin"
  printf 'cpuset cpu io memory hugetlb pids\n' \
    > "${d}/root/sys/fs/cgroup/cgroup.controllers"
  printf 'boot-1111\n' > "${d}/root/proc/sys/kernel/random/boot_id"
  printf '%s\n' '# B0.5-03' '[Unit]' "RequiresMountsFor=${dr}" '[Slice]' \
    'MemorySwapMax=0' 'TasksMax=8192' \
    > "${d}/root/etc/systemd/system/meanders.slice.d/10-hardening.conf"
  printf '%s\n' '# B0.5-03' '[Unit]' "RequiresMountsFor=${dr}" \
    > "${d}/root/etc/systemd/system/docker.service.d/99-meanders.conf"
  printf '[Slice]\nTasksMax=4096\n' \
    > "${d}/root/etc/systemd/system/user-2001.slice.d/99-admin.conf"
  cat > "${d}/root/etc/docker/daemon.json" <<EOF
{
  "data-root": "${dr}/docker",
  "insecure-registries": ["192.0.2.10:5000", "192.0.2.11:5000"],
  "log-opts": {"tag": "meanders"}
}
EOF
  printf '2|systemd|json-file|%s/docker\n' "$dr" > "${d}/state/docker_info"
  : > "${d}/state/log"
}
run_in() {
  local d=$1 dr=$2; shift 2
  PATH="${d}/bin:${PATH}" MOCK_STATE="${d}/state" MOCK_ROOT="${d}/root" \
    MEANDERS_DATA_ROOT="$dr" "$@"
}
test_setup_dry_and_happy() {
  local d="${WORK}/t-setup" r="${WORK}/t-setup/root" dj u1 u2 b1 b2
  init_env "$d"; dj="${r}/etc/docker/daemon.json"
  u1="${r}/etc/systemd/system/user@.service.d/20-meanders-delegate.conf"
  u2="${r}/etc/systemd/system/meanders.slice.d/20-cgroups.conf"
  b1=$(sha256sum "${r}/etc/systemd/system/meanders.slice.d/10-hardening.conf")
  b2=$(sha256sum "${r}/etc/systemd/system/docker.service.d/99-meanders.conf")
  assert_ok "setup --dry-run succeeds" \
    run_in "$d" /srv/data bash "$SETUP" --dry-run --root "$r"
  assert_fail "dry-run writes no user@ drop-in" test -e "$u1"
  assert_fail "dry-run writes no 20-cgroups.conf" test -e "$u2"
  assert_fail "dry-run calls no mutating commands" test -s "${d}/state/log"
  assert_ok "setup applies cleanly with leading-zero HIGH_PCT=095" \
    run_in "$d" /srv/data env MEANDERS_MEMORY_HIGH_PCT=095 \
      bash "$SETUP" --root "$r"
  assert_ok "daemon.json preserves insecure-registries" \
    jq -e '.["insecure-registries"][0] == "192.0.2.10:5000"' "$dj"
  assert_ok "daemon.json preserves extra log-opts" \
    jq -e '.["log-opts"].tag == "meanders"' "$dj"
  assert_ok "daemon.json sets json-file 50m x 3 and meanders.slice" \
    jq -e '.["log-driver"]=="json-file" and .["log-opts"]["max-size"]=="50m"
      and .["log-opts"]["max-file"]=="3"
      and .["cgroup-parent"]=="meanders.slice"' "$dj"
  assert_ok "user@ drop-in sets Delegate=memory cpu pids" \
    grep -qxF 'Delegate=memory cpu pids' "$u1"
  assert_ok "20-cgroups.conf sets MemoryMax and MemorySwapMax=0" \
    bash -c "grep -qxF 'MemoryMax=13958643712' '$u2' \
      && grep -qxF 'MemorySwapMax=0' '$u2'"
  assert_ok "B0.5-03 10-hardening.conf untouched" \
    test "$b1" = "$(sha256sum \
      "${r}/etc/systemd/system/meanders.slice.d/10-hardening.conf")"
  assert_ok "B0.5-03 99-meanders.conf untouched" \
    test "$b2" = "$(sha256sum \
      "${r}/etc/systemd/system/docker.service.d/99-meanders.conf")"
  : > "${d}/state/log"
  assert_ok "setup second run idempotent" \
    run_in "$d" /srv/data bash "$SETUP" --root "$r"
  assert_fail "second run skips docker restart" \
    grep -q 'systemctl restart' "${d}/state/log"
}
test_setup_negatives_a() {
  local d="${WORK}/t-snega" r="${WORK}/t-snega/root" bad_tmp
  bad_tmp="/t""mp/bad"
  init_env "$d"
  assert_err "reject DATA_ROOT=/" "invalid DATA_ROOT" \
    run_in "$d" / bash "$SETUP" --dry-run --root "$r"
  assert_err "reject DATA_ROOT with .." "contains .." \
    run_in "$d" /srv/../etc bash "$SETUP" --dry-run --root "$r"
  assert_err "reject live TMPDIR outside DATA_ROOT" "TMPDIR outside" \
    env MEANDERS_DATA_ROOT=/srv/data MEANDERS_TMPDIR="$bad_tmp" \
    bash "$SETUP" --dry-run
  assert_err "reject LOG_MAX_SIZE_MB=5" "below min 10" \
    run_in "$d" /srv/data env MEANDERS_DOCKER_LOG_MAX_SIZE_MB=5 \
    bash "$SETUP" --dry-run --root "$r"
  assert_err "reject LOG_MAX_SIZE_MB=250" "above max 200" \
    run_in "$d" /srv/data env MEANDERS_DOCKER_LOG_MAX_SIZE_MB=250 \
    bash "$SETUP" --dry-run --root "$r"
  assert_err "reject LOG_MAX_FILES=1" "below min 2" \
    run_in "$d" /srv/data env MEANDERS_DOCKER_LOG_MAX_FILES=1 \
    bash "$SETUP" --dry-run --root "$r"
  assert_err "reject CAP_GB=6.0" "below min" \
    run_in "$d" /srv/data env MEANDERS_CAP_GB=6.0 \
    bash "$SETUP" --dry-run --root "$r"
  assert_err "reject CAP_GB=80.0" "above max" \
    run_in "$d" /srv/data env MEANDERS_CAP_GB=80.0 \
    bash "$SETUP" --dry-run --root "$r"
  assert_err "reject cgroup-parent with leading /" "invalid cgroup-parent" \
    run_in "$d" /srv/data env MEANDERS_CGROUP_PARENT=/meanders.slice \
    bash "$SETUP" --dry-run --root "$r"
}
test_setup_negatives_b() {
  local d="${WORK}/t-snegb" r="${WORK}/t-snegb/root"
  init_env "$d"
  printf '{broken\n' > "${r}/etc/docker/daemon.json"
  assert_err "reject malformed daemon.json" "not a valid JSON object" \
    run_in "$d" /srv/data bash "$SETUP" --dry-run --root "$r"
  init_env "$d"
  printf '{"log-opts":[]}\n' > "${r}/etc/docker/daemon.json"
  assert_err "reject non-object log-opts" "log-opts" \
    run_in "$d" /srv/data bash "$SETUP" --dry-run --root "$r"
  init_env "$d"
  printf '{"data-root":"/var/lib/docker"}\n' > "${r}/etc/docker/daemon.json"
  assert_err "reject data-root on OS SSD" "data-root outside" \
    run_in "$d" /srv/data bash "$SETUP" --dry-run --root "$r"
  init_env "$d"
  printf 'cpuset io\n' > "${r}/sys/fs/cgroup/cgroup.controllers"
  assert_err "reject missing cgroup v2 controllers" "missing controller" \
    run_in "$d" /srv/data bash "$SETUP" --dry-run --root "$r"
  init_env "$d"; touch "${d}/state/fail_dockerd"
  assert_err "abort on dockerd --validate failure" "dockerd rejected" \
    run_in "$d" /srv/data bash "$SETUP" --root "$r"
  init_env "$d"
  printf '1|systemd|json-file|/srv/data/docker\n' > "${d}/state/docker_info"
  assert_err "reject docker CgroupVersion != 2" "CgroupVersion != 2" \
    run_in "$d" /srv/data bash "$SETUP" --root "$r"
  init_env "$d"
  printf '2|systemd|journald|/srv/data/docker\n' > "${d}/state/docker_info"
  assert_err "reject docker LoggingDriver != json-file" "LoggingDriver" \
    run_in "$d" /srv/data bash "$SETUP" --root "$r"
  init_env "$d"; rm -f "${r}/etc/docker/daemon.json"
  assert_ok "setup creates daemon.json and custom slice drop-in" \
    run_in "$d" /srv/data env MEANDERS_CGROUP_PARENT=custom.slice \
      bash "$SETUP" --root "$r"
  assert_ok "custom.slice.d/20-cgroups.conf written" \
    test -f "${r}/etc/systemd/system/custom.slice.d/20-cgroups.conf"
}
test_guard_lifecycle() {
  local d="${WORK}/t-grd" r="${WORK}/t-grd/root" lf
  init_env "$d"; lf="${r}/srv/data/meanders/run/ci-slice-lease.env"
  run_in "$d" /srv/data bash "$SETUP" --root "$r" >/dev/null
  assert_ok "guard status idle passes" \
    run_in "$d" /srv/data bash "$GUARD" status --root "$r"
  assert_ok "guard enter --dry-run succeeds" \
    run_in "$d" /srv/data bash "$GUARD" enter --dry-run --uid 2001 --root "$r"
  assert_fail "dry-run writes no lease" test -e "$lf"
  assert_ok "guard enter day mode shrinks meanders.slice" \
    run_in "$d" /srv/data bash "$GUARD" enter --uid 2001 --mode day --root "$r"
  assert_ok "meanders.slice shrunk to 12348030976 (11.5 GB)" \
    test "$(cat "${d}/state/eff.meanders.slice.MemoryMax")" = "12348030976"
  assert_ok "user-2001.slice capped at 1610612736 (1.5 GB)" \
    test "$(cat "${d}/state/eff.user-2001.slice.MemoryMax")" = "1610612736"
  assert_ok "guard status active passes" \
    run_in "$d" /srv/data bash "$GUARD" status --root "$r"
  assert_err "reject overlapping second enter" "active CI lease exists" \
    run_in "$d" /srv/data bash "$GUARD" enter --uid 2002 --mode day --root "$r"
  assert_err "reject leave with wrong uid" "lease uid" \
    run_in "$d" /srv/data bash "$GUARD" leave --uid 2002 --root "$r"
  assert_ok "guard leave restores meanders.slice" \
    run_in "$d" /srv/data bash "$GUARD" leave --uid 2001 --root "$r"
  assert_ok "meanders.slice restored to 13958643712 (13.0 GB)" \
    test "$(cat "${d}/state/eff.meanders.slice.MemoryMax")" = "13958643712"
  assert_ok "persistent user-2001.slice.d/99-admin.conf preserved" \
    test -f "${r}/etc/systemd/system/user-2001.slice.d/99-admin.conf"
  assert_fail "no leftover runtime control override on meanders.slice" \
    test -e "${r}/run/systemd/system.control/meanders.slice.d/50-MemoryMax.conf"
  assert_ok "setup cap update to 24.0 GB succeeds after guard cycle" \
    run_in "$d" /srv/data env MEANDERS_CAP_GB=24.0 bash "$SETUP" --root "$r"
  run_in "$d" /srv/data bash "$SETUP" --root "$r" >/dev/null
  assert_ok "guard enter test-stage shrinks to 10.6 GB" run_in "$d" /srv/data \
    bash "$GUARD" enter --uid 2001 --mode test-stage --root "$r"
  assert_ok "test-stage meanders + ci <= 13.0 GB" bash -c \
    "m=\$(cat '${d}/state/eff.meanders.slice.MemoryMax')
     c=\$(cat '${d}/state/eff.user-2001.slice.MemoryMax')
     [ \$((m + c)) -le 13958643712 ] && [ \"\$c\" -eq 2576977920 ]"
  run_in "$d" /srv/data bash "$GUARD" leave --root "$r" >/dev/null
}
test_guard_run_and_reboot() {
  local d="${WORK}/t-grun" r="${WORK}/t-grun/root" rc=0 bgp=""
  init_env "$d"; run_in "$d" /srv/data bash "$SETUP" --root "$r" >/dev/null
  assert_ok "guard run does not leak flock FD to background child" \
    run_in "$d" /srv/data bash "$GUARD" run --uid 2001 --root "$r" -- \
      bash -c "sleep 20 >/dev/null 2>&1 & echo \$! > '${d}/state/bg.pid'; true"
  bgp=$(cat "${d}/state/bg.pid" 2>/dev/null || true)
  [ -n "$bgp" ] && kill "$bgp" 2>/dev/null || true
  assert_ok "guard run restored meanders.slice after bg child" \
    test "$(cat "${d}/state/eff.meanders.slice.MemoryMax")" = "13958643712"
  run_in "$d" /srv/data bash "$GUARD" run --uid 2001 --root "$r" \
    -- bash -c 'exit 42' >/dev/null 2>&1 || rc=$?
  if [ "$rc" -eq 42 ]; then ok "guard run propagates wrapped exit code 42"
  else bad "guard run exit code=${rc} != 42"; fi
  assert_ok "guard run trap restored meanders.slice on failure" \
    test "$(cat "${d}/state/eff.meanders.slice.MemoryMax")" = "13958643712"
  run_in "$d" /srv/data bash "$GUARD" enter --uid 2001 --root "$r" >/dev/null
  rm -rf "${r}/run/systemd/system.control"
  run_in "$d" /srv/data systemctl daemon-reload
  printf 'boot-2222\n' > "${r}/proc/sys/kernel/random/boot_id"
  assert_ok "status ignores stale pre-reboot lease" \
    run_in "$d" /srv/data bash "$GUARD" status --root "$r"
  assert_ok "enter clears stale pre-reboot lease and succeeds" \
    run_in "$d" /srv/data bash "$GUARD" enter --uid 2001 --root "$r"
  run_in "$d" /srv/data bash "$GUARD" leave --root "$r" >/dev/null
}
test_guard_negatives() {
  local d="${WORK}/t-gneg" r="${WORK}/t-gneg/root" lf
  init_env "$d"; lf="${r}/srv/data/meanders/run/ci-slice-lease.env"
  run_in "$d" /srv/data bash "$SETUP" --root "$r" >/dev/null
  assert_err "reject uid=0 (root)" "invalid CI uid" \
    run_in "$d" /srv/data bash "$GUARD" enter --uid 0 --root "$r"
  assert_err "reject shrunk meanders.slice below 4 GB floor" "4 GB floor" \
    run_in "$d" /srv/data env MEANDERS_CAP_GB=8.0 bash "$GUARD" enter \
      --uid 2001 --mode test-stage --budget-gb 5.0 --root "$r"
  touch "${d}/state/fail_prop_user-2001.slice"
  assert_err "rollback meanders.slice on ci fail" "restored meanders.slice" \
    run_in "$d" /srv/data bash "$GUARD" enter --uid 2001 --root "$r"
  assert_ok "meanders.slice restored after rollback" \
    test "$(cat "${d}/state/eff.meanders.slice.MemoryMax")" = "13958643712"
  rm -f "${d}/state/fail_prop_user-2001.slice"
  printf '99999999999\n' > "${d}/state/tamper_user-2001.slice_MemoryMax"
  assert_err "detect invariant violation on enter and rollback" "invariant" \
    run_in "$d" /srv/data bash "$GUARD" enter --uid 2001 --root "$r"
  rm -f "${d}/state/tamper_user-2001.slice_MemoryMax"
  run_in "$d" /srv/data bash "$GUARD" enter --uid 2001 --root "$r" >/dev/null
  printf '1024\n' > "${d}/state/eff.user-2001.slice.MemorySwapMax"
  assert_err "status detects ci slice MemorySwapMax != 0" "MemorySwapMax" \
    run_in "$d" /srv/data bash "$GUARD" status --root "$r"
  printf '0\n' > "${d}/state/eff.user-2001.slice.MemorySwapMax"
  printf '13958643712\n' > "${d}/state/eff.meanders.slice.MemoryMax"
  assert_err "status detects combined slice sum > cap" "combined" \
    run_in "$d" /srv/data bash "$GUARD" status --root "$r"
  printf 'uid=bad!\nboot_id=boot-1111\n' > "$lf"
  assert_err "status rejects corrupt lease uid" "corrupt lease uid" \
    run_in "$d" /srv/data bash "$GUARD" status --root "$r"
  assert_err "leave rejects corrupt lease uid without --force" "corrupt uid" \
    run_in "$d" /srv/data bash "$GUARD" leave --root "$r"
  assert_ok "leave --force recovers corrupt lease" \
    run_in "$d" /srv/data bash "$GUARD" leave --force --uid 2001 --root "$r"
  printf '1024\n' > "${d}/state/eff.meanders.slice.MemorySwapMax"
  assert_err "status detects meanders MemorySwapMax != 0" "MemorySwapMax" \
    run_in "$d" /srv/data bash "$GUARD" status --root "$r"
}
test_setup_dry_and_happy
test_setup_negatives_a
test_setup_negatives_b
test_guard_lifecycle
test_guard_run_and_reboot
test_guard_negatives
printf 'test-docker-cgroups: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
