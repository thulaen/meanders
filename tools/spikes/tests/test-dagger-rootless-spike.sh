#!/usr/bin/env bash
# Unit and edge-case tests for tools/spikes/dagger-rootless-spike.sh (B0.5-10).
# REQ: REQ-18-011
# REQ: REQ-23-060
# REQ: REQ-33-001
set -euo pipefail
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd -P)
SCRIPT=$(cd "${HERE}/.." && pwd -P)/dagger-rootless-spike.sh
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-dgr-spike.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
cd "$WORK"

PASS=0 FAIL=0
ALLOW="${WORK}/srvdata" DATA="${WORK}/srvdata/meanders"
RLESS="${DATA}/rootless-ci" MOCK="${WORK}/bin" PROC="${WORK}/proc"
OUTSIDE="${WORK}/outside" SSD="${WORK}/osssd" OSTMP="${WORK}/ostmp"
mkdir -p "${DATA}/cache/dagger" "${DATA}/tmp" "${RLESS}/home" "${RLESS}/tmp" \
  "${RLESS}/run" "${RLESS}/docker-data/volumes/v1/_data" "${RLESS}/config" \
  "$MOCK" "${PROC}/4242" "${PROC}/1" "${OUTSIDE}/tmp" "$SSD" "$OSTMP"
for _p in 4242 1; do
  printf 'Uid:\t1001\t1001\t1001\t1001\n' > "${PROC}/${_p}/status"
  printf '0::/user.slice/user-1001.slice/user@1001.service/docker-1.scope\n' \
    > "${PROC}/${_p}/cgroup"
  printf '  0 1001 1\n  1 165536 65536\n' > "${PROC}/${_p}/uid_map"
done

ok() { PASS=$((PASS + 1)); }
bad() { printf 'FAIL: %s\n' "$*" >&2; FAIL=$((FAIL + 1)); }
assert_pass() {
  local n=$1; shift
  if "$@" >/dev/null 2>&1; then ok; else bad "$n (expected pass)"; fi
}
assert_fail() {
  local n=$1 pat=$2; shift 2; local out="" rc=0
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq 0 ]; then bad "$n (expected fail, got 0)"
  elif [ -n "$pat" ] && ! printf '%s\n' "$out" | grep -qE "$pat"; then
    bad "$n (missing '$pat' in: $out)"
  else ok; fi
}
assert_eq() {
  if [ "$2" = "$3" ]; then ok; else bad "$1 (got='$2' want='$3')"; fi
}
assert_has() {
  if printf '%s\n' "$2" | grep -qF "$3"; then ok; else bad "$1"; fi
}

write_mocks_a() {
  cat > "${MOCK}/dagger" <<EOF
#!/usr/bin/env bash
[ -f "${WORK}/dcfg" ] && source "${WORK}/dcfg"
if [ "\${1:-}" = "version" ]; then
  [ -n "\${M_VDIRTY:-}" ] && printf 'v\n' > "\${M_VDIRTY}/vleak"
  case "\${M_DVER:-ok}" in
    ok) echo 'dagger v0.21.12 (image://registry.dagger.io/engine:v0.21.12)' ;;
    quote) printf 'dagger v0.21.12 "q"\t\\\\x\n' ;;
    old) echo 'dagger v0.20.9' ;;
    fail) exit 1 ;;
  esac; exit 0
fi
[ -n "\${M_DIRTY:-}" ] && printf 'x\n' > "\${M_DIRTY}/leak"
[ -n "\${M_SPOOF:-}" ] && printf '%s\n' "\${M_SPOOF}" >&2
cat >/dev/null
case "\${M_DOUT:-ok}" in
  ok) echo '{"stdout":"DAGGER_ROOTLESS_OK uid=0 arch=x86_64"}' ;;
  bad) echo '{"stdout":"NO_MARKER"}' ;;
  fail) exit 1 ;;
esac
EOF
  cat > "${MOCK}/id" <<'EOF'
#!/usr/bin/env bash
[ "${M_ID:-ok}" = "missing" ] && exit 1
if [ "$1" = "-u" ]; then echo "${M_UID:-1001}"; exit 0; fi
if [ "$1" = "-Gn" ]; then echo "${M_GRPS:-meanders-ci}"; exit 0; fi
exit 1
EOF
  cat > "${MOCK}/getent" <<EOF
