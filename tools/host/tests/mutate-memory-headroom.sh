#!/usr/bin/env bash
# Deterministic mutation harness for memory-headroom.sh.
# Fails below 90 percent (ADR-0098).
# REQ: REQ-15-113
# REQ: REQ-15-123
set -u
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
HOST_DIR=$(cd "${HERE}/.." && pwd)
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP" || exit 2
WORK=$(mktemp -d "${BASE_TMP}/mutate-headroom.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
mkdir -p "${WORK}/res"

if ! bash "${HERE}/test-memory-headroom.sh" >/dev/null 2>&1; then
  printf 'mutate-headroom: ERR baseline test failed\n' >&2
  exit 1
fi

JOBS=4 total=0 running=0
IDS=()

run_one() {
  local idx=$1 id=$2 target=$3 expr=$4 d f out="${WORK}/res/${1}"
  d="${WORK}/m${idx}"
  mkdir -p "${d}/tests"
  cp "${HOST_DIR}/memory-headroom.sh" "${d}/memory-headroom.sh"
  cp "${HERE}/test-memory-headroom.sh" "${d}/tests/test-memory-headroom.sh"
  f="${d}/${target}"
  cp "$f" "${f}.orig"
  sed -E -i "$expr" "$f"
  if cmp -s "${f}.orig" "$f"; then
    printf 'SURVIVED %s (no-op mutation)\n' "$id" > "$out"
    rm -rf "$d"; return 0
  fi
  rm -f "${f}.orig"
  if bash "${d}/tests/test-memory-headroom.sh" >/dev/null 2>&1; then
    printf 'SURVIVED %s\n' "$id" > "$out"
  else
    printf 'KILLED   %s\n' "$id" > "$out"
  fi
  rm -rf "$d"
}

mut() {
  local id=$1 target=$2 expr=$3
  total=$((total + 1))
  IDS+=("$total")
  run_one "$total" "$id" "$target" "$expr" &
  running=$((running + 1))
  if [ "$running" -ge "$JOBS" ]; then
    wait -n || true
    running=$((running - 1))
  fi
}

S=memory-headroom.sh
# shellcheck disable=SC2016
{
mut M01 "$S" 's/BUDGET_PCT=65/BUDGET_PCT=95/'
mut M02 "$S" 's/BASELINE_MB=3072/BASELINE_MB=0/'
m03='s/PER_FORK=\$\(\( \(HEAP_MB \* 14 \+ 9\) \/ 10 \)\)/'
m03+='PER_FORK=$(( HEAP_MB ))/'
mut M03 "$S" "$m03"
m04='s/\[ "\$THREADS" -le "\$MAX_THREADS" \] \|\| '
m04+='THREADS=\$MAX_THREADS/true/'
mut M04 "$S" "$m04"
mut M05 "$S" 's/\[ "\$THREADS" -ge 1 \] \|\| THREADS=1/true/'
mut M06 "$S" 's/if \[ "\$BUDGET" -le 0 \]; then/if false; then/'
mut M07 "$S" 's/- BASELINE_MB - STACK_MB/- BASELINE_MB/'
mut M08 "$S" 's/\[ "\$BUDGET_PCT" -le 95 \] \|\| die/true || die/'
mut M09 "$S" 's/MEM_MB=\$\(\(KB \/ 1024\)\)/MEM_MB=$(( KB ))/'
}
wait

killed=0 survived=0
for idx in "${IDS[@]}"; do
  line=$(cat "${WORK}/res/${idx}")
  printf '%s\n' "$line"
  case "$line" in
    KILLED*) killed=$((killed + 1)) ;;
    *) survived=$((survived + 1)) ;;
  esac
done

score=$((killed * 100 / total))
printf 'mutate-headroom: %d/%d killed (%d%%), %d survived (min 90%%)\n' \
  "$killed" "$total" "$score" "$survived"
[ $((killed * 100)) -ge $((90 * total)) ]
