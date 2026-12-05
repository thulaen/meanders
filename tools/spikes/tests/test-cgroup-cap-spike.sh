#!/usr/bin/env bash
# Unit and edge-case tests for tools/spikes/cgroup-cap-spike.sh (B0.5-11).
# REQ: REQ-33-001
# REQ: REQ-34-001
# REQ: REQ-34-021
set -euo pipefail
export LC_ALL=C.UTF-8

HERE=$(cd "$(dirname "$0")" && pwd -P)
SCRIPT=$(cd "${HERE}/.." && pwd -P)/cgroup-cap-spike.sh
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-cg-spike.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
cd "$WORK"

PASS=0 FAIL=0
ALLOW="${WORK}/srvdata" DATA="${WORK}/srvdata/meanders"
MOCK="${WORK}/bin" CG="${WORK}/cgroup" OUTSIDE="${WORK}/outside"
SWAPS="${WORK}/swaps" CFG="${WORK}/mcfg"
CGS="${CG}/meanders.slice" CGU="${CG}/user.slice/user-1001.slice"
mkdir -p "${DATA}/tmp" "$MOCK" "$CGS" "$CGU" "${OUTSIDE}/tmp"

ok() { PASS=$((PASS + 1)); }
bad() { printf 'FAIL: %s\n' "$*" >&2; FAIL=$((FAIL + 1))
  [ "${SPIKE_TEST_FAILFAST:-0}" -eq 1 ] && exit 1; return 0; }
assert_pass() { local n=$1; shift
  if "$@" >/dev/null 2>&1; then ok; else bad "$n (expected pass)"; fi; }
assert_fail() { local n=$1 pat=$2 out="" rc=0; shift 2
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq 0 ]; then bad "$n (expected fail, got 0)"
  elif [ -n "$pat" ] && ! printf '%s\n' "$out" | grep -qE "$pat"; then
    bad "$n (missing '$pat' in: $out)"; else ok; fi; }
assert_eq() { [ "$2" = "$3" ] && { ok; return 0; }
  bad "$1 (got='$2' want='$3')"; }
assert_has() { printf '%s\n' "$2" | grep -qF "$3" && { ok; return 0; }
  bad "$1"; }

reset_state() {
  rm -f "$CFG" "${WORK}/probe_unit" "${WORK}/svc_calls" "${WORK}/stopped" \
    "${WORK}/guard_parent" "${WORK}/inner_env"
  printf '13958643712\n' > "${CGS}/memory.max"
  printf '0\n' > "${CGS}/memory.swap.max"
  printf '0\n' > "${CGS}/memory.swap.current"
  printf '0\n' > "${CGS}/memory.swap.peak"
  printf '14548992\n' > "${CGS}/memory.current"
  printf 'low 0\nhigh 0\nmax 0\noom 0\noom_kill 0\n' > "${CGS}/memory.events"
  printf '624009216\n' > "${CGU}/memory.current"
  printf 'max\n' > "${CGU}/memory.max"
  printf 'max\n' > "${CGU}/memory.swap.max"
  printf '0\n' > "${CGU}/memory.swap.current"
  printf 'Filename\tType\tSize\tUsed\tPriority\n' > "$SWAPS"
  printf '/dev/zram0\tpartition\t2097148\t0\t100\n\n' >> "$SWAPS"
}

write_mocks_a() {
  cat > "${MOCK}/stat" <<EOF
#!/usr/bin/env bash
[ -f "$CFG" ] && source "$CFG"
[ "\${M_STAT:-ok}" = "fail" ] && exit 1; echo "\${M_FS:-cgroup2fs}"
EOF
  cat > "${MOCK}/id" <<EOF
#!/usr/bin/env bash
[ -f "$CFG" ] && source "$CFG"
[ "\${M_ID:-ok}" = "missing" ] && exit 1; echo "\${M_UID:-1001}"
EOF
  cat > "${MOCK}/sudo" <<'EOF'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do
  case "$1" in -n) shift ;; -u) shift 2 ;; *) break ;; esac
done; exec "$@"
EOF
  printf '#!/usr/bin/env bash\nexit 0\n' > "${MOCK}/node"
  chmod +x "${MOCK}/stat" "${MOCK}/id" "${MOCK}/sudo" "${MOCK}/node"
}

