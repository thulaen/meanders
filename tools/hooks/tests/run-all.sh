#!/usr/bin/env bash
# Runs every hook test script and prints a summary. Exits 1 on any failure.
# Usage: tools/hooks/tests/run-all.sh [readiness]
# With the word "readiness" only the readiness test scripts run.
# REQ: REQ-23-070
# REQ: REQ-23-097
# REQ: REQ-23-100
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
filter=${1:-}
case "$filter" in
  ''|readiness) ;;
  *) echo "usage: run-all.sh [readiness]" >&2; exit 2 ;;
esac
pat='test-*.sh'
[ "$filter" = readiness ] && pat='test-readiness*.sh'
total=0
failed=0
for t in "$here"/$pat; do
  [ -f "$t" ] || continue
  name=$(basename "$t")
  total=$((total + 1))
  out=$("$t" 2>&1)
  rc=$?
  last=$(printf '%s\n' "$out" | tail -1)
  if [ "$rc" -eq 0 ]; then
    printf 'ok    %s: %s\n' "$name" "$last"
  else
    failed=$((failed + 1))
    printf 'FAIL  %s (exit %s)\n' "$name" "$rc"
    printf '%s\n' "$out" | grep -E '^(FAIL|MISMATCH)' | head -20
    printf '      %s\n' "$last"
  fi
done
if [ "$total" -eq 0 ]; then
  echo "run-all: no test scripts found" >&2
  exit 1
fi
printf 'run-all: %s scripts, %s failed\n' "$total" "$failed"
[ "$failed" -eq 0 ]
