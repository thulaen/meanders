#!/usr/bin/env bash
# Hermetic tests for tools/host/memory-headroom.sh.
# REQ: REQ-15-113
# REQ: REQ-15-123
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
MH=$(cd "${HERE}/.." && pwd -P)/memory-headroom.sh
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-headroom.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); printf 'test-headroom: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-headroom: FAIL %s\n' "$1" >&2; }
eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}
rc() {
  local name=$1 want=$2 got=0; shift 2
  "$@" >/dev/null 2>&1 || got=$?
  eq "$name" "$got" "$want"
}

t_15gib_host_is_capped_below_16() {
  eq "15 GiB heap 512 -> 9" \
    "$(bash "$MH" --mem-mb 15360 --heap-mb 512 --max 16)" "9"
  eq "15 GiB heap 384 -> 12" \
    "$(bash "$MH" --mem-mb 15360 --heap-mb 384 --max 16)" "12"
  eq "observed Dell 512 -> 9" \
    "$(bash "$MH" --mem-mb 15674 --heap-mb 512 --max 16)" "9"
  eq "observed Dell 384 -> 13" \
    "$(bash "$MH" --mem-mb 15674 --heap-mb 384 --max 16)" "13"
}
t_big_host_keeps_platform_cap() {
  eq "144 GiB heap 512 -> 72 cap" \
    "$(bash "$MH" --mem-mb 147456 --heap-mb 512 --max 72)" "72"
  eq "32 GiB heap 512 -> 16 cap" \
    "$(bash "$MH" --mem-mb 32768 --heap-mb 512 --max 16)" "16"
}
t_small_host_floor_is_one() {
  eq "4 GiB -> 1" "$(bash "$MH" --mem-mb 4096 --max 16)" "1"
  eq "5 GiB floor -> 1" "$(bash "$MH" --mem-mb 5000 --max 16)" "1"
  eq "2 GiB -> 1" "$(bash "$MH" --mem-mb 2048 --max 16)" "1"
}
t_larger_heap_lowers_count() {
  local small big
  small=$(bash "$MH" --mem-mb 15360 --heap-mb 512 --max 16)
  big=$(bash "$MH" --mem-mb 15360 --heap-mb 1024 --max 16)
  if [ "$big" -lt "$small" ]; then ok "1024 MB heap < 512 MB count"
  else bad "1024 MB heap not lower ($big vs $small)"; fi
}
t_overrides_are_honoured() {
  eq "reserve 40 lowers count" \
    "$(bash "$MH" --mem-mb 15360 --reserve-pct 40 --max 16)" "4"
  eq "baseline 8192 lowers count" \
    "$(bash "$MH" --mem-mb 15360 --baseline-mb 8192 --max 16)" "2"
}
t_stack_reserve_is_subtracted() {
  eq "6 GiB stack cuts the cap" \
    "$(bash "$MH" --mem-mb 15674 --stack-mb 6144 --max 16)" "1"
  eq "1 GiB stack still leaves room" \
    "$(bash "$MH" --mem-mb 15674 --stack-mb 1024 --max 16)" "8"
}

t_exhausted_budget_warns() {
  local out err
  out=$(bash "$MH" --mem-mb 15674 --stack-mb 12000 --max 16 \
    2>"${WORK}/err.txt")
  err=$(cat "${WORK}/err.txt")
  eq "exhausted budget still prints 1" "$out" "1"
  if [[ "$err" == *WARN* ]]; then ok "exhausted budget warns on stderr"
  else bad "no warning on stderr"; fi
}

t_meminfo_override_uses_kb() {
  printf 'MemTotal:       16049828 kB\n' > "${WORK}/meminfo"
  eq "meminfo kB is converted to MB" \
    "$(MEANDERS_MEMINFO_FILE="${WORK}/meminfo" bash "$MH" \
      --heap-mb 512 --max 16)" "9"
  printf 'MemTotal:       bad\n' > "${WORK}/meminfo.bad"
  local rc=0
  MEANDERS_MEMINFO_FILE="${WORK}/meminfo.bad" bash "$MH" \
    >/dev/null 2>&1 || rc=$?
  eq "unparsable MemTotal rejected" "$rc" "2"
}

t_bad_input_fails_closed() {
  rc "missing heap value" 2 bash "$MH" --heap-mb
  rc "zero heap" 2 bash "$MH" --heap-mb 0
  rc "non-numeric mem" 2 bash "$MH" --mem-mb lots
  rc "reserve above 95" 2 bash "$MH" --reserve-pct 96
  rc "unknown option" 2 bash "$MH" --nope
  rc "help exits 0" 0 bash "$MH" --help
}
t_live_host_is_one_or_more() {
  local n
  n=$(bash "$MH" --max 16)
  if [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le 16 ]; then
    ok "live host prints 1..16 ($n)"
  else bad "live host count invalid: $n"; fi
}

t_15gib_host_is_capped_below_16
t_big_host_keeps_platform_cap
t_small_host_floor_is_one
t_larger_heap_lowers_count
t_overrides_are_honoured
t_stack_reserve_is_subtracted
t_exhausted_budget_warns
t_meminfo_override_uses_kb
t_bad_input_fails_closed
t_live_host_is_one_or_more
printf 'test-headroom: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