#!/usr/bin/env bash
[ "\${M_GETENT:-ok}" = "fail" ] && exit 1
echo "meanders-ci:x:\${M_UID:-1001}:1001::\${M_HOME:-${RLESS}/home}:/bin/bash"
EOF
  chmod +x "${MOCK}/dagger" "${MOCK}/id" "${MOCK}/getent"
}

write_mocks_b() {
  cat > "${MOCK}/sudo" <<'EOF'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do
  case "$1" in -n) shift ;; -u) shift 2 ;; *) break ;; esac
done
unset DAGGER_CACHE_DIR XDG_CACHE_HOME TMPDIR MEANDERS_DATA_ROOT
exec "$@"
EOF
  cat > "${MOCK}/systemctl" <<'EOF'
#!/usr/bin/env bash
if [ "$2" = "meanders.slice" ]; then echo "${M_MMEM:-12348030976}"; exit 0; fi
if [ "$4" = "MemoryMax" ]; then echo "${M_CMEM:-1610612736}"; exit 0; fi
if [ "$4" = "MemorySwapMax" ]; then echo "${M_CSWAP:-0}"; exit 0; fi
echo "0"
EOF
  cat > "${MOCK}/guard.sh" <<'EOF'
#!/usr/bin/env bash
cmd=$1; shift
if [ "$cmd" = "status" ]; then
  if [ "${M_GSTAT:-idle}" = "idle" ]; then
    echo "ci-slice-guard: OK   idle meanders.slice=13958643712"; exit 0
  fi
  echo "ci-slice-guard: OK   active uid=1001"; exit 0
fi
[ "${M_GRUN:-ok}" = "fail" ] && { echo "guard boom" >&2; exit 1; }
while [ $# -gt 0 ]; do [ "$1" = "--" ] && { shift; break; }; shift; done
"$@"
EOF
  chmod +x "${MOCK}/sudo" "${MOCK}/systemctl" "${MOCK}/guard.sh"
}

write_mocks_c() {
  cat > "${MOCK}/docker" <<EOF
#!/usr/bin/env bash
h=""; if [ "\${1:-}" = "-H" ]; then h="\$2"; shift 2; fi
if [ "\$h" = "unix://${WORK}/rootful.sock" ]; then
  if [ "\${1:-}" = "info" ]; then
    case "\${M_RF:-deny}" in
      allow) echo "rootful ok"; exit 0 ;;
      other) echo "daemon unreachable" >&2; exit 1 ;;
      deny) echo "permission denied on docker API" >&2; exit 1 ;;
    esac
  fi
  [ "\${1:-}" = "ps" ] && { printf '%s' "\${M_RPS:-}"; exit 0; }
fi
case "\${1:-}" in
  info)
    r="\${M_DROOT:-${RLESS}/docker-data}"
    cg="\${M_CGV:-2}"; sec="\${M_SEC:-[name=rootless]}"
    cd="\${M_CGD:-systemd}"
    printf 'RootDir=%s|CgroupDriver=%s|CgroupVersion=%s|' "\$r" "\$cd" "\$cg"
    printf 'Sec=%s|Driver=overlayfs\n' "\$sec" ;;
  ps) echo "\${M_CID-abc123}" ;;
  inspect)
    if [[ "\$*" == *"State.Pid"* ]]; then echo "\${M_EPID:-4242}"
    else echo "\${M_EMNT:-${RLESS}/docker-data/volumes/v1/_data}"; fi ;;
esac
EOF
  chmod +x "${MOCK}/docker"
}

run_sp() {
  env SPIKE_ENV_FILE="" SPIKE_DAGGER_BIN="${MOCK}/dagger" \
    SPIKE_DOCKER_BIN="${MOCK}/docker" SPIKE_ID_BIN="${MOCK}/id" \
    SPIKE_GETENT_BIN="${MOCK}/getent" SPIKE_SUDO_BIN="${MOCK}/sudo" \
    SPIKE_SYSTEMCTL_BIN="${MOCK}/systemctl" \
    SPIKE_SLICE_GUARD="${MOCK}/guard.sh" \
    SPIKE_ROOTFUL_SOCK="${WORK}/rootful.sock" SPIKE_OS_TMP_DIR="$OSTMP" \
    SPIKE_PROC_ROOT="$PROC" SPIKE_OS_SSD_DIRS="${SSD}/a:${SSD}/b" \
    MEANDERS_ALLOWED_PREFIX="$ALLOW" MEANDERS_DATA_ROOT="$DATA" \
    DAGGER_CACHE_DIR="${DATA}/cache/dagger" XDG_CACHE_HOME="${DATA}/cache" \
    TMPDIR="${DATA}/tmp" HOME="$WORK" "$@"
}

