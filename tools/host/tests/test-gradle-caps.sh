#!/usr/bin/env bash
# Hermetic tests for tools/host/setup-gradle-caps.sh.
# REQ: REQ-15-113
# REQ: REQ-15-123
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
INSTALL="${HERE}/../setup-gradle-caps.sh"
MH="${HERE}/../memory-headroom.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-gcaps.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); printf 'test-gcaps: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-gcaps: FAIL %s\n' "$1" >&2; }
eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}
check() {
  local n=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$n"; else bad "$n"; fi
}

t_writes_managed_caps() {
  local g="${WORK}/a"
  bash "$INSTALL" --gradle-user-home "$g" --mem-mb 12000 \
    >/dev/null 2>&1
  local f="${g}/gradle.properties"
  check "properties file written" test -f "$f"
  local want_p want_t
  want_p=$(bash "$MH" --mem-mb 12000 --heap-mb 512 --max 16)
  want_t=$(bash "$MH" --mem-mb 12000 --heap-mb 384 --max 16)
  check "managed block start" grep -q '^# BEGIN meanders-managed' "$f"
  check "managed block end" grep -q '^# END meanders-managed' "$f"
  eq "pitest cap equals the headroom answer" \
    "$(sed -n 's/^pitestThreads=//p' "$f")" "$want_p"
  eq "test cap equals the headroom answer" \
    "$(sed -n 's/^testForks=//p' "$f")" "$want_t"
  if [ "$want_p" -lt 16 ]; then ok "host is capped below 16"
  else bad "host not capped; guard untested here"; fi
}

t_preserves_unmanaged_keys_and_is_idempotent() {
  local g="${WORK}/b" f="${WORK}/b/gradle.properties"
  mkdir -p "$g"
  printf 'org.gradle.jvmargs=-Xmx2g\nmy.custom=keep\n' > "$f"
  bash "$INSTALL" --gradle-user-home "$g" --mem-mb 12000 \
    >/dev/null 2>&1
  check "keeps unrelated keys" grep -qx 'my.custom=keep' "$f"
  check "keeps gradle jvmargs" \
    grep -qx 'org.gradle.jvmargs=-Xmx2g' "$f"
  local first second
  first=$(cat "$f")
  bash "$INSTALL" --gradle-user-home "$g" --mem-mb 12000 \
    >/dev/null 2>&1
  second=$(cat "$f")
  eq "second run is a no-op" "$second" "$first"
  eq "exactly one managed block" \
    "$(grep -c '^# BEGIN meanders-managed' "$f")" "1"
}

t_stack_reserve_lowers_caps() {
  local g="${WORK}/c" f="${WORK}/c/gradle.properties"
  bash "$INSTALL" --gradle-user-home "$g" --mem-mb 12000 \
    >/dev/null 2>&1
  local base
  base=$(sed -n 's/^pitestThreads=//p' "$f")
  bash "$INSTALL" --gradle-user-home "$g" --mem-mb 12000 \
    --stack-mb 6000 >/dev/null 2>&1
  local with
  with=$(sed -n 's/^pitestThreads=//p' "$f")
  if [ "$with" -lt "$base" ]; then
    ok "compose stack reserve lowers the cap (${base}->${with})"
  else bad "stack reserve did not lower the cap"; fi
}

t_dry_run_writes_nothing() {
  local g="${WORK}/d"
  bash "$INSTALL" --gradle-user-home "$g" --dry-run >/dev/null 2>&1
  check "dry-run creates no file" test ! -e "${g}/gradle.properties"
  local out
  out=$(bash "$INSTALL" --gradle-user-home "$g" --dry-run 2>&1)
  check "dry-run reports the caps" \
    grep -q 'dry-run: caps pitestThreads=' <<<"$out"
}

t_crlf_block_is_replaced() {
  local g="${WORK}/crlf" f="${WORK}/crlf/gradle.properties"
  mkdir -p "$g"
  printf '# BEGIN meanders-managed fork caps (REQ-15-113, REQ-15-123)\r\n' \
    > "$f"
  printf 'pitestThreads=99\r\n# END meanders-managed fork caps\r\n' >> "$f"
  bash "$INSTALL" --gradle-user-home "$g" --mem-mb 12000 \
    >/dev/null 2>&1
  eq "crlf block replaced, not duplicated" \
    "$(grep -c '^pitestThreads=' "$f")" "1"
  if grep -q '^pitestThreads=99' "$f"; then
    bad "stale crlf value survived"
  else ok "stale crlf value replaced"; fi
}

t_symlink_and_dotdot_rejected() {
  local rc=0
  bash "$INSTALL" --gradle-user-home "${WORK}/a/../b" \
    >/dev/null 2>&1 || rc=$?
  eq "dotdot home rejected" "$rc" "2"
  ln -sfn "${WORK}/real" "${WORK}/link"
  rc=0
  bash "$INSTALL" --gradle-user-home "${WORK}/link" \
    >/dev/null 2>&1 || rc=$?
  eq "symlink home rejected" "$rc" "2"
}

t_bad_input_fails_closed() {
  local rc=0
  bash "$INSTALL" --gradle-user-home >/dev/null 2>&1 || rc=$?
  eq "missing home value rejected" "$rc" "2"
  rc=0
  bash "$INSTALL" --stack-mb >/dev/null 2>&1 || rc=$?
  eq "missing stack value rejected" "$rc" "2"
  rc=0
  bash "$INSTALL" --gradle-user-home relative/path \
    >/dev/null 2>&1 || rc=$?
  eq "relative home rejected" "$rc" "2"
  rc=0
  bash "$INSTALL" --gradle-user-home "$(printf '/tmp/\nzz')" \
    >/dev/null 2>&1 || rc=$?
  eq "unsafe characters rejected" "$rc" "2"
  rc=0
  bash "$INSTALL" --gradle-user-home "${WORK}/e" --stack-mb lots \
    >/dev/null 2>&1 || rc=$?
  eq "bad stack value rejected" "$rc" "2"
  rc=0
  bash "$INSTALL" --help >/dev/null 2>&1 || rc=$?
  eq "help exits 0" "$rc" "0"
}

t_writes_managed_caps
t_preserves_unmanaged_keys_and_is_idempotent
t_stack_reserve_lowers_caps
t_dry_run_writes_nothing
t_crlf_block_is_replaced
t_symlink_and_dotdot_rejected
t_bad_input_fails_closed
printf 'test-gcaps: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
