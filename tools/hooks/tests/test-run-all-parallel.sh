#!/usr/bin/env bash
# Tests for parallel run-all.sh and disjoint lefthook.yml split (REQ-23-101).
# REQ: REQ-23-070
# REQ: REQ-23-099
# REQ: REQ-23-101
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
root=$(cd "$here/../../.." && pwd -P)
tmp=$TMPDIR
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/run-all-par.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2

pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $1"; }
eq() { [ "$2" = "$3" ] && ok || bad "$1 (got '$2', want '$3')"; }
has() {
  printf '%s\n' "$2" | grep -qF -- "$3" && ok || bad "$1 (missing '$3')"
}
no() { printf '%s\n' "$2" | grep -qF -- "$3" && bad "$1 (found '$3')" || ok; }

make_mock_dir() {
  local d=$1
  mkdir -p "$d"
  cp "$here/run-all.sh" "$here/clean-env.sh" "$d/"
}

write_script() {
  local path=$1 body=$2
  printf '#!/usr/bin/env bash\n%s\n' "$body" > "$path"
  chmod +x "$path"
}

# Case 1 & 2: default all-scripts parallel mode, LC_ALL=C sort, disjoint split.
d1="$work/c1"
make_mock_dir "$d1"
write_script "$d1/test-beta.sh" 'echo "beta: 1 passed, 0 failed"'
write_script "$d1/test-alpha.sh" 'echo "alpha: 1 passed, 0 failed"'
write_script "$d1/test-readiness.sh" 'echo "r0: 1 passed, 0 failed"'
write_script "$d1/test-readiness-z.sh" 'echo "rz: 1 passed, 0 failed"'
write_script "$d1/helper-not-test.sh" 'echo "should not run"; exit 9'

out=$(TMPDIR="$work/t1" LC_ALL=en_US.UTF-8 bash "$d1/run-all.sh" 2>&1); rc=$?
eq "p01 default all exits 0" "$rc" "0"
has "p01 summary 4 scripts 0 failed" "$out" "run-all: 4 scripts, 0 failed"
no "p01 helper script ignored" "$out" "helper-not-test.sh"
order=$(printf '%s\n' "$out" | awk '/^ok / {sub(/:.*/, "", $2); print $2}' \
  | paste -sd ',' -)
want_ord="test-alpha.sh,test-beta.sh,test-readiness-z.sh,test-readiness.sh"
eq "p01 LC_ALL=C deterministic sort order" "$order" "$want_ord"
left=$(find "$work/t1" -mindepth 1 2>/dev/null | wc -l)
eq "p01 temp dir cleaned up on exit" "$left" "0"

# Child script keeps caller UTF-8 LC_ALL (not forced to C).
dloc="$work/cloc"
make_mock_dir "$dloc"
write_script "$dloc/test-locale.sh" 'printf "LOC=%s\n" "${LC_ALL-unset}"'
out=$(TMPDIR="$work/tloc" LC_ALL=C.UTF-8 bash "$dloc/run-all.sh" 2>&1); rc=$?
eq "p01b child locale test exits 0" "$rc" "0"
has "p01b child keeps UTF-8 LC_ALL" "$out" "LOC=C.UTF-8"

# Case 2: readiness, non-readiness, and explicit empty "" filter.
out_r=$(TMPDIR="$work/tr" bash "$d1/run-all.sh" readiness 2>&1); rc_r=$?
out_n=$(TMPDIR="$work/tn" bash "$d1/run-all.sh" non-readiness 2>&1); rc_n=$?
out_e=$(TMPDIR="$work/te" bash "$d1/run-all.sh" "" 2>&1); rc_e=$?
eq "p02 readiness exits 0" "$rc_r" "0"
eq "p02 non-readiness exits 0" "$rc_n" "0"
eq "p02 empty filter exits 0" "$rc_e" "0"
has "p02 readiness summary 2" "$out_r" "run-all: 2 scripts, 0 failed"
has "p02 non-readiness summary 2" "$out_n" "run-all: 2 scripts, 0 failed"
has "p02 empty filter summary 4" "$out_e" "run-all: 4 scripts, 0 failed"
set_r=$(printf '%s\n' "$out_r" | awk '/^ok / {sub(/:.*/, "", $2); print $2}')
set_n=$(printf '%s\n' "$out_n" | awk '/^ok / {sub(/:.*/, "", $2); print $2}')
set_a=$(printf '%s\n' "$out_e" | awk '/^ok / {sub(/:.*/, "", $2); print $2}')
inter=$(comm -12 <(printf '%s\n' "$set_r") <(printf '%s\n' "$set_n"))
union=$(printf '%s\n%s\n' "$set_r" "$set_n" | LC_ALL=C sort)
eq "p02 readiness and non-readiness disjoint" "$inter" ""
eq "p02 disjoint union equals full set" "$union" "$set_a"