test_cli_and_env() {
  assert_pass "help" bash "$SCRIPT" --help
  assert_fail "unknown opt" "unknown option" run_sp bash "$SCRIPT" --nope
  assert_fail "bad format" "" run_sp bash "$SCRIPT" --format xml --dry-run
  assert_fail "bad mode" "Invalid mode" run_sp bash "$SCRIPT" --mode nope
  assert_fail "bad user" "Invalid user" run_sp bash "$SCRIPT" --ci-user BAD
  assert_fail "empty user" "" run_sp bash "$SCRIPT" --ci-user ""
  assert_fail "missing env" "not found" env SPIKE_ENV_FILE="${WORK}/no.sh" \
    bash "$SCRIPT" --dry-run
  ln -s "${WORK}/no.sh" "${WORK}/env-link.sh"
  assert_fail "symlink env" "Symlink" env SPIKE_ENV_FILE="${WORK}/env-link.sh" \
    bash "$SCRIPT" --dry-run
  mkdir -p "${WORK}/env-dir"
  assert_fail "dir env" "not a regular" env SPIKE_ENV_FILE="${WORK}/env-dir" \
    bash "$SCRIPT" --dry-run
  printf 'export MEANDERS_DATA_ROOT="%s"\n' "$DATA" > "${WORK}/good.sh"
  assert_pass "good env file" env SPIKE_ENV_FILE="${WORK}/good.sh" \
    SPIKE_DAGGER_BIN="${MOCK}/dagger" SPIKE_ID_BIN="${MOCK}/id" \
    SPIKE_GETENT_BIN="${MOCK}/getent" SPIKE_SLICE_GUARD="${MOCK}/guard.sh" \
    SPIKE_OS_SSD_DIRS="${SSD}/a" SPIKE_OS_TMP_DIR="$OSTMP" \
    MEANDERS_ALLOWED_PREFIX="$ALLOW" DAGGER_CACHE_DIR="${DATA}/cache/dagger" \
    XDG_CACHE_HOME="${DATA}/cache" TMPDIR="${DATA}/tmp" \
    bash "$SCRIPT" --dry-run
  assert_fail "unset HOME" "HOME is unset" env -u HOME SPIKE_ENV_FILE="" \
    SPIKE_OS_SSD_DIRS="" MEANDERS_ALLOWED_PREFIX="$ALLOW" \
    MEANDERS_DATA_ROOT="$DATA" DAGGER_CACHE_DIR="${DATA}/cache/dagger" \
    XDG_CACHE_HOME="${DATA}/cache" TMPDIR="${DATA}/tmp" bash "$SCRIPT" --dry-run
}

test_paths_and_report() {
  assert_fail "allow root /" "Allowed prefix" run_sp \
    env MEANDERS_ALLOWED_PREFIX="/" bash "$SCRIPT" --dry-run
  assert_fail "data outside" "MEANDERS_DATA_ROOT.*outside" run_sp \
    env MEANDERS_DATA_ROOT="$OUTSIDE" DAGGER_CACHE_DIR="${OUTSIDE}/tmp" \
    XDG_CACHE_HOME="${OUTSIDE}/tmp" TMPDIR="${OUTSIDE}/tmp" \
    bash "$SCRIPT" --dry-run
  assert_fail "rel path" "absolute" run_sp \
    env TMPDIR="rel/tmp" bash "$SCRIPT" --dry-run
  assert_fail "dotdot path" "must not contain" run_sp \
    env TMPDIR="${DATA}/../tmp" bash "$SCRIPT" --dry-run
  assert_fail "dbl slash" "//" run_sp \
    env TMPDIR="${DATA}//tmp" bash "$SCRIPT" --dry-run
  ln -s "$DATA" "${ALLOW}/symdata"
  assert_fail "symlink trailing slash" "Symlink" run_sp \
    env MEANDERS_DATA_ROOT="${ALLOW}/symdata/" bash "$SCRIPT" --dry-run
  assert_fail "rless outside" "ROOTLESS_ROOT.*outside" run_sp \
    env SPIKE_ROOTLESS_ROOT="${OUTSIDE}/rl" bash "$SCRIPT" --dry-run
  assert_fail "sock outside" "outside" run_sp \
    env SPIKE_DOCKER_SOCK="${DATA}/docker.sock" bash "$SCRIPT" --dry-run
  ln -s "${RLESS}/run/docker.sock" "${WORK}/rf-link.sock"
  assert_fail "sock eq rootful" "equals rootful" run_sp \
    env SPIKE_ROOTFUL_SOCK="${WORK}/rf-link.sock" bash "$SCRIPT" --dry-run
  assert_fail "cache outside" "outside" run_sp \
    env DAGGER_CACHE_DIR="${OUTSIDE}/tmp" bash "$SCRIPT" --dry-run
  assert_fail "rep dash" "starts with" run_sp \
    bash "$SCRIPT" --dry-run --report -x
  assert_fail "rep slash" "ends with" run_sp \
    bash "$SCRIPT" --dry-run --report "${WORK}/r/"
  assert_fail "rep dotdot" "has '\.\.'" run_sp \
    bash "$SCRIPT" --dry-run --report "../r"
  assert_fail "rep dir" "Report path is directory" run_sp \
    bash "$SCRIPT" --dry-run --report "$WORK"
  ln -s "$WORK" "${WORK}/symdir"
  assert_fail "rep symlink parent" "Symlink" run_sp \
    bash "$SCRIPT" --dry-run --report "${WORK}/symdir/out.txt"
}