write_mocks_b() {
  cat > "${MOCK}/systemctl" <<EOF
#!/usr/bin/env bash
[ -f "$CFG" ] && source "$CFG"
case "\${1:-}" in
  stop) printf '%s\n' "\${2:-}" > "${WORK}/stopped"; exit 0 ;;
  reset-failed) [ "\${M_RESET:-ok}" = "fail" ] && exit 1; exit 0 ;;
  --failed) printf '%s\n' "\${M_FAILED:-}"; exit 0 ;;
  show) u=\$2; p=\$4
    case "\$u" in
      meanders.slice|custom.slice)
        [ "\$p" = "MemoryMax" ] && { echo "\${M_MMEM:-13958643712}"; exit 0; }
        [ "\$p" = "MemorySwapMax" ] && { echo "\${M_MSWAP:-0}"; exit 0; } ;;
      user-1001.slice)
        [ "\$p" = "MemoryMax" ] && { echo "\${M_CMEM:-1610612736}"; exit 0; }
        [ "\$p" = "MemorySwapMax" ] && { echo "\${M_CSWAP:-0}"; exit 0; } ;;
      meanders-cgroup-cap-probe-*)
        case "\$p" in
          Result) echo "\${M_PRES:-oom-kill}" ;;
          ExecMainStatus) echo "\${M_PSIG:-9}" ;;
          MemoryPeak) echo "\${M_PPEAK:-67108864}" ;;
          MemorySwapPeak) echo "\${M_PSWAP:-0}" ;;
        esac; exit 0 ;;
      *) [ "\$p" = "ActiveState" ] && { echo "\${M_SST:-active}"; exit 0; }
        c=\$(cat "${WORK}/svc_calls" 2>/dev/null || echo 0)
        c=\$((c + 1)); printf '%s' "\$c" > "${WORK}/svc_calls"
        [ -n "\${M_PID_FLIP:-}" ] && [ "\$c" -gt 3 ] && { echo 9999; exit 0; }
        echo "\${M_SPID:-1234}"; exit 0 ;;
    esac ;;
esac
EOF
  chmod +x "${MOCK}/systemctl"
}

write_mocks_c() {
  cat > "${MOCK}/systemd-run" <<EOF
#!/usr/bin/env bash
[ -f "$CFG" ] && source "$CFG"
for a in "\$@"; do case "\$a" in
  --unit=*) printf '%s' "\${a#--unit=}" > "${WORK}/probe_unit" ;; esac; done
[ "\${M_NO_INC:-0}" -eq 0 ] \
  && printf 'low 0\nhigh 0\nmax 1\noom 1\noom_kill 2\n' > "${CGS}/memory.events"
[ -n "\${M_POST_SWC:-}" ] && printf '%s\n' "\$M_POST_SWC" \
  > "${CGS}/memory.swap.current"
[ -n "\${M_POST_SWP:-}" ] && printf '%s\n' "\$M_POST_SWP" \
  > "${CGS}/memory.swap.peak"
[ -n "\${M_POST_DISK:-}" ] \
  && printf '/swap.img\tfile\t1024\t0\t-2\n' >> "$SWAPS"
exit "\${M_PRC:-1}"
EOF
  cat > "${MOCK}/journalctl" <<EOF
#!/usr/bin/env bash
[ -f "$CFG" ] && source "$CFG"
for a in "\$@"; do
  if [ "\$a" = "--show-cursor" ]; then
    [ "\${M_EMPTY_CUR:-0}" -eq 1 ] && exit 0
    printf 'kmsg\n-- cursor: s=testcursor1\n'; exit 0; fi
done
[ "\${M_JFAIL:-0}" -eq 1 ] && exit 1
u=\$(cat "${WORK}/probe_unit" 2>/dev/null || echo "none.service")
p="/meanders.slice/\${u}"
case "\${M_JMODE:-ok}" in
  ok) echo "oom-kill:oom_memcg=\${p},task_memcg=\${p},pid=42" ;;
  global) echo "Out of memory: Killed process 42 (node)" ;;
  empty) echo "unrelated kernel log" ;;
  foreign) echo "oom-kill:oom_memcg=/s/d,task_memcg=/s/d,pid=42" ;;
  suffix) echo "oom-kill:oom_memcg=\${p},task_memcg=\${p}.evil,pid=42" ;;
  prefix) echo "oom-kill:Xoom_memcg=\${p},task_memcg=\${p},pid=42" ;;