# Case 3: deterministic active-worker concurrency accounting (--jobs 1 vs 4,
# MEANDERS_HOOK_TEST_JOBS=2, precedence, repeated --jobs, --jobs > count).
peak_run() {
  local act=$1 peak=$2; shift 2
  rm -rf "$act" "$peak"
  mkdir -p "$act"
  printf '0\n' > "$peak"
  "$@"
}

d3="$work/c3"
make_mock_dir "$d3"
for n in 1 2 3 4 5 6; do
  write_script "$d3/test-w${n}.sh" '
    act="'"$work/act"'"
    peak="'"$work/peak"'"
    lock="'"$work/peak.lock"'"
    id=$$
    : > "$act/$id"
    (
      flock 9
      cur=$(find "$act" -maxdepth 1 -type f | wc -l)
      prev=$(cat "$peak" 2>/dev/null || echo 0)
      [ "$cur" -gt "$prev" ] && printf "%s\n" "$cur" > "$peak"
    ) 9>"$lock"
    sleep 0.2
    rm -f "$act/$id"
    printf "w'"$n"': J=%s\n" "${MEANDERS_HOOK_TEST_JOBS-unset}"
  '
done

out1=$(peak_run "$work/act" "$work/peak" \
  env TMPDIR="$work/t3a" bash "$d3/run-all.sh" --jobs 1 2>&1); rc1=$?
pk1=$(cat "$work/peak")
eq "p03 --jobs 1 exits 0" "$rc1" "0"
eq "p03 --jobs 1 peak concurrency is 1" "$pk1" "1"

out4=$(peak_run "$work/act" "$work/peak" \
  env TMPDIR="$work/t3b" bash "$d3/run-all.sh" --jobs 4 2>&1); rc4=$?
pk4=$(cat "$work/peak")
eq "p03 --jobs 4 exits 0" "$rc4" "0"
eq "p03 --jobs 4 output matches --jobs 1" "$out4" "$out1"
[ "$pk4" -ge 2 ] && [ "$pk4" -le 4 ] \
  && ok || bad "p03 --jobs 4 peak ($pk4) expected in 2..4"

out2=$(peak_run "$work/act" "$work/peak" \
  env TMPDIR="$work/t3c" MEANDERS_HOOK_TEST_JOBS=2 \
  bash "$d3/run-all.sh" 2>&1); rc2=$?
pk2=$(cat "$work/peak")
eq "p03 MEANDERS_HOOK_TEST_JOBS=2 exits 0" "$rc2" "0"
[ "$pk2" -ge 1 ] && [ "$pk2" -le 2 ] \
  && ok || bad "p03 env jobs=2 peak ($pk2) expected <= 2"
has "p03 MEANDERS_HOOK_TEST_JOBS cleared in child" "$out2" "w1: J=unset"

# Option order, --jobs=N, repeated --jobs, precedence over bad env, > count.
out=$(TMPDIR="$work/t3d" MEANDERS_HOOK_TEST_JOBS=bad \
  bash "$d1/run-all.sh" readiness --jobs=2 2>&1); rc=$?
eq "p03b filter then --jobs=2 overrides bad env" "$rc" "0"
has "p03b filter then --jobs=2 runs 2" "$out" "run-all: 2 scripts, 0 failed"
out=$(TMPDIR="$work/t3e" bash "$d1/run-all.sh" --jobs 1 --jobs 32 \
  non-readiness 2>&1); rc=$?
eq "p03c repeated --jobs and > count exits 0" "$rc" "0"
has "p03c non-readiness runs 2" "$out" "run-all: 2 scripts, 0 failed"
out=$(TMPDIR="$work/t3f" MEANDERS_HOOK_TEST_JOBS="" \
  bash "$d1/run-all.sh" 2>&1); rc=$?
eq "p03d empty MEANDERS_HOOK_TEST_JOBS falls back to default" "$rc" "0"

# Missing nproc and awk fallback (default_jobs stays clean without stderr).
minbin="$work/minbin"
mkdir -p "$minbin"
for cmd in bash dirname basename mkdir mktemp mv rm sort cat tail grep; do
  cpath=$(command -v "$cmd")
  ln -sf "$cpath" "$minbin/$cmd"
done
err_f="$work/t3g.err"
out=$(PATH="$minbin" TMPDIR="$work/t3g" \
  "$minbin/bash" "$d1/run-all.sh" 2>"$err_f"); rc=$?