test_user_and_version() {
  assert_fail "old dagger" "v0.21" run_sp \
    env M_DVER=old bash "$SCRIPT" --dry-run
  assert_fail "dagger fail" "failed" run_sp \
    env M_DVER=fail bash "$SCRIPT" --dry-run
  assert_fail "missing user" "missing" run_sp \
    env M_ID=missing bash "$SCRIPT" --dry-run
  assert_fail "root uid 0" "non-root" run_sp \
    env M_UID=0 bash "$SCRIPT" --dry-run
  for g in root sudo wheel docker lxd adm; do
    assert_fail "forbidden $g" "forbidden" run_sp \
      env M_GRPS="meanders-ci $g" bash "$SCRIPT" --dry-run
  done
  assert_fail "home outside" "outside" run_sp \
    env M_HOME="${OUTSIDE}/home" bash "$SCRIPT" --dry-run
  local j; j=$(run_sp env M_DVER=quote bash "$SCRIPT" --dry-run --format json)
  assert_has "dry-run json null" "$j" '"os_ssd_clean":null'
  assert_has "json_esc quotes/tab/bs" "$j" '\"q\" \\x'
}

test_live_and_daemon() {
  local rep="${WORK}/rep/out.json" out perm rtxt
  out=$(run_sp bash "$SCRIPT" --format json --report "$rep")
  assert_has "live json status" "$out" '"status":"PASS"'
  assert_has "live ssd clean" "$out" '"os_ssd_clean":true'
  assert_has "live dagger ok" "$out" 'DAGGER_ROOTLESS_OK'
  perm=$(stat -c '%a' "$rep"); assert_eq "report mode 644" "$perm" "644"
  rtxt=$(cat "$rep"); assert_eq "report content eq out" "$rtxt" "$out"
  assert_pass "report valid json" jq -e '.status=="PASS" and .os_ssd_clean' \
    "$rep"
  assert_pass "live text" run_sp bash "$SCRIPT" --format text --mode test-stage
  assert_pass "live md" run_sp bash "$SCRIPT" --format markdown
  assert_fail "rf allow" "unexpectedly accessed" run_sp \
    env M_RF=allow bash "$SCRIPT"
  assert_fail "rf other" "failed unexpectedly" run_sp \
    env M_RF=other bash "$SCRIPT"
  assert_fail "not rootless" "not rootless" run_sp \
    env M_SEC="[seccomp]" bash "$SCRIPT"
  assert_fail "cgroup v1" "cgroup v2" run_sp env M_CGV=1 bash "$SCRIPT"
  assert_fail "bad cg drv" "Bad cgroup driver" run_sp \
    env M_CGD=cgroupfs bash "$SCRIPT"
  assert_fail "droot outside" "outside" run_sp \
    env M_DROOT="${OUTSIDE}/d" bash "$SCRIPT"
  mkdir -p "${SSD}/a"
  printf 'M_DIRTY=%s\n' "${SSD}/a" > "${WORK}/dcfg"
  assert_fail "ssd dirtied" "OS-SSD cache dirtied" run_sp bash "$SCRIPT"
  rm -rf "${SSD}/a" "${WORK}/dcfg"
  mkdir -p "${SSD}/a"
  printf 'M_VDIRTY=%s\n' "${SSD}/a" > "${WORK}/dcfg"
  assert_fail "ssd dirtied by version" "OS-SSD cache dirtied" \
    run_sp bash "$SCRIPT"
  rm -rf "${SSD}/a" "${WORK}/dcfg"
  ln -s "${WORK}/ssd-real" "${SSD}/a"; mkdir -p "${WORK}/ssd-real"
  printf 'M_DIRTY=%s\n' "${WORK}/ssd-real" > "${WORK}/dcfg"
  assert_fail "ssd symlink dir dirty" "OS-SSD cache dirtied" \
    run_sp bash "$SCRIPT"
  rm -rf "${SSD}/a" "${WORK}/ssd-real" "${WORK}/dcfg"
}