esac
EOF
  chmod +x "${MOCK}/systemd-run" "${MOCK}/journalctl"
}

write_mocks_d() {
  cat > "${MOCK}/guard.sh" <<EOF
#!/usr/bin/env bash
[ -f "$CFG" ] && source "$CFG"
printf '%s\n' "\${MEANDERS_CGROUP_PARENT:-}" >> "${WORK}/guard_parent"
cmd=\$1; shift; dry=0; mode="day"
for a in "\$@"; do [ "\$a" = "--dry-run" ] && dry=1; done
while [ \$# -gt 0 ]; do
  case "\$1" in --mode) mode=\$2; shift 2 ;; --) shift; break ;;
    *) shift ;; esac
done
if [ "\$cmd" = "status" ]; then
  [ "\${M_GSTAT:-idle}" = "idle" ] \
    && { echo "ci-slice-guard: OK   idle meanders.slice=13958643712"; exit 0; }
  echo "ci-slice-guard: OK   active uid=1001"; exit 0
fi
if [ "\$dry" -eq 1 ]; then
  [ "\${M_GDRY:-ok}" = "fail" ] && exit 1
  [ "\${M_GDRY:-ok}" = "bad" ] && { echo "DRY wrong"; exit 0; }
  echo "ci-slice-guard: DRY  shrink (sum<=13958643712)"; exit 0
fi
[ "\${M_GRUN:-ok}" = "fail" ] && { echo "guard fail" >&2; exit 1; }
[ -n "\${M_SPOOF:-}" ] && printf '%s\n' "\$M_SPOOF" >&2
for a in "\$@"; do case "\$a" in
  SPIKE_ENV_FILE=*) printf '%s' "\${a#SPIKE_ENV_FILE=}" > "${WORK}/inner_env" ;;
esac; done
mm="\${M_DAY_M:-12348030976}"; cm="\${M_DAY_C:-1610612736}"
if [ "\$mode" != "day" ]; then
  mm="\${M_TS_M:-11381665792}"; cm="\${M_TS_C:-2576977920}"; fi
printf '%s\n' "\${M_KMM:-\$mm}" > "${CGS}/memory.max"
printf '%s\n' "\${M_KMS:-0}" > "${CGS}/memory.swap.max"
printf '%s\n' "\${M_KCM:-\$cm}" > "${CGU}/memory.max"
printf '%s\n' "\${M_KCS:-0}" > "${CGU}/memory.swap.max"
printf '%s\n' "\${M_KCSC:-0}" > "${CGU}/memory.swap.current"
M_MMEM="\$mm" M_CMEM="\$cm" "\$@"; rc=\$?
printf '13958643712\n' > "${CGS}/memory.max"
exit "\$rc"
EOF
  chmod +x "${MOCK}/guard.sh"
}

run_sp() {
  env SPIKE_ENV_FILE="" SPIKE_STAT_BIN="${MOCK}/stat" \
    SPIKE_ID_BIN="${MOCK}/id" SPIKE_SUDO_BIN="${MOCK}/sudo" \
    SPIKE_SYSTEMCTL_BIN="${MOCK}/systemctl" \
    SPIKE_SYSTEMD_RUN_BIN="${MOCK}/systemd-run" \
    SPIKE_JOURNALCTL_BIN="${MOCK}/journalctl" SPIKE_NODE_BIN="${MOCK}/node" \
    SPIKE_SLICE_GUARD="${MOCK}/guard.sh" SPIKE_CGROUP_ROOT="$CG" \
    SPIKE_PROC_SWAPS="$SWAPS" MEANDERS_ALLOWED_PREFIX="$ALLOW" \
    MEANDERS_DATA_ROOT="$DATA" TMPDIR="${DATA}/tmp" "$@"
}
sp() { run_sp bash "$SCRIPT" "$@"; }
esp() { local e=$1; shift; run_sp env "$e" bash "$SCRIPT" "$@"; }