eq "p03e missing nproc/awk fallback exits 0" "$rc" "0"
eq "p03e missing nproc/awk emits zero stderr" "$(cat "$err_f")" ""
has "p03e missing nproc/awk runs all 4" "$out" "run-all: 4 scripts, 0 failed"

# Case 4: Full Defect-Capture Mode, FAIL/MISMATCH output, empty & multi-line.
d4="$work/c4"
make_mock_dir "$d4"
mkdir -p "$work/done4"
write_script "$d4/test-01-fail.sh" '
  echo "info line"
  echo "FAIL broken check"
  echo "MISMATCH got 1 want 2"
  echo "test-01-fail: 0 passed, 2 failed"
  exit 1
'
write_script "$d4/test-02-empty.sh" '
  : > "'"$work/done4/02"'"
  exit 0
'
write_script "$d4/test-03-multi.sh" '
  sleep 0.15
  echo "line A"
  echo "line B"
  : > "'"$work/done4/03"'"
  echo "test-03-multi: 2 passed, 0 failed"
'
out=$(TMPDIR="$work/t4" bash "$d4/run-all.sh" --jobs 3 2>&1); rc=$?
eq "p04 failing suite exits 1" "$rc" "1"
[ -f "$work/done4/02" ] && [ -f "$work/done4/03" ] \
  && ok || bad "p04 Full Defect-Capture ran remaining scripts"
has "p04 reports FAIL header" "$out" "FAIL  test-01-fail.sh (exit 1)"
has "p04 reports FAIL line" "$out" "FAIL broken check"
has "p04 reports MISMATCH line" "$out" "MISMATCH got 1 want 2"
has "p04 reports 6-space last" "$out" "      test-01-fail: 0 passed, 2 failed"
has "p04 handles empty output" "$out" "ok    test-02-empty.sh: "
has "p04 reports passing sibling" "$out" \
  "ok    test-03-multi.sh: test-03-multi: 2 passed, 0 failed"
has "p04 summary 3 scripts 1 failed" "$out" "run-all: 3 scripts, 1 failed"

# Case 5: Invalid args / jobs rejected with stderr usage and exit 2.
bad_arg() {
  local label=$1; shift
  local o r
  o=$(TMPDIR="$work/t5" "$@" 2>&1); r=$?
  eq "p05 $label exits 2" "$r" "2"
  has "p05 $label prints usage" "$o" "usage:"
}
bad_arg "--jobs 0" bash "$d1/run-all.sh" --jobs 0
bad_arg "--jobs -1" bash "$d1/run-all.sh" --jobs -1
bad_arg "--jobs 00" bash "$d1/run-all.sh" --jobs 00
bad_arg "--jobs 01" bash "$d1/run-all.sh" --jobs 01
bad_arg "--jobs abc" bash "$d1/run-all.sh" --jobs abc
bad_arg "--jobs 1a" bash "$d1/run-all.sh" --jobs 1a
bad_arg "--jobs +2" bash "$d1/run-all.sh" --jobs +2
bad_arg "--jobs=" bash "$d1/run-all.sh" --jobs=
bad_arg "--jobs missing val" bash "$d1/run-all.sh" --jobs
bad_arg "env jobs=0" env MEANDERS_HOOK_TEST_JOBS=0 bash "$d1/run-all.sh"
bad_arg "env jobs=abc" env MEANDERS_HOOK_TEST_JOBS=abc bash "$d1/run-all.sh"
bad_arg "unknown flag" bash "$d1/run-all.sh" --bogus
bad_arg "unknown filter" bash "$d1/run-all.sh" bogus
bad_arg "duplicate filter" bash "$d1/run-all.sh" readiness non-readiness
bad_arg "same filter twice" bash "$d1/run-all.sh" readiness readiness

# Case 6: Real lefthook.yml disjoint split and lefthook validate.
ht_blk=$(awk '/^    hook-tests:/ {f=1; next} f && !/^      / {f=0} f' \
  "$root/lefthook.yml")
rt_blk=$(awk '/^    readiness-tests:/ {f=1; next} f && !/^      / {f=0} f' \
  "$root/lefthook.yml")
has "p06 hook-tests runs non-readiness" "$ht_blk" \
  "run: bash tools/hooks/tests/run-all.sh non-readiness"
has "p06 hook-tests glob" "$ht_blk" 'glob: "{.claude/hooks/*,tools/hooks/**}"'
has "p06 readiness-tests runs readiness" "$rt_blk" \
  "run: tools/hooks/tests/run-all.sh readiness"