test_markers_and_guard() {
  assert_fail "guard fail" "Guarded rootless" run_sp \
    env M_GRUN=fail bash "$SCRIPT"
  assert_fail "guard not idle" "idle state" run_sp \
    env M_GSTAT=active bash "$SCRIPT"
  assert_fail "mem unbounded" "unbounded" run_sp \
    env M_CMEM=infinity bash "$SCRIPT"
  printf 'M_SPOOF=SPIKE_SLICE_MEM_MAX=1610612736\n' > "${WORK}/dcfg"
  assert_fail "stderr spoof blocked" "unbounded" run_sp \
    env M_CMEM=infinity bash "$SCRIPT"
  rm -f "${WORK}/dcfg"
  assert_fail "swap nonzero" "MemorySwapMax" run_sp \
    env M_CSWAP=4096 bash "$SCRIPT"
  assert_fail "meanders mem bad" "meanders.slice" run_sp \
    env M_MMEM=inf bash "$SCRIPT"
  printf 'M_DOUT=bad\n' > "${WORK}/dcfg"
  assert_fail "bad dagger out" "DAGGER_ROOTLESS_OK" run_sp bash "$SCRIPT"
  rm -f "${WORK}/dcfg"
  assert_fail "no engine ctr" "No valid dagger-engine" run_sp \
    env M_CID="" bash "$SCRIPT"
  assert_fail "engine pid 1" "Bad engine PID" run_sp env M_EPID=1 bash "$SCRIPT"
  assert_fail "engine pid dotdot" "Bad engine PID" run_sp \
    env M_EPID="../etc" bash "$SCRIPT"
  assert_fail "engine mount out" "outside root" run_sp \
    env M_EMNT="${OUTSIDE}/m" bash "$SCRIPT"
  assert_fail "rootful ctr exists" "rootful Docker" run_sp \
    env M_RPS=deadbeef bash "$SCRIPT"
}

test_proc_isolation() {
  printf 'Uid:\t1001\t0\t0\t0\n' > "${PROC}/4242/status"
  assert_fail "setuid root euid" "Engine UID" run_sp bash "$SCRIPT"
  printf 'Uid:\t1001\t1001\t1001\t1001\n' > "${PROC}/4242/status"
  printf '0::/system.slice/user-1001.slice/docker.scope\n' \
    > "${PROC}/4242/cgroup"
  assert_fail "spoofed cg prefix" "cgroup outside" run_sp bash "$SCRIPT"
  printf '0::/user.slice/user-1001.slice/d.scope\n1:memory:/system.slice\n' \
    > "${PROC}/4242/cgroup"
  assert_fail "multiline hybrid cg" "single cgroup v2 line" \
    run_sp bash "$SCRIPT"
  printf '0::/user.slice/user-1001.slice/docker-1.scope\n' \
    > "${PROC}/4242/cgroup"
  printf '  0 1001 1\n  1 0 1\n' > "${PROC}/4242/uid_map"
  assert_fail "uid_map maps host root" "uid_map mismatch" run_sp bash "$SCRIPT"
  printf '  0 0 1\n' > "${PROC}/4242/uid_map"
  assert_fail "uid_map 0->0" "uid_map mismatch" run_sp bash "$SCRIPT"
}

write_mocks_a; write_mocks_b; write_mocks_c
test_cli_and_env
test_paths_and_report
test_user_and_version
test_live_and_daemon
test_markers_and_guard
test_proc_isolation

printf 'test-dagger-rootless-spike: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