test_cli_and_env() {
  reset_state
  assert_pass "help" bash "$SCRIPT" --help
  assert_fail "unknown opt" "unknown option" sp --nope
  assert_fail "bad format" "" sp --format xml --dry-run
  assert_fail "bad user" "Invalid user" sp --ci-user BAD
  assert_fail "bad slice" "Invalid slice" esp SPIKE_SLICE=bad --dry-run
  assert_fail "dash slice" "Invalid slice" esp SPIKE_SLICE=-bad.slice --dry-run
  assert_fail "bad cap fmt" "Invalid cap-gb" sp --cap-gb abc --dry-run
  assert_fail "cap overflow" "Invalid cap-gb" sp --cap-gb 999 --dry-run
  assert_fail "cap low" "out of range" sp --cap-gb 4 --dry-run
  assert_fail "cap high" "out of range" sp --cap-gb 99 --dry-run
  assert_fail "probe low" "probe-mb" sp --probe-mb 8 --dry-run
  assert_fail "probe high" "probe-mb" sp --probe-mb 512 --dry-run
  assert_fail "missing env" "not found" env SPIKE_ENV_FILE="${WORK}/no.sh" \
    bash "$SCRIPT" --dry-run
  ln -s "${WORK}/no.sh" "${WORK}/env-link.sh"
  assert_fail "symlink env" "Symlink" env SPIKE_ENV_FILE="${WORK}/env-link.sh" \
    bash "$SCRIPT" --dry-run
  mkdir -p "${WORK}/env-dir"
  assert_fail "dir env" "not a regular" env SPIKE_ENV_FILE="${WORK}/env-dir" \
    bash "$SCRIPT" --dry-run
  printf 'export MEANDERS_DATA_ROOT="%s"\n' "$DATA" > "${WORK}/good.sh"
  assert_pass "good env" run_sp env SPIKE_ENV_FILE="${WORK}/good.sh" \
    bash "$SCRIPT" --dry-run
}

test_paths_and_report() {
  reset_state
  assert_fail "allow root /" "Allowed prefix" \
    esp MEANDERS_ALLOWED_PREFIX=/ --dry-run
  assert_fail "data outside" "outside" run_sp \
    env MEANDERS_DATA_ROOT="$OUTSIDE" TMPDIR="${OUTSIDE}/tmp" \
    bash "$SCRIPT" --dry-run
  assert_fail "rel tmp" "absolute" esp TMPDIR=rel --dry-run
  assert_fail "dotdot tmp" "must not contain" \
    esp TMPDIR="${DATA}/../tmp" --dry-run
  assert_fail "dbl slash" "//" esp TMPDIR="${DATA}//tmp" --dry-run
  ln -s "$DATA" "${ALLOW}/symdata"
  assert_fail "sym trailing" "Symlink" esp \
    MEANDERS_DATA_ROOT="${ALLOW}/symdata/" --dry-run
  assert_fail "tmp outside" "outside" esp TMPDIR="${OUTSIDE}/tmp" --dry-run
  assert_fail "guard missing" "Slice guard missing" esp \
    SPIKE_SLICE_GUARD="${WORK}/nope.sh" --dry-run
  assert_fail "guard dir" "Slice guard missing" esp \
    SPIKE_SLICE_GUARD="$WORK" --dry-run
  assert_fail "rep dash" "starts with" sp --dry-run --report -x
  assert_fail "rep slash" "ends with" sp --dry-run --report "${WORK}/r/"
  assert_fail "rep dotdot" "has '\.\.'" sp --dry-run --report "../r"
  assert_fail "rep dir" "directory" sp --dry-run --report "$WORK"
  ln -s "$WORK" "${WORK}/symdir"
  assert_fail "rep sym" "Symlink" sp --dry-run --report "${WORK}/symdir/out"
}

