#!/usr/bin/env bash
# Tests for the shared atomic writer tools/host/lib-write.sh.
# REQ: REQ-04-076
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
LIB="${HERE}/../lib-write.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-libwrite.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); printf 'test-libwrite: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-libwrite: FAIL %s\n' "$1" >&2; }
eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}
check() {
  local n=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$n"; else bad "$n"; fi
}

write() { # DST MODE DRY BODY
  bash -c '. "$1"; write_host_file "$2" "$3" "$4" "$5"' _ \
    "$LIB" "$@"
}

t_writes_content_with_trailing_newline() {
  local f="${WORK}/a/dir/file.conf"
  local out
  out=$(write "$f" 0644 0 "alpha=1")
  eq "reports wrote" "$out" "wrote ${f}"
  check "file created" test -f "$f"
  eq "content plus newline" "$(cat "$f"; printf x)" $'alpha=1\nx'
}

t_mode_is_applied() {
  local f="${WORK}/b/file.conf"
  write "$f" 0640 0 "x=1" >/dev/null
  eq "mode 0640 applied" "$(stat -c '%a' "$f")" "640"
}

t_second_write_is_a_no_op() {
  local f="${WORK}/c/file.conf" out1 out2
  out1=$(write "$f" 0644 0 "same=1")
  out2=$(write "$f" 0644 0 "same=1")
  eq "first write reports wrote" "${out1%% *}" "wrote"
  eq "second write reports unchanged" "${out2%% *}" "unchanged"
}

t_dry_run_writes_nothing() {
  local f="${WORK}/d/file.conf" out
  out=$(write "$f" 0644 1 "x=1")
  eq "dry-run message" "$out" "dry-run: write ${f}"
  check "no file created" test ! -e "$f"
  check "no directory created" test ! -d "${WORK}/d"
}

t_no_temp_files_remain() {
  local f="${WORK}/f/file.conf"
  write "$f" 0644 0 "x=1" >/dev/null
  eq "no temp file left behind" \
    "$(find "${WORK}/f" -name '.mnd.*' | wc -l)" "0"
}

t_parents_are_created() {
  local f="${WORK}/e/deep/nested/file.conf"
  write "$f" 0644 0 "ok=1" >/dev/null
  check "nested parents created" test -f "$f"
}

t_writes_content_with_trailing_newline
t_mode_is_applied
t_second_write_is_a_no_op
t_dry_run_writes_nothing
t_no_temp_files_remain
t_parents_are_created
printf 'test-libwrite: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