has "p06 readiness-tests glob" "$rt_blk" \
  'glob: "{.claude/hooks/*,tools/hooks/**}"'
lh_bin=${MEANDERS_TOOLS_ROOT:-/srv/data/meanders/tools}/node_modules/.bin
if [ -x "$lh_bin/lefthook" ]; then
  (cd "$root" && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory \
    GIT_CONFIG_VALUE_0='*' "$lh_bin/lefthook" validate >/dev/null 2>&1)
  eq "p06 lefthook validate passes" "$?" "0"
else
  bad "p06 lefthook binary missing at $lh_bin/lefthook"
fi

# Case 7: Zero matching scripts exits 1 with stderr message.
d7="$work/c7"
make_mock_dir "$d7"
out=$(TMPDIR="$work/t7a" bash "$d7/run-all.sh" 2>&1); rc=$?
eq "p07 empty dir exits 1" "$rc" "1"
has "p07 empty dir message" "$out" "run-all: no test scripts found"
write_script "$d7/test-readiness-only.sh" 'echo ok'
out=$(TMPDIR="$work/t7b" bash "$d7/run-all.sh" non-readiness 2>&1); rc=$?
eq "p07 zero matching non-readiness exits 1" "$rc" "1"
has "p07 zero match message" "$out" "run-all: no test scripts found"

# Case 8: clean-env.sh isolation across parallel workers.
d8="$work/c8"
make_mock_dir "$d8"
for n in 1 2 3; do
  write_script "$d8/test-env${n}.sh" '
    printf "CI=%s AMEND=%s LOCK=%s GD=%s GL=%s\n" \
      "${MEANDERS_CI-unset}" "${MEANDERS_AMEND-unset}" \
      "${MEANDERS_DELL_HEAVY_LOCK_HELD-unset}" \
      "${GIT_DIR-unset}" "${GIT_CONFIG_GLOBAL-unset}"
  '
done
out=$(env MEANDERS_CI=1 MEANDERS_AMEND=1 MEANDERS_DELL_HEAVY_LOCK_HELD=1 \
  GIT_DIR=/nonexistent TMPDIR="$work/t8" \
  bash "$d8/run-all.sh" --jobs 3 2>&1); rc=$?
eq "p08 parallel clean-env exits 0" "$rc" "0"
want_e="CI=unset AMEND=unset LOCK=1 GD=unset GL=/dev/null"
for n in 1 2 3; do
  has "p08 worker $n isolated" "$out" "ok    test-env${n}.sh: $want_e"
done

# Case 9: fail-closed TMPDIR creation (exit 2) and TERM signal cleanup (143).
bad_tmp="$work/not-a-dir"
: > "$bad_tmp"
out=$(TMPDIR="$bad_tmp" bash "$d1/run-all.sh" 2>&1); rc=$?
eq "p09 unwritable TMPDIR exits 2" "$rc" "2"

d9="$work/c9"
make_mock_dir "$d9"
mkdir -p "$work/t9"
write_script "$d9/test-hang.sh" '
  trap "exit 143" TERM INT
  sleep 30 &
  printf "%s\n" "$!" > "'"$work/t9.gpid"'"
  wait "$!"
  true
'
sig_check() {
  local sig=$1 want=$2 rpid gpid i=0 rc left
  rm -f "$work/t9.gpid"
  env --default-signal="$sig" TMPDIR="$work/t9" \
    bash "$d9/run-all.sh" --jobs 1 >/dev/null 2>&1 &
  rpid=$!
  while [ ! -s "$work/t9.gpid" ] && [ "$i" -lt 60 ]; do
    sleep 0.05; i=$((i + 1))
  done
  gpid=$(cat "$work/t9.gpid" 2>/dev/null || true)
  kill "-$sig" "$rpid" 2>/dev/null || true
  wait "$rpid" 2>/dev/null; rc=$?
  eq "p09 SIG${sig} exits $want" "$rc" "$want"
  left=$(find "$work/t9" -mindepth 1 2>/dev/null | wc -l)
  eq "p09 SIG${sig} cleaned up temp dir" "$left" "0"
  i=0
  while [ -n "$gpid" ] && kill -0 "$gpid" 2>/dev/null && [ "$i" -lt 20 ]; do
    sleep 0.05; i=$((i + 1))
  done
  if [ -n "$gpid" ] && ! kill -0 "$gpid" 2>/dev/null; then ok
  else
    [ -n "$gpid" ] && kill -KILL "$gpid" 2>/dev/null || true
    bad "p09 SIG${sig} leaked grandchild pid=$gpid"
  fi
}
sig_check TERM 143
sig_check INT 130

printf 'test-run-all-parallel: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