test_cgroup_and_swap() {
  reset_state
  assert_fail "missing user" "CI user missing" esp M_ID=missing --dry-run
  assert_fail "root uid 0" "non-root" esp M_UID=0 --dry-run
  assert_fail "stat fail" "stat failed" esp M_STAT=fail --dry-run
  assert_fail "cgroup v1" "cgroup2fs" esp M_FS=tmpfs --dry-run
  assert_fail "mem unbounded" "MemoryMax invalid" esp M_MMEM=infinity --dry-run
  assert_fail "mem above cap" "MemoryMax" esp M_MMEM=14000000000 --dry-run
  assert_fail "swap max nz" "MemorySwapMax" esp M_MSWAP=4096 --dry-run
  printf '999\n' > "${CGS}/memory.max"
  assert_fail "kernel mem max" "kernel memory.max" sp --dry-run
  reset_state; printf '1\n' > "${CGS}/memory.swap.max"
  assert_fail "cg swap max" "swap nonzero" sp --dry-run
  reset_state; printf '4096\n' > "${CGS}/memory.swap.current"
  assert_fail "cg swap cur" "swap nonzero" sp --dry-run
  reset_state; printf '4096\n' > "${CGS}/memory.swap.peak"
  assert_fail "cg swap peak" "swap nonzero" sp --dry-run
  reset_state; printf 'abc\n' > "${CGS}/memory.current"
  assert_fail "non-int cg" "Non-integer" sp --dry-run
  reset_state; printf '14000000000\n' > "${CGS}/memory.current"
  assert_fail "combined > cap" "Live combined" sp --dry-run
  reset_state; printf '/swap.img\tfile\t1024\t0\t-2\n' >> "$SWAPS"
  assert_fail "disk swap on" "Active disk swap" sp --dry-run
  reset_state
  assert_fail "dry guard fail" "dry-run" esp M_GDRY=fail --dry-run
  assert_fail "dry guard bad" "missing cap proof" esp M_GDRY=bad --dry-run
  local dj gp; dj=$(sp --dry-run --format json)
  assert_has "dry json pass" "$dj" '"mode":"dry-run"'
  assert_pass "dry json jq" jq -e '.status=="PASS" and .zram_devs==1' <<< "$dj"
  mkdir -p "${CG}/custom.slice"; cp "${CGS}/"* "${CG}/custom.slice/"
  assert_pass "custom slice fwd" esp SPIKE_SLICE=custom.slice --dry-run
  gp=$(cat "${WORK}/guard_parent")
  assert_has "guard parent custom" "$gp" "custom.slice"
}

test_guard_and_live() {
  reset_state
  local rep="${WORK}/rep/out.json" out perm rtxt jqf
  jqf='.status=="PASS" and .journal_oom_scoped=="true"'
  jqf="${jqf} and .services_intact==\"true\""
  out=$(run_sp env SPIKE_ENV_FILE="${WORK}/good.sh" \
    bash "$SCRIPT" --format json --report "$rep")
  assert_has "live json pass" "$out" '"status":"PASS"'
  assert_has "live oom-kill" "$out" '"probe_result":"oom-kill"'
  assert_eq "inner env cleared" "$(cat "${WORK}/inner_env")" ""
  assert_pass "live jq" jq -e "$jqf" "$rep"
  perm=$(stat -c '%a' "$rep"); assert_eq "report 644" "$perm" "644"
  rtxt=$(cat "$rep"); assert_eq "report eq out" "$rtxt" "$out"
  reset_state; assert_pass "live text" sp --format text
  reset_state; assert_pass "live md" sp --format markdown
  reset_state; printf 'M_GRUN=fail\n' > "$CFG"
  assert_fail "guard run fail" "Guarded day" sp
  reset_state; printf 'M_GSTAT=active\n' > "$CFG"
  assert_fail "guard not idle" "not idle" sp
  reset_state; printf 'M_DAY_C=infinity\nM_KCM=1610612736\n' > "$CFG"
  assert_fail "day unbounded" "unbounded caps" sp
  reset_state
  printf 'M_SPOOF=C_MAX=1610612736\nM_DAY_C=infinity\nM_KCM=1610612736\n' \
    > "$CFG"; assert_fail "stderr spoof blocked" "unbounded caps" sp
  reset_state; printf 'M_CSWAP=4096\n' > "$CFG"
  assert_fail "ci swap nz" "swap nonzero" sp
  reset_state; printf 'M_KMM=999\n' > "$CFG"
  assert_fail "kernel slice max" "kernel meanders.slice drift" sp
  reset_state; printf 'M_KMS=4096\n' > "$CFG"
  assert_fail "kernel slice swap" "kernel meanders.slice drift" sp
  reset_state; printf 'M_KCM=999\n' > "$CFG"
  assert_fail "kernel ci max" "kernel ci drift" sp
  reset_state; printf 'M_KCS=4096\n' > "$CFG"
  assert_fail "kernel ci swap" "kernel ci drift" sp
  reset_state; printf 'M_KCSC=4096\n' > "$CFG"
  assert_fail "kernel ci swcur" "kernel ci drift" sp
  reset_state; printf 'M_DAY_C=2000000000\n' > "$CFG"
  assert_fail "day sum > cap" "day cap sum" sp
  reset_state; printf 'M_TS_C=3000000000\n' > "$CFG"
  assert_fail "ts sum > cap" "test-stage cap sum" sp; }

test_probe_outcomes() {
  reset_state; local stp
  assert_fail "node missing" "not executable" run_sp \
    env SPIKE_NODE_BIN="${WORK}/nonode" bash "$SCRIPT"
  ln -s "${MOCK}/node" "${WORK}/symnode"
  assert_fail "node symlink" "Symlink" run_sp \
    env SPIKE_NODE_BIN="${WORK}/symnode" bash "$SCRIPT"
  assert_fail "empty svcs" "No guarded services" run_sp \
    env SPIKE_GUARDED_SVCS="   " bash "$SCRIPT"
  reset_state; printf 'M_SST=inactive\n' > "$CFG"
  assert_fail "svc inactive" "not active" sp
  reset_state; printf 'M_SPID=1\n' > "$CFG"
  assert_fail "svc pid 1" "invalid MainPID" sp
  reset_state; printf 'M_PRC=0\n' > "$CFG"
  assert_fail "probe rc 0" "did not hit" sp
  reset_state; printf 'M_PRES=timeout\n' > "$CFG"
  assert_fail "result not oom" "oom-kill" sp
  stp=$(cat "${WORK}/stopped" 2>/dev/null || true)
  assert_has "non-oom calls stop" "$stp" "meanders-cgroup-cap-probe-"
  reset_state; printf 'M_PSIG=15\n' > "$CFG"
  assert_fail "sig not kill" "SIGKILL" sp
  reset_state; printf 'M_PPEAK=999999999\n' > "$CFG"
  assert_fail "peak > cap" "out of bounds" sp
  reset_state; printf 'M_PSWAP=4096\n' > "$CFG"
  assert_fail "probe swap nz" "MemorySwapPeak" sp
  reset_state; printf 'M_RESET=fail\n' > "$CFG"
  assert_fail "reset fail" "Failed to reset" sp
  reset_state; printf 'M_NO_INC=1\n' > "$CFG"
  assert_fail "no oom delta" "did not increment" sp
}

test_probe_isolation() {
  reset_state; printf 'M_POST_SWC=4096\n' > "$CFG"
  assert_fail "post swap cur" "swap activity" sp
  reset_state; printf 'M_POST_SWP=4096\n' > "$CFG"
  assert_fail "post swap peak" "swap activity" sp
  reset_state; printf 'M_POST_DISK=1\n' > "$CFG"
  assert_fail "post disk swap" "Active disk swap" sp
  reset_state; printf 'M_JFAIL=1\n' > "$CFG"
  assert_fail "jctl fail" "journalctl" sp
  reset_state; printf 'M_JMODE=global\n' > "$CFG"
  assert_fail "global oom" "Global host OOM" sp
  reset_state; printf 'M_JMODE=empty\n' > "$CFG"
  assert_fail "no oom log" "No kernel oom-kill" sp
  reset_state; printf 'M_JMODE=foreign\n' > "$CFG"
  assert_fail "foreign oom" "Foreign cgroup OOM" sp
  reset_state; printf 'M_JMODE=suffix\n' > "$CFG"
  assert_fail "suffix oom" "Foreign cgroup OOM" sp
  reset_state; printf 'M_JMODE=prefix\n' > "$CFG"
  assert_fail "prefix oom" "Foreign cgroup OOM" sp
  reset_state; printf 'M_EMPTY_CUR=1\n' > "$CFG"
  assert_pass "empty cursor fallback" sp
  reset_state; printf 'M_PID_FLIP=1\n' > "$CFG"
  assert_fail "svc pid changed" "PID changed" sp
  reset_state; printf 'M_FAILED=meanders-cgroup-cap-probe-1.service\n' > "$CFG"
  assert_fail "left failed unit" "failed state" sp
}

write_mocks_a; write_mocks_b; write_mocks_c; write_mocks_d
test_cli_and_env; test_paths_and_report; test_cgroup_and_swap
test_guard_and_live; test_probe_outcomes; test_probe_isolation

printf 'test-cgroup-cap-spike: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
